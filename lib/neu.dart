/// 新拟物（Neumorphism）设计系统 —— 严格按工作区 design.md 契约实现。
/// 单一光源：左上白色高光 + 右下冷灰暗影；元素与背景同色 #e0e5ec；
/// 凸起=双外阴影，凹陷=双内阴影（自绘 CustomPainter，不依赖第三方 neumorphic 包）。
library;

import 'package:flutter/material.dart';

class Neu {
  // ---- 色板（design.md Colors） ----
  static const Color base = Color(0xFFE0E5EC);
  static const Color shadowGrey = Color(0xFFB8BCC2);
  static const Color highlight = Color(0xFFFFFFFF);
  static const Color text = Color(0xFF3D4451);
  static const Color muted = Color(0xFF8A919E);
  static const Color blurple = Color(0xFF6D5DFC);
  static const Color coral = Color(0xFFFF6B6B);
  static const Color mint = Color(0xFF4ECDC4);

  // ---- 圆角 ----
  static const double rCard = 24;
  static const double rBtn = 16;
  static const double rPill = 999;

  // ---- 阴影参数（Raised: 8,8,16 / Small: 4,4,8） ----
  static const double bigOffset = 8;
  static const double bigBlur = 16;
  static const double smOffset = 4;
  static const double smBlur = 8;

  static ThemeData theme() {
    final baseTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: base,
      colorScheme: const ColorScheme.light(
        primary: blurple,
        secondary: mint,
        error: coral,
        surface: base,
        onSurface: text,
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      splashColor: Colors.transparent,
    );
    return baseTheme.copyWith(
      textTheme: baseTheme.textTheme.apply(
        bodyColor: text,
        displayColor: text,
        fontFamilyFallback: const [
          'PingFang SC',
          'Microsoft YaHei',
          'Noto Sans CJK SC',
          'sans-serif',
        ],
      ),
      // 时间选择器等系统弹层同底色，避免破坏材质
      dialogBackgroundColor: base,
      timePickerTheme: TimePickerThemeData(
        backgroundColor: base,
        hourMinuteColor: base,
        hourMinuteTextColor: text,
        dialBackgroundColor: base,
        dialHandColor: blurple,
        entryModeIconColor: muted,
        dayPeriodColor: base,
        dayPeriodTextColor: text,
        cancelButtonStyle: TextButton.styleFrom(foregroundColor: muted),
        confirmButtonStyle: TextButton.styleFrom(foregroundColor: blurple),
      ),
    );
  }

  /// 小标签（12px/500/0.08em 字距/中灰）。
  static Widget label(String s) => Text(
        s,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.96, // 12 * 0.08
          color: muted,
        ),
      );

  static const TextStyle hintStyle =
      TextStyle(fontSize: 12, color: muted, height: 1.5);
}

/// 凸起双外阴影（右下灰 + 左上白）。small=true 用 4/4/8（按钮级）。
List<BoxShadow> neuRaised({bool small = false}) => [
      BoxShadow(
        color: Neu.shadowGrey,
        offset: Offset(small ? Neu.smOffset : Neu.bigOffset,
            small ? Neu.smOffset : Neu.bigOffset),
        blurRadius: small ? Neu.smBlur : Neu.bigBlur,
      ),
      BoxShadow(
        color: Neu.highlight,
        offset: Offset(small ? -Neu.smOffset : -Neu.bigOffset,
            small ? -Neu.smOffset : -Neu.bigOffset),
        blurRadius: small ? Neu.smBlur : Neu.bigBlur,
      ),
    ];

/// 凹陷双内阴影 painter（等效 CSS inset box-shadow，真机柔和无硬边）。
/// 原理：铺同色本体后，在圆角裁剪内沿**四条边**画连续阴影带：
/// 上边+左边整条暗影（灰，向内衰减）、下边+右边整条高光（白，向内衰减），
/// 再叠一层极淡的"上暗下亮"环境渐变模拟 CSS 模糊尾部——凹槽轮廓完整连续，
/// 宽输入框中段不会"隐身"。不用 drawShadow（真机硬边灰块），不用角→中心对角渐变
/// （宽矩形只染到两角、中段与背景融合）。
class InsetPainter extends CustomPainter {
  InsetPainter({
    required this.radius,
    this.offset = Neu.smOffset,
    this.blur = Neu.smBlur,
    this.darkColor = Neu.shadowGrey,
    this.lightColor = Neu.highlight,
    this.fill = Neu.base,
  });

  final double radius;
  final double offset;
  final double blur;
  final Color darkColor;
  final Color lightColor;
  final Color fill;

  Paint _edgePaint(Rect r, Alignment begin, Alignment end, Color c) {
    return Paint()
      ..shader = LinearGradient(
        begin: begin,
        end: end,
        colors: [c, c.withOpacity(c.opacity * 0.35), c.withOpacity(0.0)],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(r);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = radius.clamp(0.0, size.shortestSide / 2);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(r));

    // 元素本体：与背景同色
    canvas.drawRRect(rrect, Paint()..color = fill);

    // 阴影带深度：offset+blur，矮元素按比例收敛
    final depth = (offset + blur).clamp(2.0, size.shortestSide * 0.9);

    canvas.save();
    canvas.clipRRect(rrect);

    // 环境层：整体上半略暗/下半略亮（模拟 CSS 模糊尾部渗到中心，增强凹槽辨识度）
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            darkColor.withOpacity(darkColor.opacity * 0.10),
            const Color(0x00FFFFFF),
            lightColor.withOpacity(lightColor.opacity * 0.16),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(rect),
    );

    // 下边+右边：整条高光带（先画）
    final bottom = Rect.fromLTWH(0, size.height - depth, size.width, depth);
    canvas.drawRect(
        bottom,
        _edgePaint(bottom, Alignment.bottomCenter, Alignment.topCenter,
            lightColor));
    final right = Rect.fromLTWH(size.width - depth, 0, depth, size.height);
    canvas.drawRect(
        right,
        _edgePaint(right, Alignment.centerRight, Alignment.centerLeft,
            lightColor));

    // 上边+左边：整条暗影带（后画，压在上方，光源左上）
    final top = Rect.fromLTWH(0, 0, size.width, depth);
    canvas.drawRect(
        top,
        _edgePaint(top, Alignment.topCenter, Alignment.bottomCenter,
            darkColor));
    final left = Rect.fromLTWH(0, 0, depth, size.height);
    canvas.drawRect(
        left,
        _edgePaint(left, Alignment.centerLeft, Alignment.centerRight,
            darkColor));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant InsetPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.offset != offset ||
      oldDelegate.blur != blur ||
      oldDelegate.darkColor != darkColor ||
      oldDelegate.lightColor != lightColor ||
      oldDelegate.fill != fill;
}

/// 凹陷容器（输入框/轨道/日志框/选中分段）。
class NeuInset extends StatelessWidget {
  const NeuInset({
    super.key,
    required this.child,
    this.radius = Neu.rBtn,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.small = true,
    this.focusTint = false,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool small;
  final bool focusTint; // 聚焦：阴影转紫 30%（design.md Recessed Input focus）

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: InsetPainter(
        radius: radius,
        offset: small ? Neu.smOffset : Neu.bigOffset,
        blur: small ? Neu.smBlur : Neu.bigBlur,
        darkColor: focusTint
            ? Neu.blurple.withOpacity(0.3)
            : Neu.shadowGrey,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// 凸起卡片（24 圆角，双外阴影 8/8/16，不换底色无边框）。
class NeuCard extends StatelessWidget {
  const NeuCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Neu.base,
        borderRadius: BorderRadius.circular(Neu.rCard),
        boxShadow: neuRaised(),
      ),
      padding: padding,
      child: child,
    );
  }
}

/// 凸起按钮：按下翻凹陷（200ms ease-out）。primary=紫字 / danger=珊瑚字。
class NeuButton extends StatefulWidget {
  const NeuButton({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.danger = false,
    this.big = false,
    this.padding,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;
  final bool big; // 大按钮（立即喂食）
  final EdgeInsetsGeometry? padding;
  final bool enabled;

  @override
  State<NeuButton> createState() => _NeuButtonState();
}

class _NeuButtonState extends State<NeuButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final color = !widget.enabled
        ? Neu.muted
        : widget.danger
            ? Neu.coral
            : widget.primary
                ? Neu.blurple
                : Neu.text;
    final pad = widget.padding ??
        (widget.big
            ? const EdgeInsets.symmetric(vertical: 18)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 12));
    final label = Center(
      child: Text(
        widget.label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: widget.big ? 16 : 14,
          fontWeight: widget.big ? FontWeight.w600 : FontWeight.w500,
          color: color,
        ),
      ),
    );
    return GestureDetector(
      onTapDown: widget.enabled ? (_) => setState(() => _pressed = true) : null,
      onTapCancel:
          widget.enabled ? () => setState(() => _pressed = false) : null,
      onTapUp: widget.enabled ? (_) => setState(() => _pressed = false) : null,
      onTap: widget.enabled ? widget.onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: Neu.base,
          borderRadius: BorderRadius.circular(Neu.rBtn),
          boxShadow: _pressed ? const [] : neuRaised(small: true),
        ),
        child: _pressed
            ? CustomPaint(
                painter: InsetPainter(radius: Neu.rBtn),
                child: Padding(padding: pad, child: label),
              )
            : Padding(padding: pad, child: label),
      ),
    );
  }
}

/// 软开关：轨道凹陷 64x32、旋钮凸起 24、开启旋钮填紫（design.md Soft Toggle）。
class NeuSwitch extends StatelessWidget {
  const NeuSwitch({super.key, required this.value, required this.onToggle});

  final bool value;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onToggle,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 64,
        height: 32,
        child: CustomPaint(
          painter: InsetPainter(radius: Neu.rBtn),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: value ? Neu.blurple : Neu.base,
                  boxShadow: neuRaised(small: true),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 状态胶囊（凹陷 999 圆角 + 圆点：灰=未连接/薄荷=已连接/珊瑚=错误）。
class NeuPill extends StatelessWidget {
  const NeuPill({super.key, required this.text, required this.dotColor});

  final String text;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return NeuInset(
      radius: Neu.rPill,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
          ),
          const SizedBox(width: 8),
          Text(text,
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w500, color: Neu.muted)),
        ],
      ),
    );
  }
}

/// 进度条：凹陷轨道 + 填充（薄荷/紫），圆角胶囊。
class NeuBar extends StatelessWidget {
  const NeuBar({super.key, required this.percent, this.mint = true});

  final int percent; // 0~100
  final bool mint;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 8,
      child: CustomPaint(
        painter: InsetPainter(radius: Neu.rPill, offset: 2, blur: 4),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Neu.rPill),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: (percent.clamp(0, 100)) / 100,
              child: Container(
                decoration: BoxDecoration(
                  color: mint ? Neu.mint : Neu.blurple,
                  borderRadius: BorderRadius.circular(Neu.rPill),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 凹陷输入框（聚焦保持凹陷、阴影转紫 30%）。
class NeuTextField extends StatefulWidget {
  const NeuTextField({
    super.key,
    required this.controller,
    this.hint,
    this.obscure = false,
    this.keyboardType,
    this.suffix,
  });

  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final TextInputType? keyboardType;
  final Widget? suffix;

  @override
  State<NeuTextField> createState() => _NeuTextFieldState();
}

class _NeuTextFieldState extends State<NeuTextField> {
  final FocusNode _focus = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      setState(() => _focused = _focus.hasFocus);
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NeuInset(
      focusTint: _focused,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              obscureText: widget.obscure,
              keyboardType: widget.keyboardType,
              style: const TextStyle(fontSize: 14, color: Neu.text),
              cursorColor: Neu.blurple,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: widget.hint,
                hintStyle: const TextStyle(fontSize: 14, color: Neu.muted),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (widget.suffix != null) widget.suffix!,
        ],
      ),
    );
  }
}

/// 滑条（缺粮下限）：自绘凹陷粗轨道(32高) + 凸起紫旋钮(24)，与网页 range 同款。
/// 拖动期间仅滑条自身 setState 重绘，松手才回调上层，保证流畅不卡整页。
class NeuSlider extends StatefulWidget {
  const NeuSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  State<NeuSlider> createState() => _NeuSliderState();
}

class _NeuSliderState extends State<NeuSlider> {
  late double _v = widget.value;
  bool _dragging = false;
  static const double _trackH = 32;
  static const double _knob = 24;

  @override
  void didUpdateWidget(covariant NeuSlider old) {
    super.didUpdateWidget(old);
    if (!_dragging) _v = widget.value;
  }

  double _snap(double raw) {
    final step = (widget.max - widget.min) / widget.divisions;
    final snapped =
        widget.min + ((raw - widget.min) / step).round() * step;
    return snapped.clamp(widget.min, widget.max);
  }

  void _update(Offset local, double width) {
    final usable = width - _knob;
    final t = ((local.dx - _knob / 2) / usable).clamp(0.0, 1.0);
    setState(() {
      _v = _snap(widget.min + t * (widget.max - widget.min));
      _dragging = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = ((_v - widget.min) / (widget.max - widget.min)).clamp(0.0, 1.0);
    return SizedBox(
      height: _trackH,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final knobX = _knob / 2 + t * (w - _knob);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) => _update(d.localPosition, w),
            onHorizontalDragUpdate: (d) => _update(d.localPosition, w),
            onHorizontalDragEnd: (_) {
              setState(() => _dragging = false);
              widget.onChanged(_v);
            },
            onTapDown: (d) {
              _update(d.localPosition, w);
              widget.onChanged(_v);
              setState(() => _dragging = false);
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // 凹陷轨道
                Positioned.fill(
                  child: CustomPaint(
                    painter:
                        InsetPainter(radius: Neu.rBtn, offset: 2, blur: 4),
                  ),
                ),
                // 凸起紫旋钮
                Positioned(
                  left: knobX - _knob / 2,
                  top: (_trackH - _knob) / 2,
                  width: _knob,
                  height: _knob,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Neu.blurple,
                      boxShadow: neuRaised(small: true),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 控制行：标签左 + 控件右 + 说明整行垫底（网页 ctl-row 三列网格同款）。
class CtlRow extends StatelessWidget {
  const CtlRow({
    super.key,
    required this.name,
    required this.control,
    this.hint,
  });

  final String name;
  final Widget control;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(name,
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w500)),
            const SizedBox(width: 12),
            Expanded(
              child: Align(alignment: Alignment.centerRight, child: control),
            ),
          ],
        ),
        if (hint != null) ...[
          const SizedBox(height: 6),
          Text(hint!, style: Neu.hintStyle),
        ],
      ],
    );
  }
}

/// 出粮量三档分段：选中=凹陷+紫字 600，未选=凸起。
class NeuSegment extends StatelessWidget {
  const NeuSegment({
    super.key,
    required this.selectedDeg,
    required this.onSelect,
  });

  final int selectedDeg;
  final ValueChanged<int> onSelect;

  static const List<({int deg, String label})> _levels = [
    (deg: 45, label: '一点点'),
    (deg: 90, label: '刚好'),
    (deg: 180, label: '管饱'),
  ];

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 224),
      child: Row(
        children: [
          for (var i = 0; i < _levels.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _segButton(_levels[i])),
          ],
        ],
      ),
    );
  }

  Widget _segButton(({int deg, String label}) level) {
    final sel = level.deg == selectedDeg;
    final labelWidget = Center(
      child: Text(level.label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
            color: sel ? Neu.blurple : Neu.text,
          )),
    );
    return GestureDetector(
      onTap: () => onSelect(level.deg),
      child: sel
          ? CustomPaint(
              painter: InsetPainter(radius: Neu.rBtn),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: labelWidget,
              ),
            )
          : Container(
              decoration: BoxDecoration(
                color: Neu.base,
                borderRadius: BorderRadius.circular(Neu.rBtn),
                boxShadow: neuRaised(small: true),
              ),
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: labelWidget,
            ),
    );
  }
}

/// 圆形/胶囊凸起按钮：按下翻凹陷（与 NeuButton 同一套材质），用于遥控器方向键。
/// 默认正圆（size）；给 width 则为胶囊。primary=紫字（OK 键）；enabled=false 时置灰且不可点。
class NeuRoundButton extends StatefulWidget {
  const NeuRoundButton({
    super.key,
    required this.child,
    required this.onTap,
    this.size = 56,
    this.width,
    this.enabled = true,
    this.primary = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double size; // 高度（正圆时也是直径）
  final double? width; // 胶囊宽度；null=正圆
  final bool enabled;
  final bool primary;

  @override
  State<NeuRoundButton> createState() => _NeuRoundButtonState();
}

class _NeuRoundButtonState extends State<NeuRoundButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final radius = widget.size / 2;
    final color = !widget.enabled
        ? Neu.muted
        : widget.primary
            ? Neu.blurple
            : Neu.text;
    final content = Center(
      child: IconTheme.merge(
        data: IconThemeData(size: widget.size * 0.5, color: color),
        child: DefaultTextStyle.merge(
          style: TextStyle(
              fontSize: 15, fontWeight: FontWeight.w600, color: color),
          child: widget.child,
        ),
      ),
    );
    return GestureDetector(
      onTapDown: widget.enabled ? (_) => setState(() => _pressed = true) : null,
      onTapCancel:
          widget.enabled ? () => setState(() => _pressed = false) : null,
      onTapUp: widget.enabled ? (_) => setState(() => _pressed = false) : null,
      onTap: widget.enabled ? widget.onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        width: widget.width ?? widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: Neu.base,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: _pressed ? const [] : neuRaised(small: true),
        ),
        child: _pressed
            ? CustomPaint(painter: InsetPainter(radius: radius), child: content)
            : content,
      ),
    );
  }
}