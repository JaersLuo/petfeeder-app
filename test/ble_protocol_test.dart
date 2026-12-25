// 蓝牙遥控协议单测：UUID 与固件一致、六个按键的 ASCII 载荷、扫描命中判定。
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:petfeeder_app/ble_protocol.dart';

void main() {
  group('BLE 协议常量', () {
    test('UUID 为标准 128 位格式且与固件 BLE_SVC_UUID / BLE_RX_UUID 一致', () {
      final uuid = RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
      expect(bleServiceUuid, matches(uuid));
      expect(bleRxUuid, matches(uuid));
      expect(bleServiceUuid, '6e400001-b5a3-f393-e0a9-e50e24dcca9e');
      expect(bleRxUuid, '6e400002-b5a3-f393-e0a9-e50e24dcca9e');
      expect(bleDeviceName, 'PetFeeder');
    });
  });

  group('遥控按键载荷', () {
    test('六个按键对应 U/D/L/R/O/B 单字节 ASCII（固件 onWrite 解析）', () {
      const expected = {
        RemoteKey.up: 'U',
        RemoteKey.down: 'D',
        RemoteKey.left: 'L',
        RemoteKey.right: 'R',
        RemoteKey.ok: 'O',
        RemoteKey.back: 'B',
      };
      expect(RemoteKey.values.length, 6);
      expected.forEach((key, ch) {
        expect(remoteKeyChar(key), ch);
        expect(remoteKeyPayload(key), ascii.encode(ch));
        expect(remoteKeyPayload(key).length, 1);
      });
    });
  });

  group('扫描命中判定', () {
    test('广播名以 PetFeeder 开头（忽略大小写与首尾空格）', () {
      expect(isPetFeeder(name: 'PetFeeder'), isTrue);
      expect(isPetFeeder(name: '  petfeeder  '), isTrue);
      expect(isPetFeeder(name: 'PetFeeder-AB12'), isTrue);
      expect(isPetFeeder(name: 'MyPhone'), isFalse);
      expect(isPetFeeder(name: ''), isFalse);
      expect(isPetFeeder(), isFalse);
    });

    test('广播了遥控服务 UUID 也算命中（大小写不敏感）', () {
      expect(isPetFeeder(serviceUuids: const [bleServiceUuid]), isTrue);
      expect(
          isPetFeeder(
              serviceUuids: const ['6E400001-B5A3-F393-E0A9-E50E24DCCA9E']),
          isTrue);
      expect(
          isPetFeeder(
              serviceUuids: const ['00001800-0000-1000-8000-00805f9b34fb']),
          isFalse);
    });
  });
}
