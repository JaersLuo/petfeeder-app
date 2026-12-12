/// App 状态与 MQTT 连接管理（ChangeNotifier + Provider，不过度架构）。
/// 连接策略：mqtt_client autoReconnect（3s 起）+ 重连成功重订阅四主题；
/// 设备在线判定 = lwt retain + 遥测超时（>3×period_s 无遥测显示离线）。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

import 'credentials.dart';
import 'protocol.dart';

enum ConnPhase {
  idle, // 未连接（灰）
  connecting, // 连接中/自动连接中（灰）
  connected, // 已连接（绿=薄荷）
  reconnecting, // 断线自动重连中（红）
  error, // 连接失败（红）
  demo, // 演示模式（绿）
}

class LogEntry {
  LogEntry(this.time, this.text, this.kind);
  final DateTime time;
  final String text;
  final LogKind kind;
}

enum LogKind { normal, ok, alarm }

/// UI 显示值（缺省 "--"，与网页一致）。
class UiValues {
  String hopper = '--';
  int hopperPct = 0;
  bool low = false;
  String bowl = '--';
  String temp = '--';
  String hum = '--';
  int gq = -1; // -1 = 未收到
  String count = '0';
  String lastFeed = '--:--';
  String nextFeed = '--:--';
  String light = '--';
  bool led = false;
}

class AppModel extends ChangeNotifier with WidgetsBindingObserver {
  AppModel({CredentialStore? store}) : store = store ?? CredentialStore();

  final CredentialStore store;

  // ---- 连接状态 ----
  ConnPhase phase = ConnPhase.idle;
  String statusText = '未连接';
  String? lastError;
  bool autoConnecting = false;
  Credentials? saved; // 已持久化凭据（连接成功后才有）
  Credentials form = Credentials.defaults; // 设置页表单当前值
  bool deviceOnline = false; // lwt + 遥测超时判定
  String fw = '--';

  // ---- 数据 ----
  final UiValues ui = UiValues();
  Telemetry? telemetry;
  DeviceState? state;
  final List<LogEntry> logs = [];
  static const int logLimit = 60;

  // ---- 定时与阈值表单（state 回显；用户编辑后「下发并保存」） ----
  String t1 = '08:00';
  String t2 = '18:00';
  int hopperLow = 20;
  int nightLux = 25;
  int portion = 90; // 由 state.portion 回显
  bool buzzEn = true; // 由 state.buzz_en 回显
  String? cfgSentAt; // "已下发 HH:MM:SS"
  bool _cfgDirty = false; // 用户改过表单后，state 回显不覆盖未下发的编辑

  // ---- MQTT ----
  MqttServerClient? _client;
  Topics? _topics;
  StreamSubscription<List<MqttReceivedMessage<MqttMessage>>>? _updatesSub;
  Timer? _watchdog;
  DateTime? _lastTelemetryAt;
  int _periodS = 2;
  int _connGen = 0; // 连接代数：防止旧 client 回调污染新连接
  Future<void>? _connectedFuture; // 连接成功后的订阅/持久化流程
  bool _disposed = false;

  bool get isDemo => phase == ConnPhase.demo;
  bool get canSend =>
      phase == ConnPhase.connected || phase == ConnPhase.demo;

  /// App 启动：读已存凭据 → 自动连接；无凭据则停在未连接，等用户去设置。
  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    saved = await store.load();
    if (saved != null) {
      form = saved!;
      autoConnecting = true;
      await connect(saved!, auto: true);
    } else {
      form = Credentials.defaults;
      _notify();
    }
  }

  String _newClientId() {
    final r = Random();
    final s = List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join();
    return 'app_$s'; // 防与网页 web_/设备 feeder01 冲突
  }

  /// 连接（auto=true 表示启动自动连接，失败不清凭据）。
  Future<void> connect(Credentials c, {bool auto = false}) async {
    stopDemo();
    _teardownClient();
    final gen = ++_connGen;
    form = c;
    _topics = Topics(c.deviceId);
    autoConnecting = auto;
    phase = ConnPhase.connecting;
    statusText = auto ? '自动连接中…' : '连接中…';
    lastError = null;
    _log(auto ? '自动连接 ${c.host}:${c.port}' : '正在连接 ${c.host}:${c.port}',
        LogKind.normal);
    _notify();

    final client = MqttServerClient.withPort(c.host, _newClientId(), c.port);
    _client = client;
    client.keepAlivePeriod = 25;
    client.connectTimeoutPeriod = 8000;
    client.autoReconnect = true;
    client.resubscribeOnAutoReconnect = true;
    client.onConnected = () => _onConnected(gen);
    client.onDisconnected = () => _onDisconnected(gen);
    client.onAutoReconnect = () => _onAutoReconnect(gen);
    client.onAutoReconnected = () => _onAutoReconnected(gen);
    client.logging(on: false);
    final connMsg = MqttConnectMessage()
        .withClientIdentifier(client.clientIdentifier)
        .startClean()
        .authenticateAs(c.user.isEmpty ? null : c.user, c.pass);
    client.connectionMessage = connMsg;

    try {
      final status = await client.connect();
      if (gen != _connGen) return; // 已被新连接取代
      if (status?.state == MqttConnectionState.connected) {
        // 注意：updates 流在 connect() 内部才创建，必须连接成功后再 listen
        _listenUpdates(gen);
        // 等待订阅+凭据持久化完成（回调可能已先启动该流程）
        await (_connectedFuture ?? _afterConnected(c));
      } else {
        final code = status?.returnCode.toString().split('.').last ?? '未知';
        _failConnect('服务器拒绝连接（$code）', gen);
      }
    } on Exception catch (e) {
      if (gen != _connGen) return;
      _failConnect(_friendlyError(e), gen);
    }
  }

  String _friendlyError(Exception e) {
    final s = e.toString();
    if (s.contains('SocketException') || s.contains('Failed host lookup')) {
      return '无法访问服务器：请检查网络/服务器地址/防火墙 1883 端口';
    }
    if (s.contains('TimeoutException') || s.contains('timed out')) {
      return '连接超时：服务器不可达或端口未放行（TCP 1883）';
    }
    if (s.contains('NoConnectionException')) {
      return '连接被断开：请检查账号密码与服务器状态';
    }
    return '连接异常：$s';
  }

  void _failConnect(String msg, int gen) {
    if (gen != _connGen) return;
    phase = ConnPhase.error;
    statusText = autoConnecting ? '自动连接失败' : '连接失败';
    lastError = msg;
    autoConnecting = false;
    _log(msg, LogKind.alarm);
    _teardownClient(); // 失败即停，避免后台空转重连；用户可点「连接」重试
    _notify();
  }

  Future<void> _afterConnected(Credentials c) async {
    phase = ConnPhase.connected;
    statusText = '已连接';
    lastError = null;
    autoConnecting = false;
    final t = _topics!;
    for (final topic in t.subscribeTopics) {
      _client?.subscribe(topic, MqttQos.atLeastOnce);
    }
    // 核心需求：connack 成功后才持久化五字段
    await store.save(c);
    saved = c;
    _log('MQTT 已连接，凭据已保存', LogKind.ok);
    _startWatchdog();
    _notify();
  }

  void _listenUpdates(int gen) {
    _updatesSub?.cancel();
    _updatesSub = _client?.updates?.listen((msgs) {
      for (final m in msgs) {
        _onMessage(gen, m);
      }
    });
  }

  void _onConnected(int gen) {
    if (gen != _connGen || _disposed) return;
    _listenUpdates(gen);
    if (phase != ConnPhase.connected) {
      _connectedFuture = _afterConnected(form);
    }
  }

  void _onDisconnected(int gen) {
    if (gen != _connGen || _disposed) return;
    if (phase == ConnPhase.connected || phase == ConnPhase.reconnecting) {
      phase = ConnPhase.reconnecting;
      statusText = '已断开，重连中…';
      deviceOnline = false;
      _log('连接已断开，自动重连中…', LogKind.alarm);
      _notify();
    }
  }

  void _onAutoReconnect(int gen) {
    if (gen != _connGen || _disposed) return;
    phase = ConnPhase.reconnecting;
    statusText = '重连中…';
    _notify();
  }

  void _onAutoReconnected(int gen) {
    if (gen != _connGen || _disposed) return;
    phase = ConnPhase.connected;
    statusText = '已连接';
    lastError = null;
    _listenUpdates(gen); // 内部断开可能重建流，保险重挂
    // 保险：重订阅四主题（库自身也会 resubscribe；retain state 会自动重推）
    final t = _topics;
    if (t != null) {
      for (final topic in t.subscribeTopics) {
        _client?.subscribe(topic, MqttQos.atLeastOnce);
      }
    }
    _log('重连成功，已重新订阅', LogKind.ok);
    _startWatchdog();
    _notify();
  }

  void _onMessage(int gen, MqttReceivedMessage<MqttMessage> m) {
    if (gen != _connGen || _disposed) return;
    final pub = m.payload;
    if (pub is! MqttPublishMessage) return;
    // 载荷含中文（UTF-8），必须按字节解码，不能用 writeCharCode 逐字节转字符
    final raw = utf8.decode(pub.payload.message, allowMalformed: true);
    final j = decodePayload(raw);
    if (j == null) return;
    final t = _topics;
    if (t == null) return;
    if (m.topic == t.telemetry) {
      _applyTelemetry(Telemetry.fromJson(j));
    } else if (m.topic == t.state) {
      _applyState(DeviceState.fromJson(j));
    } else if (m.topic == t.event) {
      final e = DeviceEvent.fromJson(j);
      final kind = e.type == 'low'
          ? LogKind.alarm
          : (e.type == 'feed' ? LogKind.ok : LogKind.normal);
      _log(e.msg ?? '(无内容)', kind);
    } else if (m.topic == t.lwt) {
      final l = Lwt.fromJson(j);
      if (l.online != null) {
        deviceOnline = l.online!;
        _log(l.online! ? '设备上线' : '设备离线(LWT)',
            l.online! ? LogKind.ok : LogKind.alarm);
      }
    }
    _notify();
  }

  void _applyTelemetry(Telemetry d) {
    telemetry = d;
    _lastTelemetryAt = DateTime.now();
    if (d.hopper != null) {
      ui.hopper = '${d.hopper}';
      ui.hopperPct = d.hopper!.clamp(0, 100);
    }
    if (d.low != null) ui.low = d.low!;
    if (d.bowlCm != null) ui.bowl = d.bowlCm!.toStringAsFixed(1);
    if (d.temp != null) ui.temp = d.temp!.toStringAsFixed(1);
    if (d.hum != null) ui.hum = '${d.hum}';
    if (d.gq != null) ui.gq = grainClamp(d.gq!);
    if (d.feedCount != null) ui.count = '${d.feedCount}';
    if (d.lastFeed != null) ui.lastFeed = d.lastFeed!;
    if (d.nextFeed != null) ui.nextFeed = d.nextFeed!;
    if (d.light != null) ui.light = '${d.light}';
    if (d.led != null) ui.led = d.led!;
    // 收到遥测即说明设备活着（lwt 丢失时兜底）
    deviceOnline = true;
  }

  void _applyState(DeviceState d) {
    state = d;
    if (d.fw != null) fw = d.fw!;
    if (d.periodS != null) _periodS = d.periodS!.clamp(1, 60);
    if (d.portion != null) portion = portionNorm(d.portion!);
    if (d.buzzEn != null) buzzEn = d.buzzEn!;
    if (!_cfgDirty) {
      if (d.t1 != null) t1 = d.t1!;
      if (d.t2 != null) t2 = d.t2!;
      if (d.hopperLow != null) hopperLow = d.hopperLow!.clamp(0, 100);
      if (d.nightLux != null) nightLux = d.nightLux!.clamp(0, 100);
    }
  }

  /// 离线看门狗：>3×period_s 无遥测 → 设备离线（不影响 App 连接状态）。
  void _startWatchdog() {
    _watchdog?.cancel();
    _watchdog = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || phase != ConnPhase.connected) return;
      final last = _lastTelemetryAt;
      if (last != null &&
          DateTime.now().difference(last).inSeconds > 3 * _periodS) {
        if (deviceOnline) {
          deviceOnline = false;
          _log('遥测超时（>${3 * _periodS}s），设备离线', LogKind.alarm);
          _notify();
        }
      }
    });
  }

  // ---- 下行指令 ----

  void _publish(String topic, Map<String, dynamic> payload) {
    final raw = jsonEncode(payload);
    if (isDemo) {
      _log('演示: 下发 $raw', LogKind.normal);
      if (topic == _topics?.cmd && payload['act'] == 'feed') _demoFeed();
      if (topic == _topics?.cfg) _demoApplyCfg(payload);
      _notify();
      return;
    }
    final c = _client;
    if (c == null ||
        c.connectionStatus?.state != MqttConnectionState.connected) {
      _log('未连接，指令未发送', LogKind.alarm);
      _notify();
      return;
    }
    // addString 是 UTF16 拆字节，中文会乱码；必须用 UTF8（与固件/网页一致）
    final builder = MqttClientPayloadBuilder()..addUTF8String(raw);
    c.publishMessage(topic, MqttQos.atLeastOnce, builder.payload!);
  }

  void feedNow() {
    final t = _topics ?? Topics(form.deviceId);
    _publish(t.cmd, feedCmd());
  }

  void selectPortion(int deg) {
    portion = portionNorm(deg); // 先本地回显，state 再确认
    final t = _topics ?? Topics(form.deviceId);
    _publish(t.cfg, portionCfg(deg));
    _notify();
  }

  void toggleLed() {
    ui.led = !ui.led; // 先本地回显，telemetry.led 再确认
    final t = _topics ?? Topics(form.deviceId);
    _publish(t.cmd, ledCmd(ui.led));
    _notify();
  }

  void toggleBuzz() {
    buzzEn = !buzzEn;
    final t = _topics ?? Topics(form.deviceId);
    _publish(t.cfg, buzzCfg(buzzEn));
    _notify();
  }

  void markCfgDirty() {
    _cfgDirty = true;
  }

  void saveSchedule() {
    final t = _topics ?? Topics(form.deviceId);
    _publish(
        t.cfg,
        scheduleCfg(
            t1: t1, t2: t2, hopperLow: hopperLow, nightLux: nightLux));
    _cfgDirty = false;
    final now = DateTime.now();
    cfgSentAt = '已下发 ${_hms(now)}';
    _notify();
  }

  // ---- 设置页动作 ----

  /// 「连接」按钮：用表单值连接；成功后自动持久化。
  Future<void> connectFromForm() => connect(form);

  /// 「清除已存凭据」：界面二次确认后调用。断开并回到未连接。
  Future<void> clearCredentials() async {
    await store.clear();
    saved = null;
    disconnect();
    form = Credentials.defaults;
    _log('已清除本机保存的凭据', LogKind.normal);
    _notify();
  }

  void disconnect() {
    stopDemo();
    _teardownClient();
    phase = ConnPhase.idle;
    statusText = '未连接';
    deviceOnline = false;
    autoConnecting = false;
    _notify();
  }

  void _teardownClient() {
    _connGen++;
    _connectedFuture = null;
    _watchdog?.cancel();
    _watchdog = null;
    _updatesSub?.cancel();
    _updatesSub = null;
    final c = _client;
    _client = null;
    if (c != null) {
      c.autoReconnect = false;
      c.onConnected = null;
      c.onDisconnected = null;
      c.onAutoReconnect = null;
      c.onAutoReconnected = null;
      try {
        c.disconnect();
      } catch (_) {}
    }
  }

  // ---- 演示模式（可选加分项：不连服务器模拟数据轮播，粮质量每 15s 换档） ----
  Timer? _demoTimer;
  double _demoHopper = 80;
  int _demoCount = 0;
  double _demoBowl = 14;
  int _demoTick = 0;

  void startDemo() {
    _teardownClient();
    stopDemo();
    phase = ConnPhase.demo;
    statusText = '演示模式';
    deviceOnline = true;
    fw = '1.5(演示)';
    _demoHopper = 80;
    _demoCount = 0;
    _demoBowl = 14;
    _demoTick = 0;
    _log('进入演示模式（模拟数据）', LogKind.normal);
    _demoTickOnce();
    _demoTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _demoTickOnce();
    });
    _notify();
  }

  void _demoTickOnce() {
    _demoHopper = max(5, _demoHopper - 0.05);
    _demoTick++;
    final gq = (_demoTick ~/ 15) % 4; // 每 15s 换一档，便于演示四种颜色
    _applyTelemetry(Telemetry(
      hopper: _demoHopper.round(),
      bowlCm: _demoBowl,
      temp: 26.5,
      hum: 62,
      gq: gq,
      feedCount: _demoCount,
      lastFeed: '08:00',
      nextFeed: '18:00',
      light: 40,
      led: ui.led,
      low: _demoHopper < 20,
    ));
    _notify();
  }

  void _demoFeed() {
    _demoCount++;
    _demoBowl = 5;
    _log('演示: 出粮一份（滴,滴）', LogKind.ok);
  }

  void _demoApplyCfg(Map<String, dynamic> p) {
    if (p.containsKey('portion')) portion = portionNorm(p['portion'] as int);
    if (p.containsKey('buzz_en')) buzzEn = (p['buzz_en'] as int) != 0;
    if (p.containsKey('t1')) t1 = p['t1'] as String;
    if (p.containsKey('t2')) t2 = p['t2'] as String;
    if (p.containsKey('hopper_low')) hopperLow = p['hopper_low'] as int;
    if (p.containsKey('night_lux')) nightLux = p['night_lux'] as int;
  }

  void stopDemo() {
    _demoTimer?.cancel();
    _demoTimer = null;
  }

  // ---- 生命周期：回前台立即补一次连接（autoReconnect 在后台可能被系统挂起） ----
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        !isDemo &&
        saved != null &&
        (phase == ConnPhase.reconnecting || phase == ConnPhase.error)) {
      connect(saved!, auto: true);
    }
  }

  // ---- 日志 ----
  void _log(String text, LogKind kind) {
    logs.insert(0, LogEntry(DateTime.now(), text, kind));
    if (logs.length > logLimit) logs.removeRange(logLimit, logs.length);
  }

  static String _hms(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

  String logTime(LogEntry e) => _hms(e.time);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    stopDemo();
    _teardownClient();
    super.dispose();
  }
}