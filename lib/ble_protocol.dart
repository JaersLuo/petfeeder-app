/// PetFeeder 蓝牙遥控协议（纯 Dart，可单测）。
/// 与固件 v1.6（firmware/petfeeder/petfeeder.ino 的 BLE_* 常量）逐项对齐：
///   服务 = Nordic UART Service(NUS)；向 RX 特征写 1 字节 ASCII：U/D/L/R/O/B。
library;

import 'dart:convert';

/// GATT 服务 UUID（固件 BLE_SVC_UUID）。
const String bleServiceUuid = '6e400001-b5a3-f393-e0a9-e50e24dcca9e';

/// 按键写入特征 UUID（固件 BLE_RX_UUID，属性 WRITE | WRITE_NR）。
const String bleRxUuid = '6e400002-b5a3-f393-e0a9-e50e24dcca9e';

/// 固件蓝牙广播名（BLE_NAME）。
const String bleDeviceName = 'PetFeeder';

/// 遥控器六个按键。
enum RemoteKey { up, down, left, right, ok, back }

const Map<RemoteKey, String> _keyChars = {
  RemoteKey.up: 'U',
  RemoteKey.down: 'D',
  RemoteKey.left: 'L',
  RemoteKey.right: 'R',
  RemoteKey.ok: 'O',
  RemoteKey.back: 'B',
};

/// 按键对应的 ASCII 字符（固件 onWrite 解析，大小写均可）。
String remoteKeyChar(RemoteKey key) => _keyChars[key]!;

/// 写入 RX 特征的字节（单字节 ASCII）。
List<int> remoteKeyPayload(RemoteKey key) => ascii.encode(remoteKeyChar(key));

/// 扫描结果是否为本项目的喂食器：广播名以 PetFeeder 开头，或广播了遥控服务 UUID。
bool isPetFeeder({String? name, Iterable<String> serviceUuids = const []}) {
  final n = (name ?? '').trim().toLowerCase();
  if (n.startsWith(bleDeviceName.toLowerCase())) return true;
  return serviceUuids.any((u) => u.toLowerCase() == bleServiceUuid);
}
