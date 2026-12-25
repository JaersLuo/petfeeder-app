/// 蓝牙遥控卡：手机连上喂食器蓝牙后，用遥控器布局的按键操作 OLED。
/// 状态页：左右翻页、OK 进入设置；设置页：上下选择、OK 编辑/保存、返回退出。
/// 设置界面仅此处（蓝牙）可操作，设备上的物理按键不进入设置。
library;

import 'package:flutter/material.dart';

import 'ble_protocol.dart';
import 'ble_remote.dart';
import 'neu.dart';

class RemoteCard extends StatefulWidget {
  const RemoteCard({super.key});

  @override
  State<RemoteCard> createState() => _RemoteCardState();
}

class _RemoteCardState extends State<RemoteCard> {
  late final BleRemote _ble = BleRemote();

  @override
  void dispose() {
    _ble.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _ble,
      builder: (context, _) {
        final phase = _ble.phase;
        final connected = phase == BlePhase.connected;
        final busy = phase == BlePhase.scanning || phase == BlePhase.connecting;
        final dot = switch (phase) {
          BlePhase.connected => Neu.mint,
          BlePhase.error => Neu.coral,
          _ => Neu.muted,
        };
        final buttonLabel = switch (phase) {
          BlePhase.connected => '断开',
          BlePhase.scanning => '取消',
          BlePhase.connecting => '连接中…',
          _ => '连接蓝牙',
        };
        return NeuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Neu.label('蓝牙遥控 · OLED 设置'),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: NeuPill(text: _ble.statusText, dotColor: dot),
                    ),
                  ),
                  const SizedBox(width: 12),
                  NeuButton(
                    label: buttonLabel,
                    danger: connected,
                    enabled: phase != BlePhase.connecting,
                    onTap: connected || busy ? _ble.disconnect : _ble.connect,
                  ),
                ],
              ),
              if (_ble.lastError != null) ...[
                const SizedBox(height: 8),
                Text(_ble.lastError!,
                    style: const TextStyle(fontSize: 12, color: Neu.coral)),
              ],
              const SizedBox(height: 12),
              Text(
                connected
                    ? '已连接：下面的按键直接操作设备上的 OLED 屏幕。'
                    : '先点「连接蓝牙」：手机蓝牙需打开，并靠近喂食器 2 米内。',
                style: Neu.hintStyle,
              ),
              const SizedBox(height: 16),
              _dpad(),
              const SizedBox(height: 12),
              Center(child: _backButton()),
              const SizedBox(height: 12),
              const Text(
                '状态页：左右翻页，OK 进入设置。设置页：上下选择，OK 编辑/保存，返回退出；'
                '编辑时上下调值、左右切换。',
                style: Neu.hintStyle,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _dpad() {
    final on = _ble.ready;
    Widget key(IconData icon, RemoteKey k) => NeuRoundButton(
          onTap: () => _ble.send(k),
          enabled: on,
          child: Icon(icon),
        );
    const gap = SizedBox(width: 8, height: 8);
    const hole = SizedBox(width: 56, height: 56);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [hole, gap, key(Icons.keyboard_arrow_up_rounded, RemoteKey.up), gap, hole],
        ),
        gap,
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            key(Icons.keyboard_arrow_left_rounded, RemoteKey.left),
            gap,
            NeuRoundButton(
              onTap: () => _ble.send(RemoteKey.ok),
              enabled: on,
              primary: true,
              child: const Text('OK'),
            ),
            gap,
            key(Icons.keyboard_arrow_right_rounded, RemoteKey.right),
          ],
        ),
        gap,
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [hole, gap, key(Icons.keyboard_arrow_down_rounded, RemoteKey.down), gap, hole],
        ),
      ],
    );
  }

  Widget _backButton() {
    return NeuRoundButton(
      onTap: () => _ble.send(RemoteKey.back),
      enabled: _ble.ready,
      width: 120,
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.undo_rounded, size: 18),
          SizedBox(width: 6),
          Text('返回'),
        ],
      ),
    );
  }
}
