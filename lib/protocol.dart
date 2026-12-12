/// PetFeeder MQTT 协议层（纯 Dart，可单测）。
/// 与固件 v1.5（firmware/petfeeder/petfeeder.ino）逐字段对齐：
/// 主题前缀 petfeeder/{device_id}/，六主题 telemetry/state/cmd/cfg/event/lwt。
library;

import 'dart:convert';

/// 六主题集合。
class Topics {
  Topics(this.deviceId)
      : base = 'petfeeder/$deviceId/',
        telemetry = 'petfeeder/$deviceId/telemetry',
        state = 'petfeeder/$deviceId/state',
        cmd = 'petfeeder/$deviceId/cmd',
        cfg = 'petfeeder/$deviceId/cfg',
        event = 'petfeeder/$deviceId/event',
        lwt = 'petfeeder/$deviceId/lwt';

  final String deviceId;
  final String base;
  final String telemetry;
  final String state;
  final String cmd;
  final String cfg;
  final String event;
  final String lwt;

  /// 订阅的四个上行主题（QoS1）。
  List<String> get subscribeTopics => [telemetry, state, event, lwt];
}

int? _asInt(Object? v) => v is num ? v.toInt() : null;
double? _asDouble(Object? v) => v is num ? v.toDouble() : null;
String? _asString(Object? v) => v is String ? v : null;
bool? _asFlag(Object? v) {
  final i = _asInt(v);
  return i == null ? null : i != 0;
}

/// 安全 JSON 解码：非法载荷返回 null（与网页 try/catch 行为一致）。
Map<String, dynamic>? decodePayload(String raw) {
  try {
    final v = jsonDecode(raw);
    return v is Map<String, dynamic> ? v : null;
  } catch (_) {
    return null;
  }
}

/// 遥测（telemetry，QoS0，周期默认 2s）。缺省字段可能不存在，全部可空。
/// 注意 ts = millis()/1000，是设备运行秒，不是墙钟。
class Telemetry {
  const Telemetry({
    this.dev,
    this.ts,
    this.hopper,
    this.bowlCm,
    this.light,
    this.temp,
    this.hum,
    this.gq,
    this.gqs,
    this.feedCount,
    this.lastFeed,
    this.nextFeed,
    this.led,
    this.buzz,
    this.dht,
    this.low,
  });

  factory Telemetry.fromJson(Map<String, dynamic> j) => Telemetry(
        dev: _asString(j['dev']),
        ts: _asInt(j['ts']),
        hopper: _asInt(j['hopper']),
        bowlCm: _asDouble(j['bowl_cm']),
        light: _asInt(j['light']),
        temp: _asDouble(j['temp']),
        hum: _asInt(j['hum']),
        gq: _asInt(j['gq']),
        gqs: _asInt(j['gqs']),
        feedCount: _asInt(j['feed_count']),
        lastFeed: _asString(j['last_feed']),
        nextFeed: _asString(j['next_feed']),
        led: _asFlag(j['led']),
        buzz: _asFlag(j['buzz']),
        dht: _asFlag(j['dht']),
        low: _asFlag(j['low']),
      );

  final String? dev;
  final int? ts;
  final int? hopper; // 0~100 整数 %
  final double? bowlCm; // 浮点，可能缺
  final int? light; // 0~100
  final double? temp; // 浮点 1 位小数，可能缺
  final int? hum; // 整数，可能缺
  final int? gq; // 0~3 粮质量等级
  final int? gqs; // 风险分 0~12
  final int? feedCount;
  final String? lastFeed; // "HH:MM"
  final String? nextFeed; // "HH:MM"
  final bool? led;
  final bool? buzz; // 提示音进行中
  final bool? dht;
  final bool? low; // 缺粮
}

/// 配置回显（state，QoS1 retain，连接后立刻收到）。
class DeviceState {
  const DeviceState({
    this.dev,
    this.t1,
    this.t2,
    this.portion,
    this.plabel,
    this.hopperLow,
    this.buzzEn,
    this.nightLux,
    this.periodS,
    this.fw,
  });

  factory DeviceState.fromJson(Map<String, dynamic> j) => DeviceState(
        dev: _asString(j['dev']),
        t1: _asString(j['t1']),
        t2: _asString(j['t2']),
        portion: _asInt(j['portion']),
        plabel: _asString(j['plabel']),
        hopperLow: _asInt(j['hopper_low']),
        buzzEn: _asFlag(j['buzz_en']),
        nightLux: _asInt(j['night_lux']),
        periodS: _asInt(j['period_s']),
        fw: _asString(j['fw']),
      );

  final String? dev;
  final String? t1; // "HH:MM"
  final String? t2;
  final int? portion; // 45/90/180
  final String? plabel; // Min/Mid/Max
  final int? hopperLow; // 0~100
  final bool? buzzEn;
  final int? nightLux; // 0~100
  final int? periodS; // 1~60
  final String? fw; // "1.5"
}

/// 事件（event，QoS0）。type ∈ feed/boot/cfg/key/sensor/grain/low。
class DeviceEvent {
  const DeviceEvent({this.type, this.msg, this.ts});

  factory DeviceEvent.fromJson(Map<String, dynamic> j) => DeviceEvent(
        type: _asString(j['type']),
        msg: _asString(j['msg']),
        ts: _asInt(j['ts']),
      );

  final String? type;
  final String? msg;
  final int? ts; // 秒（设备运行秒）
}

/// 遗嘱（lwt，QoS1 retain）：{"online":1或0,"dev":"feeder01"}。
class Lwt {
  const Lwt({this.online, this.dev});

  factory Lwt.fromJson(Map<String, dynamic> j) => Lwt(
        online: _asFlag(j['online']),
        dev: _asString(j['dev']),
      );

  final bool? online;
  final String? dev;
}

/// 三档出粮量（与固件 portionNorm 完全一致：>=135→180，>=68→90，否则 45）。
int portionNorm(int deg) => deg >= 135 ? 180 : (deg >= 68 ? 90 : 45);

/// 档位定义：角度 / 中文名 / 固件 plabel。
const List<({int deg, String label, String plabel})> portionLevels = [
  (deg: 45, label: '一点点', plabel: 'Min'),
  (deg: 90, label: '刚好', plabel: 'Mid'),
  (deg: 180, label: '管饱', plabel: 'Max'),
];

/// 粮质量四档（与网页 v1.5 一致；四色是全 UI 唯一的语义色例外）。
const List<String> grainNames = ['优良', '良好', '一般', '差'];
const List<String> grainTips = [
  '储粮环境适宜',
  '环境略偏温湿，注意观察',
  '温湿偏高持续，建议尽快用粮',
  '建议更换粮食，检查料仓密封与存放环境',
];
const List<int> grainColorValues = [
  0xFF2E9E5B, // 优良 绿
  0xFF7CC79A, // 良好 淡绿
  0xFFE8912D, // 一般 橙
  0xFFE04B4B, // 差 红
];

/// 等级钳制到 0~3（与网页 Math.max(0,Math.min(3,gq)) 一致）。
int grainClamp(int gq) => gq < 0 ? 0 : (gq > 3 ? 3 : gq);

/// ---- 下行报文构造（App→设备，QoS1） ----

/// cmd：立即喂食一次。
Map<String, dynamic> feedCmd() => {'act': 'feed'};

/// cmd：LED 灯开关（手动开=常亮）。
Map<String, dynamic> ledCmd(bool on) => {'act': 'led', 'value': on ? 1 : 0};

/// cfg：出粮量三档（任意值设备自动归档，这里先归一再发）。
Map<String, dynamic> portionCfg(int deg) => {'portion': portionNorm(deg)};

/// cfg：提示音总开关（设备 NVS 保存）。
Map<String, dynamic> buzzCfg(bool on) => {'buzz_en': on ? 1 : 0};

/// cfg：定时与阈值，一条报文带 t1/t2/hopper_low/night_lux。
Map<String, dynamic> scheduleCfg({
  required String t1,
  required String t2,
  required int hopperLow,
  required int nightLux,
}) =>
    {
      't1': t1,
      't2': t2,
      'hopper_low': hopperLow.clamp(0, 100),
      'night_lux': nightLux.clamp(0, 100),
    };