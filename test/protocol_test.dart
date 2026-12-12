// 协议单元测试（纯 Dart，不依赖真机/网络）。
// 断言与固件 v1.5 publishTelemetry/publishState/onMqtt 及网页 v1.5 行为逐字段一致。
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:petfeeder_app/protocol.dart';

void main() {
  group('主题构造（§3 六主题）', () {
    test('前缀 petfeeder/{device_id}/，六主题齐全', () {
      final t = Topics('feeder01');
      expect(t.telemetry, 'petfeeder/feeder01/telemetry');
      expect(t.state, 'petfeeder/feeder01/state');
      expect(t.cmd, 'petfeeder/feeder01/cmd');
      expect(t.cfg, 'petfeeder/feeder01/cfg');
      expect(t.event, 'petfeeder/feeder01/event');
      expect(t.lwt, 'petfeeder/feeder01/lwt');
      expect(t.subscribeTopics,
          [t.telemetry, t.state, t.event, t.lwt]); // 订阅四主题
    });

    test('设备ID可自定义', () {
      expect(Topics('feeder02').cmd, 'petfeeder/feeder02/cmd');
    });
  });

  group('telemetry 解析（缺省字段判空）', () {
    test('满字段报文（固件 publishTelemetry 全量）', () {
      // 与固件 v1.5 字段一一对应；ts=millis/1000 非墙钟
      const raw = '{"dev":"feeder01","ts":123,"hopper":76,"bowl_cm":14.3,'
          '"light":40,"temp":26.5,"hum":62,"gq":1,"gqs":2,"feed_count":5,'
          '"last_feed":"08:00","next_feed":"18:00","led":1,"buzz":0,'
          '"dht":1,"low":0}';
      final d = Telemetry.fromJson(decodePayload(raw)!);
      expect(d.dev, 'feeder01');
      expect(d.ts, 123);
      expect(d.hopper, 76);
      expect(d.bowlCm, 14.3);
      expect(d.light, 40);
      expect(d.temp, 26.5);
      expect(d.hum, 62);
      expect(d.gq, 1);
      expect(d.gqs, 2);
      expect(d.feedCount, 5);
      expect(d.lastFeed, '08:00');
      expect(d.nextFeed, '18:00');
      expect(d.led, true);
      expect(d.buzz, false);
      expect(d.dht, true);
      expect(d.low, false);
    });

    test('DHT 缺失/超声波超时：bowl_cm/temp/hum 可缺，全部为 null 不崩溃', () {
      const raw = '{"dev":"feeder01","ts":9,"hopper":0,"light":10,'
          '"gq":0,"gqs":0,"feed_count":0,"last_feed":"--:--",'
          '"next_feed":"18:00","led":0,"buzz":0,"dht":0,"low":1}';
      final d = Telemetry.fromJson(decodePayload(raw)!);
      expect(d.bowlCm, isNull);
      expect(d.temp, isNull);
      expect(d.hum, isNull);
      expect(d.low, true);
      expect(d.dht, false);
    });

    test('空对象/非法 JSON 安全', () {
      final d = Telemetry.fromJson(decodePayload('{}')!);
      expect(d.hopper, isNull);
      expect(d.gq, isNull);
      expect(decodePayload('not json'), isNull);
      expect(decodePayload('[1,2]'), isNull);
      expect(decodePayload(''), isNull);
    });
  });

  group('state 解析（retain 配置回显）', () {
    test('固件 publishState 全字段', () {
      const raw = '{"dev":"feeder01","t1":"08:00","t2":"18:00","portion":90,'
          '"plabel":"Mid","hopper_low":20,"buzz_en":1,"night_lux":25,'
          '"period_s":2,"fw":"1.5"}';
      final d = DeviceState.fromJson(decodePayload(raw)!);
      expect(d.t1, '08:00');
      expect(d.t2, '18:00');
      expect(d.portion, 90);
      expect(d.plabel, 'Mid');
      expect(d.hopperLow, 20);
      expect(d.buzzEn, true);
      expect(d.nightLux, 25);
      expect(d.periodS, 2);
      expect(d.fw, '1.5');
    });
  });

  group('三档出粮量映射（与固件 portionNorm 完全一致）', () {
    test('边界值：>=135→180，>=68→90，否则45', () {
      expect(portionNorm(0), 45);
      expect(portionNorm(45), 45);
      expect(portionNorm(67), 45);
      expect(portionNorm(68), 90);
      expect(portionNorm(90), 90);
      expect(portionNorm(134), 90);
      expect(portionNorm(135), 180);
      expect(portionNorm(180), 180);
      expect(portionNorm(255), 180); // 旧NVS任意角度自动归档
      expect(portionNorm(-3), 45);
    });

    test('档位标签与网页一致', () {
      expect(portionLevels[0].label, '一点点');
      expect(portionLevels[1].label, '刚好');
      expect(portionLevels[2].label, '管饱');
      expect(portionLevels.map((e) => e.deg).toList(), [45, 90, 180]);
      expect(portionLevels.map((e) => e.plabel).toList(), ['Min', 'Mid', 'Max']);
    });
  });

  group('粮质量渲染（四档四色四文案，与网页 v1.5 一致）', () {
    test('名称/提示/颜色', () {
      expect(grainNames, ['优良', '良好', '一般', '差']);
      expect(grainTips[0], '储粮环境适宜');
      expect(grainTips[3], '建议更换粮食，检查料仓密封与存放环境');
      expect(grainColorValues, [0xFF2E9E5B, 0xFF7CC79A, 0xFFE8912D, 0xFFE04B4B]);
    });

    test('等级钳制 0~3（网页 Math.max/min 行为）', () {
      expect(grainClamp(-1), 0);
      expect(grainClamp(0), 0);
      expect(grainClamp(3), 3);
      expect(grainClamp(9), 3);
    });
  });

  group('下行报文构造（App→设备，QoS1）', () {
    test('cmd feed / led', () {
      expect(jsonEncode(feedCmd()), '{"act":"feed"}');
      expect(jsonEncode(ledCmd(true)), '{"act":"led","value":1}');
      expect(jsonEncode(ledCmd(false)), '{"act":"led","value":0}');
    });

    test('cfg portion 先归一再下发', () {
      expect(jsonEncode(portionCfg(180)), '{"portion":180}');
      expect(jsonEncode(portionCfg(100)), '{"portion":90}'); // 设备也会归档，双保险
    });

    test('cfg buzz_en', () {
      expect(jsonEncode(buzzCfg(true)), '{"buzz_en":1}');
      expect(jsonEncode(buzzCfg(false)), '{"buzz_en":0}');
    });

    test('cfg 定时阈值一条报文（t1/t2/hopper_low/night_lux），越界钳制', () {
      final j = scheduleCfg(
          t1: '07:30', t2: '19:45', hopperLow: 25, nightLux: 30);
      expect(j, {
        't1': '07:30',
        't2': '19:45',
        'hopper_low': 25,
        'night_lux': 30,
      });
      final clamped = scheduleCfg(
          t1: '08:00', t2: '18:00', hopperLow: 999, nightLux: -5);
      expect(clamped['hopper_low'], 100);
      expect(clamped['night_lux'], 0);
    });
  });

  group('event / lwt 解析', () {
    test('event 七种 type 均可解析', () {
      for (final type in ['feed', 'boot', 'cfg', 'key', 'sensor', 'grain', 'low']) {
        final e = DeviceEvent.fromJson(
            decodePayload('{"type":"$type","msg":"中文消息","ts":42}')!);
        expect(e.type, type);
        expect(e.msg, '中文消息');
        expect(e.ts, 42);
      }
    });

    test('lwt online 1/0', () {
      final on = Lwt.fromJson(decodePayload('{"online":1,"dev":"feeder01"}')!);
      final off = Lwt.fromJson(decodePayload('{"online":0,"dev":"feeder01"}')!);
      expect(on.online, true);
      expect(off.online, false);
      expect(off.dev, 'feeder01');
    });
  });

  group('UTF-8 中文载荷（MQTT 字节流编解码）', () {
    test('中文事件消息经 UTF-8 编解码往返一致', () {
      const msg = '配置已保存NVS';
      final bytes = utf8.encode('{"type":"cfg","msg":"$msg","ts":1}');
      final decoded = decodePayload(utf8.decode(bytes))!;
      expect(decoded['msg'], msg);
    });
  });
}