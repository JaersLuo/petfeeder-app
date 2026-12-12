/// 凭据持久化（核心需求：登录一次，之后自动重连）。
/// 课设场景用 shared_preferences 明文本地存储（iOS 未签名安装 Keychain 可能不可用），
/// 属用户自建课设服务凭据，指南中已注明。仅在 MQTT connack 成功后写入。
library;

import 'package:shared_preferences/shared_preferences.dart';

class Credentials {
  const Credentials({
    required this.host,
    required this.port,
    required this.user,
    required this.pass,
    required this.deviceId,
  });

  /// 默认预填值（与固件/服务器一致；用户可在连接设置页修改）。
  static const Credentials defaults = Credentials(
    host: '47.106.109.169',
    port: 1883, // 原生 MQTT over TCP，不是网页的 8083 WebSocket
    user: 'petfeeder',
    pass: 'Pet@2026feed',
    deviceId: 'feeder01',
  );

  final String host;
  final int port;
  final String user;
  final String pass;
  final String deviceId;

  Credentials copyWith({
    String? host,
    int? port,
    String? user,
    String? pass,
    String? deviceId,
  }) =>
      Credentials(
        host: host ?? this.host,
        port: port ?? this.port,
        user: user ?? this.user,
        pass: pass ?? this.pass,
        deviceId: deviceId ?? this.deviceId,
      );

  Map<String, Object> toMap() => {
        'host': host,
        'port': port,
        'user': user,
        'pass': pass,
        'deviceId': deviceId,
      };

  static Credentials? fromMap(Map<String, Object?> m) {
    final host = m['host'];
    final port = m['port'];
    final user = m['user'];
    final pass = m['pass'];
    final deviceId = m['deviceId'];
    if (host is! String ||
        port is! int ||
        user is! String ||
        pass is! String ||
        deviceId is! String) {
      return null;
    }
    return Credentials(
        host: host, port: port, user: user, pass: pass, deviceId: deviceId);
  }
}

class CredentialStore {
  static const _kHost = 'pf_host';
  static const _kPort = 'pf_port';
  static const _kUser = 'pf_user';
  static const _kPass = 'pf_pass';
  static const _kDev = 'pf_device';

  /// 读取已存凭据；五字段齐全才返回，否则 null（视为从未登录）。
  Future<Credentials?> load() async {
    final p = await SharedPreferences.getInstance();
    return Credentials.fromMap({
      'host': p.getString(_kHost),
      'port': p.getInt(_kPort),
      'user': p.getString(_kUser),
      'pass': p.getString(_kPass),
      'deviceId': p.getString(_kDev),
    });
  }

  /// 仅在连接成功（connack accepted）后调用。
  Future<void> save(Credentials c) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kHost, c.host);
    await p.setInt(_kPort, c.port);
    await p.setString(_kUser, c.user);
    await p.setString(_kPass, c.pass);
    await p.setString(_kDev, c.deviceId);
  }

  /// 清除已存凭据（需界面二次确认）。
  Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kHost);
    await p.remove(_kPort);
    await p.remove(_kUser);
    await p.remove(_kPass);
    await p.remove(_kDev);
  }
}