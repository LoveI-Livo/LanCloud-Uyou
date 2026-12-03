import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/physics.dart' show Simulation, SpringDescription;
import 'package:material_ui/material_ui.dart';

/// 液态玻璃（Liquid Glass）。
///
/// 思路和 iOS 26 的那套一致：**模糊负责折射，绘制负责材质**。
/// * [BackdropFilter] 只做高斯模糊 + 轻微提饱和，让背后的内容变成「毛玻璃后面的光」；
/// * 玻璃本身的通透度、边缘厚度、镜面高光、内侧暗边全部由 [GlassPainter] 画；
/// * 不做颗粒噪点、不叠多层描边——这两样是最容易显出「AI 味」的地方。
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.radius = 24,
    this.blur = 20,
    this.opacity = 0.42,
    this.tint,
    this.padding = EdgeInsets.zero,
    this.highlight = 1,
    this.shadow = true,
    this.grain = false,
    this.saturation = 1.25,
    this.interactive = false,
  });

  final Widget child;
  final double radius;
  final double blur;

  /// 玻璃底色浓度：0 全透，1 接近实心。
  final double opacity;

  /// 额外染色（默认取主题 surface）。
  final Color? tint;

  final EdgeInsets padding;

  /// 高光强度倍数：0 关闭，1 标准。
  final double highlight;

  /// 是否绘制外投影。
  final bool shadow;

  /// 保留参数兼容旧调用，已不再绘制噪点。
  final bool grain;

  /// 背景提饱和，玻璃后面的颜色会更「活」。
  final double saturation;

  /// 可交互玻璃：高光更亮一点，用于底栏、按钮。
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final bool dark = MediaQuery.maybePlatformBrightnessOf(context) == Brightness.dark;
    final Color base = tint ?? (dark ? const Color(0xFF15171C) : const Color(0xFFFFFFFF));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: const Color(0xFF0B1220).withValues(alpha: dark ? 0.38 : 0.08),
                  blurRadius: 30,
                  spreadRadius: -8,
                  offset: const Offset(0, 14),
                ),
                BoxShadow(
                  color: const Color(0xFF0B1220).withValues(alpha: dark ? 0.20 : 0.04),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: BackdropFilter(
                filter: _frosted(blur),
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: GlassPainter(
                  radius: radius,
                  base: base,
                  opacity: opacity,
                  dark: dark,
                  highlight: highlight * (interactive ? 1.15 : 1),
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }

  /// 先模糊，再提一点饱和度和亮度——真实毛玻璃会把背后的颜色「提纯」。
  ui.ImageFilter _frosted(double sigma) {
    final ui.ImageFilter blur = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
    if (saturation <= 1.0) return blur;
    const double lr = 0.2126, lg = 0.7152, lb = 0.0722;
    final double s = saturation;
    final List<double> matrix = <double>[
      lr * (1 - s) + s, lg * (1 - s), lb * (1 - s), 0, 0, //
      lr * (1 - s), lg * (1 - s) + s, lb * (1 - s), 0, 0, //
      lr * (1 - s), lg * (1 - s), lb * (1 - s) + s, 0, 0, //
      0, 0, 0, 1, 0,
    ];
    return ui.ImageFilter.compose(
      outer: ui.ColorFilter.matrix(matrix),
      inner: blur,
    );
  }
}

/// 玻璃的「材质」本身：底色 + 顶部镜面 + 底部内侧暗边 + 一圈厚度过渡。
class GlassPainter extends CustomPainter {
  GlassPainter({
    required this.radius,
    required this.base,
    required this.opacity,
    required this.dark,
    this.highlight = 1,
    this.grain = false,
  });

  final double radius;
  final Color base;
  final double opacity;
  final bool dark;
  final double highlight;

  /// 兼容旧参数，不再使用。
  final bool grain;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final Rect rect = Offset.zero & size;
    final RRect rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // 1) 底色：极淡的一层，越往下越实一点，模拟光从上方穿透。
    final double o = opacity.clamp(0.0, 0.9);
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          <Color>[
            base.withValues(alpha: (o * (dark ? 0.66 : 0.56)).clamp(0.0, 1.0)),
            base.withValues(alpha: (o * (dark ? 0.72 : 0.62)).clamp(0.0, 1.0)),
            base.withValues(alpha: (o * (dark ? 0.62 : 0.50)).clamp(0.0, 1.0)),
          ],
          const <double>[0.0, 0.55, 1.0],
        ),
    );

    canvas.save();
    canvas.clipRRect(rrect);

    // 2) 顶部镜面：一团被圆角切掉的高光，位置偏左，像窗户光。
    final Paint specular = Paint()
      ..shader = ui.Gradient.radial(
        Offset(size.width * 0.30, -size.height * 0.10),
        math.max(size.width, size.height) * 0.95,
        <Color>[
          const Color(0xFFFFFFFF).withValues(alpha: (dark ? 0.10 : 0.34) * highlight),
          const Color(0xFFFFFFFF).withValues(alpha: (dark ? 0.03 : 0.10) * highlight),
          const Color(0xFFFFFFFF).withValues(alpha: 0.0),
        ],
        const <double>[0.0, 0.42, 1.0],
      );
    canvas.drawRect(rect, specular);

    // 3) 底部内侧暗边：玻璃越靠下越厚。
    canvas.drawRect(
      Rect.fromLTRB(0, size.height * 0.62, size.width, size.height),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, size.height * 0.62),
          rect.bottomCenter,
          <Color>[
            const Color(0xFF0B1220).withValues(alpha: 0.0),
            const Color(0xFF0B1220).withValues(alpha: dark ? 0.22 : 0.05),
          ],
        ),
    );

    // 4) 右下角的折射暗角：让边缘有一点「弯」的错觉。
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.center,
          rect.bottomRight,
          <Color>[
            const Color(0xFFFFFFFF).withValues(alpha: 0.0),
            const Color(0xFF0B1220).withValues(alpha: dark ? 0.14 : 0.03),
          ],
        ),
    );
    canvas.restore();

    // 5) 厚度边：不是一条匀色描边，而是沿对角线的明暗过渡。
    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          <Color>[
            const Color(0xFFFFFFFF).withValues(alpha: (dark ? 0.34 : 0.85) * highlight),
            const Color(0xFFFFFFFF).withValues(alpha: (dark ? 0.06 : 0.16) * highlight),
            const Color(0xFFFFFFFF).withValues(alpha: (dark ? 0.22 : 0.48) * highlight),
          ],
          const <double>[0.0, 0.52, 1.0],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant GlassPainter old) =>
      old.radius != radius ||
      old.base != base ||
      old.opacity != opacity ||
      old.dark != dark ||
      old.highlight != highlight;
}

/// 悬浮玻璃底栏：选中块是一块会「滑过去」的玻璃透镜。
class GlassTabBar extends StatefulWidget {
  const GlassTabBar({
    super.key,
    required this.index,
    required this.items,
    required this.onSelected,
    this.height = 58,
    this.radius = 30,
    this.blur = 24,
    this.showLabels = true,
    this.padding = const EdgeInsets.all(4),
  });

  final int index;
  final List<GlassTabItem> items;
  final ValueChanged<int> onSelected;
  final double height;
  final double radius;
  final double blur;
  final bool showLabels;
  final EdgeInsets padding;

  @override
  State<GlassTabBar> createState() => _GlassTabBarState();
}

class GlassTabItem {
  const GlassTabItem({required this.icon, required this.activeIcon, required this.label});

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

class _GlassTabBarState extends State<GlassTabBar> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _from = 0;
  double _to = 0;
  double _velocity = 0;
  double _lastValue = 0;

  @override
  void initState() {
    super.initState();
    _from = widget.index.toDouble();
    _to = _from;
    _lastValue = _from;
    _controller = AnimationController(vsync: this, value: 1)..addListener(_trackVelocity);
  }

  @override
  void didUpdateWidget(covariant GlassTabBar old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _from = _controller.value >= 1 ? _to : _current;
      _to = widget.index.toDouble();
      _controller
        ..stop()
        ..value = 0
        ..animateWith(
          _SpringSimulation(
            const SpringDescription(mass: 1, stiffness: 460, damping: 36),
            0,
            1,
            _velocity.clamp(-6.0, 6.0),
          ),
        );
    }
  }

  void _trackVelocity() {
    final double v = _current;
    _velocity = (v - _lastValue) * 12;
    _lastValue = v;
  }

  double get _current {
    final double v = _controller.value.clamp(-0.12, 1.12);
    final double eased = v < 0.5 ? 2 * v * v : 1 - math.pow(-2 * v + 2, 2).toDouble() / 2;
    return _from + (_to - _from) * eased;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool dark = MediaQuery.maybePlatformBrightnessOf(context) == Brightness.dark;
    final Color accent = Theme.of(context).colorScheme.primary;
    return LayoutBuilder(
      builder: (context, constraints) {
        final int count = widget.items.length;
        final double innerWidth = constraints.maxWidth - widget.padding.horizontal;
        final double cell = innerWidth / count;
        final double lensWidth = cell - 4;
        return SizedBox(
          height: widget.height,
          child: GlassSurface(
            radius: widget.radius,
            blur: widget.blur,
            opacity: dark ? 0.74 : 0.66,
            padding: widget.padding,
            interactive: true,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final double pos = _current;
                    final double left = pos * cell + 2;
                    final double stretch = (_velocity.abs() * 0.5).clamp(0.0, 7.0);
                    return Positioned(
                      left: left - stretch / 2,
                      top: 1,
                      width: lensWidth + stretch,
                      height: widget.height - widget.padding.vertical - 2,
                      child: _Lens(
                        radius: (widget.height - widget.padding.vertical - 2) / 2,
                        accent: accent,
                        dark: dark,
                        velocity: _velocity,
                      ),
                    );
                  },
                ),
                Row(
                  children: <Widget>[
                    for (int i = 0; i < count; i++)
                      Expanded(
                        child: _TabButton(
                          item: widget.items[i],
                          selected: widget.index == i,
                          showLabel: widget.showLabels,
                          onTap: () => widget.onSelected(i),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Lens extends StatelessWidget {
  const _Lens({
    required this.radius,
    required this.accent,
    required this.dark,
    required this.velocity,
  });

  final double radius;
  final Color accent;
  final bool dark;
  final double velocity;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: CustomPaint(
          painter: _LensPainter(radius: radius, accent: accent, dark: dark, velocity: velocity),
        ),
      ),
    );
  }
}

class _LensPainter extends CustomPainter {
  _LensPainter({
    required this.radius,
    required this.accent,
    required this.dark,
    required this.velocity,
  });

  final double radius;
  final Color accent;
  final bool dark;
  final double velocity;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final RRect rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // 透镜底色：几乎是纯白的一层，只有一点点主题色。
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          <Color>[
            const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.16 : 0.72),
            const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.08 : 0.44),
          ],
        ),
    );

    canvas.save();
    canvas.clipRRect(rrect);

    // 主题色只在底部透一点点，避免整块变紫变蓝。
    canvas.drawRect(
      Rect.fromLTRB(0, size.height * 0.55, size.width, size.height),
      Paint()
        ..shader = ui.Gradient.linear(
          rect.center,
          rect.bottomCenter,
          <Color>[
            accent.withValues(alpha: 0.0),
            accent.withValues(alpha: dark ? 0.20 : 0.10),
          ],
        ),
    );

    // 滑动时的高光：越快越明显，方向跟着运动方向偏。
    final double offset = (velocity * 0.02).clamp(-0.3, 0.3);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(size.width * (-0.3 + offset), 0),
          Offset(size.width * (1.0 + offset), size.height),
          <Color>[
            const Color(0xFFFFFFFF).withValues(alpha: 0.0),
            const Color(0xFFFFFFFF).withValues(alpha: (0.05 + velocity.abs() * 0.012).clamp(0.0, 0.16)),
            const Color(0xFFFFFFFF).withValues(alpha: 0.0),
          ],
          const <double>[0.0, 0.5, 1.0],
        ),
    );
    canvas.restore();

    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          <Color>[
            const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.30 : 0.90),
            const Color(0xFFFFFFFF).withValues(alpha: 0.12),
            const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.16 : 0.40),
          ],
          const <double>[0.0, 0.6, 1.0],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _LensPainter old) =>
      old.accent != accent || old.dark != dark || old.velocity != velocity;
}

class _TabButton extends StatefulWidget {
  const _TabButton({
    required this.item,
    required this.selected,
    required this.showLabel,
    required this.onTap,
  });

  final GlassTabItem item;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color color = widget.selected ? scheme.primary : scheme.onSurfaceVariant;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      child: AnimatedScale(
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOut,
        scale: _pressed ? 0.93 : 1,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            AnimatedScale(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              scale: widget.selected ? 1.06 : 1,
              child: Icon(
                widget.selected ? widget.item.activeIcon : widget.item.icon,
                size: 22,
                color: color,
              ),
            ),
            if (widget.showLabel) ...<Widget>[
              const SizedBox(height: 2),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: TextStyle(
                  fontSize: 10,
                  height: 1.05,
                  letterSpacing: 0.2,
                  fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                ),
                child: Text(widget.item.label),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 速度估计用的弹簧模拟（Curves 里没有弹簧，这里补一个最小实现）。
class _SpringSimulation extends Simulation {
  _SpringSimulation(this.description, this.start, this.end, this.velocity);

  final SpringDescription description;
  final double start;
  final double end;
  final double velocity;

  @override
  double x(double time) {
    final double w = math.sqrt(description.stiffness / description.mass);
    final double zeta = description.damping / (2 * math.sqrt(description.stiffness * description.mass));
    if (zeta >= 1) {
      return end + (start - end + (velocity + w * (start - end)) * time) * math.exp(-w * time);
    }
    final double wd = w * math.sqrt(1 - zeta * zeta);
    final double a = start - end;
    final double b = (velocity + zeta * w * a) / wd;
    return end + math.exp(-zeta * w * time) * (a * math.cos(wd * time) + b * math.sin(wd * time));
  }

  @override
  double dx(double time) {
    const double h = 0.001;
    return (x(time + h) - x(time - h)) / (2 * h);
  }

  @override
  bool isDone(double time) => (x(time) - end).abs() < 0.001 && dx(time).abs() < 0.01;
}

/// 给普通版页面用的「玻璃卡片」装饰。
///
/// 不改变布局，只把原来纯色的列表组 / 卡片换成一层很薄的玻璃：
/// 斜向的明暗渐变 + 一圈 0.5 的镜面边 + 一点外投影。
/// 用渐变而不是 BackdropFilter，滚动时没有额外合成开销。
BoxDecoration liquidDecoration(
  ColorScheme scheme, {
  required BorderRadiusGeometry radius,
  Color? base,
  double intensity = 1,
}) {
  final bool dark = scheme.brightness == Brightness.dark;
  final Color fill = base ?? scheme.surfaceContainerLow;
  Color mix(Color overlay, double alpha) =>
      Color.alphaBlend(overlay.withValues(alpha: alpha * intensity), fill);
  return BoxDecoration(
    borderRadius: radius,
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[
        mix(const Color(0xFFFFFFFF), dark ? 0.05 : 0.16),
        fill,
        mix(const Color(0xFF0B1220), dark ? 0.10 : 0.02),
      ],
      stops: const <double>[0.0, 0.42, 1.0],
    ),
    border: Border.all(
      color: const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.07 : 0.55),
      width: 0.6,
    ),
    boxShadow: <BoxShadow>[
      BoxShadow(
        color: const Color(0xFF0B1220).withValues(alpha: dark ? 0.22 : 0.05),
        blurRadius: 16,
        spreadRadius: -6,
        offset: const Offset(0, 6),
      ),
    ],
  );
}
