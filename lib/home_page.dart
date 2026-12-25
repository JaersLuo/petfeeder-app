/// 主页：单列卡片滚动，顺序与网页 v1.5 完全一致（§4 功能清单）。
/// 顶栏 → 粮质量卡 → 实时数据卡 → 远程控制卡 → 定时与阈值卡 → 蓝牙遥控卡 → 事件日志卡。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_model.dart';
import 'neu.dart';
import 'protocol.dart';
import 'remote_card.dart';
import 'settings_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final m = context.watch<AppModel>();
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context, m),
              const SizedBox(height: 24),
              _grainCard(m),
              const SizedBox(height: 24),
              _realtimeCard(m),
              const SizedBox(height: 24),
              _controlCard(m),
              const SizedBox(height: 24),
              _scheduleCard(context, m),
              const SizedBox(height: 24),
              const RemoteCard(), // v1.3 蓝牙遥控（事件日志前）
              const SizedBox(height: 24),
              _logCard(m),
              const SizedBox(height: 32),
              const Text(
                '单片机原理与应用 · 物联网控制技术 · 物联网通信技术 共用课设 | 新拟物风格',
                textAlign: TextAlign.center,
                style: Neu.hintStyle,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---- 1. 顶栏：标题 + 连接状态 pill + 设置入口 ----
  Widget _header(BuildContext context, AppModel m) {
    final dotColor = switch (m.phase) {
      ConnPhase.connected || ConnPhase.demo => Neu.mint,
      ConnPhase.error || ConnPhase.reconnecting => Neu.coral,
      _ => Neu.muted,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Neu.label('PetFeeder · IoT Console'),
                  const SizedBox(height: 4),
                  const Text('宠物定时喂食器',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          letterSpacing: -0.22)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            NeuPill(text: m.statusText, dotColor: dotColor),
            const SizedBox(width: 8),
            _settingsButton(context),
          ],
        ),
        if (m.phase == ConnPhase.connected && !m.deviceOnline) ...[
          const SizedBox(height: 8),
          const Text('设备离线（无遥测/遗嘱离线），App 与服务器连接正常',
              style: TextStyle(fontSize: 12, color: Neu.coral)),
        ],
        if (m.phase == ConnPhase.error && m.lastError != null) ...[
          const SizedBox(height: 8),
          Text(m.lastError!, style: const TextStyle(fontSize: 12, color: Neu.coral)),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: NeuButton(
              label: '去设置',
              primary: true,
              onTap: () => _openSettings(context),
            ),
          ),
        ],
      ],
    );
  }

  Widget _settingsButton(BuildContext context) {
    return GestureDetector(
      onTap: () => _openSettings(context),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Neu.base,
          borderRadius: BorderRadius.circular(Neu.rBtn),
          boxShadow: neuRaised(small: true),
        ),
        child: const Icon(Icons.settings_outlined, size: 20, color: Neu.muted),
      ),
    );
  }

  void _openSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsPage()),
    );
  }

  // ---- 2. 粮质量卡（最前）：四色大字 + 温湿度小字 + 提示 ----
  Widget _grainCard(AppModel m) {
    final gq = m.ui.gq;
    final hasGq = gq >= 0 && gq <= 3;
    final color = hasGq ? Color(grainColorValues[gq]) : Neu.muted;
    final tip = hasGq ? grainTips[gq] : '基于料仓温湿度逐日评估（高温高湿易霉变）';
    return NeuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Neu.label('粮质量 · 储粮环境评估'),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(hasGq ? grainNames[gq] : '--',
                    style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                        color: color)),
              ),
              Text('温度 ${m.ui.temp}°C · 湿度 ${m.ui.hum}%',
                  style: const TextStyle(fontSize: 12, color: Neu.muted)),
            ],
          ),
          const SizedBox(height: 4),
          Text(tip,
              style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: hasGq && gq == 3 ? Neu.coral : Neu.muted)),
        ],
      ),
    );
  }

  // ---- 3. 实时数据卡：2×2 宫格 ----
  Widget _realtimeCard(AppModel m) {
    return NeuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Neu.label('感知层 · 实时数据'),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _metric(
                  label: '料仓余粮',
                  value: m.ui.hopper,
                  unit: '%',
                  valueColor: m.ui.low ? Neu.coral : Neu.text,
                  bar: NeuBar(percent: m.ui.hopperPct),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _metric(
                  label: '食盆余料',
                  value: m.ui.bowl,
                  unit: 'cm',
                  sub: '超声波B 实测距离',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _metric(
                  label: '已喂次数',
                  value: m.ui.count,
                  unit: '次',
                  sub: '上次 ${m.ui.lastFeed}',
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _metric(
                  label: '下次喂食',
                  value: m.ui.nextFeed,
                  valueSize: 24,
                  sub: '环境光 ${m.ui.light}%',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metric({
    required String label,
    required String value,
    String? unit,
    String? sub,
    Widget? bar,
    Color valueColor = Neu.text,
    double valueSize = 26,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Neu.base,
        borderRadius: BorderRadius.circular(Neu.rCard),
        boxShadow: neuRaised(),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Neu.label(label),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(value,
                    style: TextStyle(
                        fontSize: valueSize,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        letterSpacing: -0.26,
                        color: valueColor)),
              ),
              if (unit != null) ...[
                const SizedBox(width: 4),
                Text(unit,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Neu.muted)),
              ],
            ],
          ),
          if (bar != null) ...[
            const SizedBox(height: 12),
            bar,
          ],
          if (sub != null) ...[
            const SizedBox(height: 4),
            Text(sub,
                style: const TextStyle(fontSize: 11, color: Neu.muted)),
          ],
        ],
      ),
    );
  }

  // ---- 4. 远程控制卡 ----
  Widget _controlCard(AppModel m) {
    return NeuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Neu.label('应用层 · 远程控制'),
          const SizedBox(height: 16),
          NeuButton(
            label: '立即喂食一次',
            big: true,
            primary: true,
            onTap: m.feedNow,
          ),
          const SizedBox(height: 16),
          CtlRow(
            name: '出粮量',
            control: NeuSegment(
              selectedDeg: m.portion,
              onSelect: m.selectPortion,
            ),
            hint: '一点点=Min(45°) · 刚好=Mid(90°) · 管饱=Max(180°)，选择即下发保存',
          ),
          const SizedBox(height: 16),
          CtlRow(
            name: 'LED 灯开关',
            control: NeuSwitch(value: m.ui.led, onToggle: m.toggleLed),
            hint: '手动开=常亮；夜间喂食自动补光约60s后自灭',
          ),
          const SizedBox(height: 16),
          CtlRow(
            name: '提示音总开关',
            control: NeuSwitch(value: m.buzzEn, onToggle: m.toggleBuzz),
            hint: '出粮"滴,滴"两声；关闭则不响（设备保存，掉电不丢）。长按按键3s也可临时静音。缺粮仅红字+OLED提示，不鸣叫。',
          ),
        ],
      ),
    );
  }

  // ---- 5. 定时与阈值卡 ----
  Widget _scheduleCard(BuildContext context, AppModel m) {
    return NeuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Neu.label('定时喂食 · 阈值（设备NVS保存）'),
          const SizedBox(height: 16),
          CtlRow(
            name: '喂食时间1',
            control: _timeButton(context, m.t1, (v) {
              m.t1 = v;
              m.markCfgDirty();
            }),
          ),
          const SizedBox(height: 16),
          CtlRow(
            name: '喂食时间2',
            control: _timeButton(context, m.t2, (v) {
              m.t2 = v;
              m.markCfgDirty();
            }),
          ),
          const SizedBox(height: 16),
          CtlRow(
            name: '缺粮下限',
            control: Row(
              children: [
                Expanded(
                  child: NeuSlider(
                    value: m.hopperLow.toDouble().clamp(0, 60),
                    min: 0,
                    max: 60,
                    divisions: 12, // 步进 5
                    onChanged: (v) {
                      m.hopperLow = v.round();
                      m.markCfgDirty();
                    },
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text('${m.hopperLow}%',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          CtlRow(
            name: '夜间补光阈值',
            control: SizedBox(
              width: 120,
              child: _NumberField(
                value: m.nightLux,
                onChanged: (v) {
                  m.nightLux = v;
                  m.markCfgDirty();
                },
              ),
            ),
            hint: '单位%，环境光低于此值时喂食自动补光',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              NeuButton(
                label: '下发并保存',
                primary: true,
                onTap: m.saveSchedule,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(m.cfgSentAt ?? '修改后点击下发，掉电不丢失',
                    style: Neu.hintStyle),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _timeButton(
      BuildContext context, String value, ValueChanged<String> onPicked) {
    return GestureDetector(
      onTap: () async {
        final parts = value.split(':');
        final initial = TimeOfDay(
          hour: int.tryParse(parts.first) ?? 8,
          minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
        );
        final picked = await showTimePicker(
          context: context,
          initialTime: initial,
          initialEntryMode: TimePickerEntryMode.dial,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
        );
        if (picked != null) {
          onPicked(
              '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
        }
      },
      child: NeuInset(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: SizedBox(
          width: 120,
          child: Text(value,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Neu.text)),
        ),
      ),
    );
  }

  // ---- 6. 事件日志卡（上限 60 条，新在上） ----
  Widget _logCard(AppModel m) {
    return NeuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Neu.label('事件 · 日志'),
          const SizedBox(height: 16),
          NeuInset(
            radius: Neu.rBtn,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: SizedBox(
              height: 200,
              child: m.logs.isEmpty
                  ? const Align(
                      alignment: Alignment.topLeft,
                      child: Text('等待连接…',
                          style: TextStyle(fontSize: 12, color: Neu.muted)),
                    )
                  : ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: m.logs.length,
                      itemBuilder: (context, i) {
                        final e = m.logs[i];
                        final color = switch (e.kind) {
                          LogKind.ok => Neu.mint,
                          LogKind.alarm => Neu.coral,
                          LogKind.normal => Neu.text,
                        };
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.logTime(e),
                                  style: const TextStyle(
                                      fontSize: 12,
                                      height: 1.9,
                                      color: Neu.muted)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(e.text,
                                    style: TextStyle(
                                        fontSize: 12,
                                        height: 1.9,
                                        color: color)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 数字输入（夜间补光阈值 0~100）。
class _NumberField extends StatefulWidget {
  const _NumberField({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late final TextEditingController _c =
      TextEditingController(text: '${widget.value}');

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      final v = int.tryParse(_c.text);
      if (v != null && v != widget.value) {
        widget.onChanged(v.clamp(0, 100));
      }
    });
  }

  @override
  void didUpdateWidget(covariant _NumberField old) {
    super.didUpdateWidget(old);
    final parsed = int.tryParse(_c.text);
    if (parsed != widget.value) _c.text = '${widget.value}';
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NeuTextField(
      controller: _c,
      keyboardType: TextInputType.number,
    );
  }
}