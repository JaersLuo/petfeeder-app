/// 连接设置页（独立页）：五字段表单 + 连接 + 清除凭据（二次确认）+ 演示模式。
/// 已保存密码显示为 ••••••，不整段回显；输入框默认 obscure，眼睛可切换明文。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_model.dart';
import 'credentials.dart';
import 'neu.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final AppModel _m = context.read<AppModel>();
  late final TextEditingController _host =
      TextEditingController(text: _m.form.host);
  late final TextEditingController _port =
      TextEditingController(text: '${_m.form.port}');
  late final TextEditingController _user =
      TextEditingController(text: _m.form.user);
  late final TextEditingController _pass = TextEditingController();
  late final TextEditingController _dev =
      TextEditingController(text: _m.form.deviceId);
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    // 已存密码不整段回显：掩码输入框内预填真实值（obscure 显示为圆点），
    // 眼睛切换可见；用户不改则原样沿用。
    _pass.text = _m.form.pass;
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _user.dispose();
    _pass.dispose();
    _dev.dispose();
    super.dispose();
  }

  Credentials _formCredentials() {
    final port = int.tryParse(_port.text.trim()) ?? 1883;
    return Credentials(
      host: _host.text.trim(),
      port: port,
      user: _user.text.trim(),
      pass: _pass.text,
      deviceId: _dev.text.trim().isEmpty ? 'feeder01' : _dev.text.trim(),
    );
  }

  Future<void> _connect() async {
    final c = _formCredentials();
    if (c.host.isEmpty) {
      _toast('请填写服务器地址');
      return;
    }
    _m.form = c;
    await _m.connectFromForm();
    if (!mounted) return;
    if (_m.phase == ConnPhase.connected) {
      _toast('连接成功，凭据已保存到本机');
    }
  }

  void _toast(String s) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(s, style: const TextStyle(fontSize: 14)),
        backgroundColor: Neu.text,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _clearCredentials() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Neu.base,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Neu.rCard)),
        title: const Text('清除已存凭据？',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
        content: const Text(
            '将删除本机保存的服务器/端口/用户/密码/设备ID，并断开当前连接。下次启动需要重新填写。此操作不可撤销。',
            style: TextStyle(fontSize: 14, height: 1.6)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消', style: TextStyle(color: Neu.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认清除',
                style: TextStyle(
                    color: Neu.coral, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _m.clearCredentials();
      if (!mounted) return;
      setState(() {
        _host.text = _m.form.host;
        _port.text = '${_m.form.port}';
        _user.text = _m.form.user;
        _pass.text = Credentials.defaults.pass;
        _dev.text = _m.form.deviceId;
      });
      _toast('已清除本机凭据');
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.watch<AppModel>();
    final dotColor = switch (m.phase) {
      ConnPhase.connected || ConnPhase.demo => Neu.mint,
      ConnPhase.error || ConnPhase.reconnecting => Neu.coral,
      _ => Neu.muted,
    };
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Neu.base,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text('连接设置',
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w600, color: Neu.text)),
        iconTheme: const IconThemeData(color: Neu.text),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NeuCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Neu.label('MQTT over TCP · 直连 1883')),
                        const SizedBox(width: 8),
                        NeuPill(text: m.statusText, dotColor: dotColor),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('固件版本：${m.fw}', style: Neu.hintStyle),
                    if (m.saved != null) ...[
                      const SizedBox(height: 4),
                      Text(
                          '已保存凭据：${m.saved!.host}:${m.saved!.port} · ${m.saved!.user} · •••••• · ${m.saved!.deviceId}',
                          style: Neu.hintStyle),
                    ],
                    if (m.lastError != null) ...[
                      const SizedBox(height: 8),
                      Text(m.lastError!,
                          style:
                              const TextStyle(fontSize: 12, color: Neu.coral)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              NeuCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Neu.label('服务器'),
                    const SizedBox(height: 8),
                    NeuTextField(controller: _host, hint: '47.106.109.169'),
                    const SizedBox(height: 16),
                    Neu.label('端口（TCP，默认 1883）'),
                    const SizedBox(height: 8),
                    NeuTextField(
                        controller: _port,
                        hint: '1883',
                        keyboardType: TextInputType.number),
                    const SizedBox(height: 16),
                    Neu.label('MQTT 用户'),
                    const SizedBox(height: 8),
                    NeuTextField(controller: _user, hint: 'petfeeder'),
                    const SizedBox(height: 16),
                    Neu.label('MQTT 密码'),
                    const SizedBox(height: 8),
                    NeuTextField(
                      controller: _pass,
                      obscure: _obscure,
                      hint: '与固件/服务器一致',
                      suffix: GestureDetector(
                        onTap: () => setState(() => _obscure = !_obscure),
                        child: Icon(
                          _obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 20,
                          color: Neu.muted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Neu.label('设备 ID'),
                    const SizedBox(height: 8),
                    NeuTextField(controller: _dev, hint: 'feeder01'),
                    const SizedBox(height: 16),
                    NeuButton(
                      label: m.phase == ConnPhase.connecting
                          ? '连接中…'
                          : '连接（成功后自动保存凭据）',
                      primary: true,
                      big: true,
                      enabled: m.phase != ConnPhase.connecting,
                      onTap: _connect,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'App 用原生 MQTT over TCP 直连 1883（不是网页的 8083 WebSocket）。'
                      '首次连接成功后五字段保存到手机本地，之后启动自动连接，不用再输密码。'
                      '课设场景为明文本地存储，请勿用于生产环境。',
                      style: Neu.hintStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              NeuCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Neu.label('离线演示 / 凭据管理'),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: NeuButton(
                            label: m.isDemo ? '退出演示模式' : '演示模式',
                            onTap: () {
                              if (m.isDemo) {
                                m.disconnect();
                              } else {
                                m.startDemo();
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: NeuButton(
                            label: '断开连接',
                            enabled: m.phase == ConnPhase.connected ||
                                m.phase == ConnPhase.reconnecting,
                            onTap: m.disconnect,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    NeuButton(
                      label: '清除已存凭据',
                      danger: true,
                      enabled: m.saved != null,
                      onTap: _clearCredentials,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '演示模式不连服务器，模拟数据轮播（粮质量每15s换档），便于答辩离线演示。'
                      '清除凭据需二次确认；自动连接失败不会清除已存凭据。',
                      style: Neu.hintStyle,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}