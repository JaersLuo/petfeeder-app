// 协议端到端集成测试：内嵌迷你 MQTT 3.1.1 broker（dart:io），
// 让 AppModel 真实 TCP 连接 → 订阅四主题 → 接收设备端 state/telemetry/event/lwt
// → 下发 cmd feed / cfg portion / cfg 定时阈值，逐字段断言与固件 v1.5 一致。
// 不依赖真机/真服务器，纯本地 socket。
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:petfeeder_app/app_model.dart';
import 'package:petfeeder_app/credentials.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 极简 MQTT broker：只实现本测试需要的报文。
class MiniBroker {
  ServerSocket? _server;
  Socket? _client;
  final List<int> _buf = [];
  final List<String> subscribed = [];
  final List<Map<String, dynamic>> receivedCmd = [];
  final List<Map<String, dynamic>> receivedCfg = [];
  String deviceId = 'feeder01';
  final Completer<void> connected = Completer<void>();
  final Completer<void> subscribedDone = Completer<void>();

  int get port => _server!.port;

  Future<void> start() async {
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((socket) {
      _client = socket;
      socket.listen(_onData, onError: (_) {}, onDone: () {});
    });
  }

  void _onData(List<int> data) {
    _buf.addAll(data);
    _parse();
  }

  // 解析累积缓冲中的完整报文
  void _parse() {
    while (_buf.length >= 2) {
      final type = _buf[0] >> 4;
      // remaining length（变长，最多4字节）
      int multiplier = 1, value = 0, i = 1;
      bool done = false;
      while (i < _buf.length && i <= 4) {
        final digit = _buf[i++];
        value += (digit & 127) * multiplier;
        multiplier *= 128;
        if ((digit & 128) == 0) {
          done = true;
          break;
        }
      }
      if (!done || _buf.length < i + value) return; // 报文未到齐
      final body = _buf.sublist(i, i + value);
      _buf.removeRange(0, i + value);
      _handle(type, body);
    }
  }

  void _handle(int type, List<int> body) {
    switch (type) {
      case 1: // CONNECT → CONNACK accepted
        _send([0x20, 0x02, 0x00, 0x00]);
        if (!connected.isCompleted) connected.complete();
        break;
      case 8: // SUBSCRIBE
        final packetId = (body[0] << 8) | body[1];
        int p = 2;
        final codes = <int>[];
        while (p < body.length) {
          final tl = (body[p] << 8) | body[p + 1];
          p += 2;
          final topic = utf8.decode(body.sublist(p, p + tl));
          p += tl;
          final qos = body[p++];
          subscribed.add(topic);
          codes.add(qos);
        }
        final payload = [packetId >> 8, packetId & 0xFF, ...codes];
        _send([0x90, payload.length, ...payload]);
        if (subscribed.length >= 4 && !subscribedDone.isCompleted) {
          subscribedDone.complete();
        }
        break;
      case 3: // PUBLISH (App→broker, QoS1：含 packetId)
        final tl = (body[0] << 8) | body[1];
        final topic = utf8.decode(body.sublist(2, 2 + tl));
        final packetId = (body[2 + tl] << 8) | body[3 + tl];
        final payload = utf8.decode(body.sublist(4 + tl));
        final j = jsonDecode(payload) as Map<String, dynamic>;
        if (topic.endsWith('/cmd')) receivedCmd.add(j);
        if (topic.endsWith('/cfg')) receivedCfg.add(j);
        _send([0x40, 0x02, packetId >> 8, packetId & 0xFF]); // PUBACK
        break;
      case 12: // PINGREQ → PINGRESP
        _send([0xD0, 0x00]);
        break;
      case 14: // DISCONNECT
        break;
    }
  }

  // broker→App PUBLISH
  int _pubId = 0;
  void publish(String suffix, Map<String, dynamic> j,
      {int qos = 0, bool retain = false}) {
    final topic = 'petfeeder/$deviceId/$suffix';
    final tb = utf8.encode(topic);
    final pb = utf8.encode(jsonEncode(j));
    final variable = <int>[tb.length >> 8, tb.length & 0xFF, ...tb];
    if (qos > 0) {
      _pubId++;
      variable.addAll([_pubId >> 8, _pubId & 0xFF]); // QoS1/2 需 packetId
    }
    variable.addAll(pb);
    int header = 0x30;
    if (retain) header |= 0x01;
    if (qos == 1) header |= 0x02;
    _send([header, ..._encodeLen(variable.length), ...variable]);
  }

  List<int> _encodeLen(int len) {
    final out = <int>[];
    do {
      int d = len % 128;
      len ~/= 128;
      if (len > 0) d |= 128;
      out.add(d);
    } while (len > 0);
    return out;
  }

  void _send(List<int> bytes) {
    _client?.add(Uint8List.fromList(bytes));
  }

  Future<void> stop() async {
    await _client?.close();
    await _server?.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('端到端：连接/订阅四主题/收六主题/下发cmd+cfg 与固件v1.5一致', () async {
    SharedPreferences.setMockInitialValues({});
    final broker = MiniBroker();
    await broker.start();
    final model = AppModel();

    await model.connect(Credentials(
      host: '127.0.0.1',
      port: broker.port,
      user: 'petfeeder',
      pass: 'testpass',
      deviceId: 'feeder01',
    ));

    // 1) 连接成功 + 凭据持久化
    expect(model.phase, ConnPhase.connected);
    expect(model.saved, isNotNull);
    expect(model.saved!.port, broker.port);
    await broker.connected.future;
    await broker.subscribedDone.future
        .timeout(const Duration(seconds: 5));

    // 2) 订阅四主题（telemetry/state/event/lwt），不含 cmd/cfg
    expect(broker.subscribed.toSet(), {
      'petfeeder/feeder01/telemetry',
      'petfeeder/feeder01/state',
      'petfeeder/feeder01/event',
      'petfeeder/feeder01/lwt',
    });

    // 3) 设备端推 retain state（配置回显）
    broker.publish(
        'state',
        {
          'dev': 'feeder01',
          't1': '08:00',
          't2': '18:00',
          'portion': 90,
          'plabel': 'Mid',
          'hopper_low': 20,
          'buzz_en': 1,
          'night_lux': 25,
          'period_s': 2,
          'fw': '1.5',
        },
        qos: 1,
        retain: true);
    await _pump();
    expect(model.state?.fw, '1.5');
    expect(model.portion, 90);
    expect(model.buzzEn, true);
    expect(model.t1, '08:00');
    expect(model.fw, '1.5');

    // 4) 遥测（含中文环境无，但缺省字段判空）
    broker.publish('telemetry', {
      'dev': 'feeder01',
      'ts': 50,
      'hopper': 76,
      'bowl_cm': 14.3,
      'light': 40,
      'temp': 26.5,
      'hum': 62,
      'gq': 2,
      'gqs': 4,
      'feed_count': 5,
      'last_feed': '08:00',
      'next_feed': '18:00',
      'led': 1,
      'buzz': 0,
      'dht': 1,
      'low': 0,
    });
    await _pump();
    expect(model.ui.hopper, '76');
    expect(model.ui.bowl, '14.3');
    expect(model.ui.temp, '26.5');
    expect(model.ui.gq, 2);
    expect(model.ui.led, true);
    expect(model.deviceOnline, true);

    // 5) event（中文消息 UTF-8）+ lwt
    broker.publish('event', {'type': 'feed', 'msg': '远程喂食', 'ts': 51});
    broker.publish('lwt', {'online': 1, 'dev': 'feeder01'}, qos: 1, retain: true);
    await _pump();
    expect(model.logs.any((e) => e.text == '远程喂食'), true);
    expect(model.logs.any((e) => e.text == '设备上线'), true);

    // 6) App 下发 cmd feed
    model.feedNow();
    await _pump();
    expect(broker.receivedCmd.last, {'act': 'feed'});

    // 7) App 下发 cmd led
    model.toggleLed(); // 当前 led=true → 关
    await _pump();
    expect(broker.receivedCmd.last, {'act': 'led', 'value': 0});

    // 8) App 下发 cfg portion（三档）
    model.selectPortion(180);
    await _pump();
    expect(broker.receivedCfg.last, {'portion': 180});

    // 9) App 下发 cfg buzz_en
    model.toggleBuzz(); // true → false
    await _pump();
    expect(broker.receivedCfg.last, {'buzz_en': 0});

    // 10) App 下发 cfg 定时阈值（一条报文四字段）
    model.t1 = '07:30';
    model.t2 = '19:45';
    model.hopperLow = 25;
    model.nightLux = 30;
    model.saveSchedule();
    await _pump();
    expect(broker.receivedCfg.last, {
      't1': '07:30',
      't2': '19:45',
      'hopper_low': 25,
      'night_lux': 30,
    });
    expect(model.cfgSentAt, startsWith('已下发 '));

    model.dispose();
    await broker.stop();
  }, timeout: const Timeout(Duration(seconds: 30)));
}

Future<void> _pump() => Future<void>.delayed(const Duration(milliseconds: 120));