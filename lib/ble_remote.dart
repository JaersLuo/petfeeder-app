/// 蓝牙遥控连接管理（ChangeNotifier）：扫描 → 连接 → 发现服务 → 向 RX 特征写按键字节。
///
/// 只在用户点「连接蓝牙」后才触碰 flutter_blue_plus；平时（以及单元测试里）不产生任何平台调用。
/// 写入协议见 ble_protocol.dart，与固件 v1.6 的 BLE GATT 服务一一对应。
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'ble_protocol.dart';

enum BlePhase { idle, scanning, connecting, connected, error }

class BleRemote extends ChangeNotifier {
  BlePhase phase = BlePhase.idle;
  String statusText = '蓝牙未连接';
  String? lastError;

  BluetoothDevice? _device;
  BluetoothCharacteristic? _rx;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  Completer<BluetoothDevice?>? _scanHit;
  int _gen = 0; // 连接代数：disconnect/重连会让进行中的流程作废
  bool _disposed = false;

  /// 是否可以发按键（已连接且拿到了 RX 特征）。
  bool get ready => phase == BlePhase.connected && _rx != null;

  void _set(BlePhase p, String text, {String? error}) {
    phase = p;
    statusText = text;
    lastError = error;
    if (!_disposed) notifyListeners();
  }

  /// 扫描并连接喂食器（12s 扫描超时、15s 连接超时）。进行中或已连接时不重复发起。
  Future<void> connect() async {
    if (phase == BlePhase.scanning || phase == BlePhase.connecting) return;
    final gen = ++_gen;
    bool stale() => gen != _gen || _disposed;
    _set(BlePhase.scanning, '扫描中…');
    try {
      if (!await FlutterBluePlus.isSupported) {
        _set(BlePhase.error, '连接失败', error: '本机不支持蓝牙 BLE');
        return;
      }
      if (stale()) return;
      final st = await FlutterBluePlus.adapterState.first.timeout(
        const Duration(seconds: 4),
        onTimeout: () => BluetoothAdapterState.unknown,
      );
      if (stale()) return;
      if (st == BluetoothAdapterState.unauthorized) {
        _set(BlePhase.error, '连接失败', error: '未授予蓝牙权限，请在系统设置里允许');
        return;
      }
      if (st != BluetoothAdapterState.on) {
        if (!Platform.isAndroid) {
          _set(BlePhase.error, '连接失败', error: '请先在系统设置里打开蓝牙');
          return;
        }
        await FlutterBluePlus.turnOn(); // Android 会弹系统开关；iOS 只能提示
        if (stale()) return;
      }

      // 扫描：按遥控服务 UUID 过滤；广播名以 PetFeeder 开头或带该服务的都算命中
      final hit = Completer<BluetoothDevice?>();
      _scanHit = hit;
      await _scanSub?.cancel();
      _scanSub = FlutterBluePlus.scanResults.listen((results) {
        if (hit.isCompleted) return;
        for (final r in results) {
          final adv = r.advertisementData;
          final name = adv.advName.isNotEmpty ? adv.advName : r.device.platformName;
          if (isPetFeeder(
            name: name,
            serviceUuids: adv.serviceUuids.map((g) => g.str),
          )) {
            hit.complete(r.device);
            return;
          }
        }
      });
      await FlutterBluePlus.startScan(
        withServices: [Guid(bleServiceUuid)],
        timeout: const Duration(seconds: 12),
      );
      final dev = await hit.future.timeout(
        const Duration(seconds: 14),
        onTimeout: () => null,
      );
      if (stale()) return; // 已被取消/断开
      await _stopScan();
      if (dev == null) {
        _set(BlePhase.error, '连接失败',
            error: '没扫到喂食器：确认设备已上电、手机蓝牙已打开且距离在 2 米内');
        return;
      }

      _set(BlePhase.connecting, '连接中…');
      _device = dev;
      await _connSub?.cancel();
      _connSub = dev.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) _onLost();
      });
      await dev.connect(timeout: const Duration(seconds: 15));
      if (stale()) return;
      final services = await dev.discoverServices();
      if (stale()) return;
      BluetoothCharacteristic? rx;
      for (final s in services) {
        if (s.uuid.str.toLowerCase() != bleServiceUuid) continue;
        for (final c in s.characteristics) {
          if (c.uuid.str.toLowerCase() == bleRxUuid) rx = c;
        }
      }
      if (rx == null) {
        await dev.disconnect();
        _device = null;
        _set(BlePhase.error, '连接失败', error: '设备没有遥控服务（固件需 v1.6 及以上）');
        return;
      }
      _rx = rx;
      _set(BlePhase.connected, '蓝牙已连接');
    } catch (e) {
      if (stale()) return;
      await _stopScan();
      _set(BlePhase.error, '连接失败', error: _friendly(e));
    } finally {
      _scanHit = null;
    }
  }

  /// 主动断开（已连接时）或取消进行中的扫描/连接。
  Future<void> disconnect() async {
    _gen++; // 让进行中的 connect 作废
    final hit = _scanHit;
    _scanHit = null;
    if (hit != null && !hit.isCompleted) hit.complete(null);
    await _stopScan();
    await _connSub?.cancel();
    _connSub = null;
    final dev = _device;
    _device = null;
    _rx = null;
    if (dev != null) {
      try {
        await dev.disconnect();
      } catch (_) {}
    }
    _set(BlePhase.idle, '蓝牙未连接');
  }

  /// 发送一个遥控按键（单字节 ASCII，带应答写入）。
  Future<void> send(RemoteKey key) async {
    final rx = _rx;
    if (rx == null || phase != BlePhase.connected) {
      _set(phase, statusText, error: '蓝牙未连接，按键未发送');
      return;
    }
    try {
      await rx.write(remoteKeyPayload(key));
    } catch (e) {
      _set(BlePhase.error, '连接失败', error: '发送失败：${_friendly(e)}');
    }
  }

  Future<void> _stopScan() async {
    await _scanSub?.cancel();
    _scanSub = null;
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
  }

  void _onLost() {
    _rx = null;
    _device = null;
    if (phase == BlePhase.connected) _set(BlePhase.idle, '蓝牙已断开');
  }

  static String _friendly(Object e) {
    final s = e.toString();
    if (s.contains('MissingPluginException')) return '当前环境不支持蓝牙';
    if (s.contains('timeout') || s.contains('Timeout')) {
      return '连接超时：请确认喂食器已上电且在 2 米内';
    }
    if (s.contains('permission') || s.contains('PERMISSION')) {
      return '缺少蓝牙权限：请在系统设置里允许';
    }
    return s.length > 90 ? '${s.substring(0, 90)}…' : s;
  }

  @override
  void dispose() {
    _disposed = true;
    _gen++;
    _scanSub?.cancel();
    _connSub?.cancel();
    final dev = _device;
    _device = null;
    _rx = null;
    if (dev != null) dev.disconnect().catchError((Object _) {});
    super.dispose();
  }
}
