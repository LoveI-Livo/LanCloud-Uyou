import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/physics.dart' show Simulation, SpringDescription;
import 'package:material_ui/material_ui.dart';

/// 绘制式清透玻璃。
///
/// 和单纯 `BackdropFilter` 的区别：模糊只负责「折射背景」，玻璃本身的通透感、
/// 边缘厚度、镜面高光、内阴影全部由 [GlassPainter] 画出来，所以：
/// * 深浅色主题下都不会发灰；
/// * 边角有一圈真正的「玻璃厚度」高光，而不是一条生硬的描边；
/// * 斜向有一条很淡的反光带，滑动时能看出镜面在动。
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
    this.grain = true,
  });

  final Widget child;
  final double radius;
  final double blur;

  /// 玻璃底色透明度：越低越通透。
  final double opacity;

  /// 额外染色（默认取主题 surface）。
  final Color? tint;

  final EdgeInsets padding;

  /// 高光强度倍数：0 关闭，1 标准。
  final double highlight;

  /// 是否绘制外投影。
  final bool shadow;

  /// 是否叠加极细颗粒，避免大面积渐变出现色带。
  final bool grain;

  @override
  Widget build(BuildContext context) {
    final bool dark = MediaQuery.maybePlatformBrightnessOf(context) ==
        Brightness.dark;
    final Color base = tint ?? (dark ? const Color(0xFF14151A) : const Color(0xFFFFFFFF));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: const Color(0xFF000000).withValues(alpha: dark ? 0.42 : 0.10),
                  blurRadius: 26,
                  spreadRadius: -6,
                  offset: const Offset(0, 12),
                ),
                BoxShadow(
                  color: const Color(0xFF000000).withValues(alpha: dark ? 0.24 : 0.05),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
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
                filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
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
                  highlight: highlight,
                  grain: grain,
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

/// 玻璃的「材质」本身：底色渐变 + 厚度边 + 镜面高光 + 内侧暗边。
class GlassPainter extends CustomPainter {
  GlassPainter({
    required this.radius,
    required this.base,
    required this.opacity,
    required this.dark,
    this.highlight = 1,
    this.grain = true,
  });

  final double radius;
  final Color base;
  final double opacity;
  final bool dark;
  final double highlight;
  final bool grain;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final Rect rect = Offset.zero & size;
    final RRect rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // 1) 底色：上亮下暗，模拟光线从上打下来。
    final Paint fill = Paint()
      ..shader = ui.Gradient.linear(
        rect.topCenter,
        rect.bottomCenter,
        [
          base.withValues(alpha: (opacity * (dark ? 0.92 : 0.66)).clamp(0, 1)),
          base.withValues(alpha: (opacity * (dark ? 0.70 : 0.50)).clamp(0, 1)),
          base.withValues(alpha: (opacity * (dark ? 0.86 : 0.62)).clamp(0, 1)),
        ],
        const [0.0, 0.62, 1.0],
      );
    canvas.drawRRect(rrect, fill);

    // 2) 斜向反光带：一条从左上到右下的柔和亮带，滑动时随位移变化。
    canvas.save();
    canvas.clipRRect(rrect);
    final Paint sheen = Paint()
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        [
          const Color(0xFFFFFFFF).withValues(alpha: 0.0),
          const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.055 : 0.14),
          const Color(0xFFFFFFFF).withValues(alpha: 0.0),
        ],
        const [0.12, 0.42, 0.72],
      );
    canvas.drawRect(rect, sheen);

    // 3) 底部内侧暗边：玻璃越靠下越「厚」。
    final Paint bottomShade = Paint()
      ..shader = ui.Gradient.linear(
        rect.bottomCenter.translate(0, -size.height * 0.34),
        rect.bottomCenter,
        [
          const Color(0xFF000000).withValues(alpha: 0.0),
          const Color(0xFF000000).withValues(alpha: dark ? 0.26 : 0.06),
        ],
      );
    canvas.drawRect(rect, bottomShade);
    canvas.restore();

    // 4) 厚度边：外圈一条亮度渐变的描边（上亮下暗），这是「玻璃感」的关键。
    final Paint rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        [
          const Color(0xFFFFFFFF).withValues(alpha: (dark ? 0.42 : 0.95) * highlight),
          const Color(0xFFFFFFFF).withValues(alpha: (dark ? 0.12 : 0.42) * highlight),
          const Color(0xFFFFFFFF).withValues(alpha: (dark ? 0.26 : 0.62) * highlight),
        ],
        const [0.0, 0.55, 1.0],
      );
    canvas.drawRRect(
      rrect.deflate(0.55),
      rim,
    );

    // 5) 顶部一道镜面高光：只压在上沿，宽度略窄，像光打在圆角上。
    canvas.save();
    canvas.clipRRect(rrect.deflate(1.2));
    final Paint specular = Paint()
      ..shader = ui.Gradient.linear(
        rect.topCenter.translate(0, -size.height * 0.1),
        rect.topCenter.translate(0, size.height * 0.30),
        [
          const Color(0xFFFFFFFF).withValues(alpha: (dark ? 0.30 : 0.68) * highlight),
          const Color(0xFFFFFFFF).withValues(alpha: 0.0),
        ],
      );
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * 0.34),
      specular,
    );
    canvas.restore();

    // 6) 颗粒：极淡的噪点，避免大圆角渐变出现色带。
    if (grain && size.width > 24) {
      final Paint dots = Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.02 : 0.05);
      const int rows = 26;
      for (int i = 0; i < rows; i++) {
        final double y = (i + 0.5) / rows * size.height;
        final double dx = (i.isEven ? 1 : -1) * 6.0;
        canvas.drawCircle(Offset(size.width * 0.18 + dx, y), 0.6, dots);
      }
    }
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
///
/// 透镜和底栏是两层玻璃：底栏整体模糊背景，透镜在此基础上再叠一层更亮的
/// 高光与折射边缘，移动时透镜的镜面反光会随速度拉长，像真的在玻璃上滑动。
class GlassTabBar extends StatefulWidget {
  const GlassTabBar({
    super.key,
    required this.index,
    required this.items,
    required this.onSelected,
    this.height = 58,
    this.radius = 30,
    this.blur = 22,
    this.showLabels = true,
    this.padding = const EdgeInsets.all(5),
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
    _controller = AnimationController(vsync: this, value: 1)
      ..addListener(_trackVelocity);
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
            const SpringDescription(mass: 1, stiffness: 420, damping: 34),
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

  /// 弹簧会略微冲过 1 再回弹，这里保留一点过冲，透镜才不会「急刹」。
  double get _current {
    final double v = _controller.value.clamp(-0.12, 1.12);
    final double eased = v < 0.5
        ? 2 * v * v
        : 1 - math.pow(-2 * v + 2, 2).toDouble() / 2;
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
        final double lensWidth = cell - 6;
        return SizedBox(
          height: widget.height,
          child: GlassSurface(
            radius: widget.radius,
            blur: widget.blur,
            opacity: dark ? 0.34 : 0.30,
            padding: widget.padding,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // 透镜：跟着手指/点击移动的那块玻璃。
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final double pos = _current;
                    final double left = pos * cell + 3;
                    final double stretch = (_velocity.abs() * 0.6).clamp(0.0, 8.0);
                    return Positioned(
                      left: left - stretch / 2,
                      top: 2,
                      width: lensWidth + stretch,
                      height: widget.height - widget.padding.vertical - 4,
                      child: _Lens(
                        radius: (widget.height - widget.padding.vertical - 4) / 2,
                        accent: accent,
                        dark: dark,
                        velocity: _velocity,
                        progress: pos,
                      ),
                    );
                  },
                ),
                Row(
                  children: [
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
    required this.progress,
  });

  final double radius;
  final Color accent;
  final bool dark;
  final double velocity;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: CustomPaint(
          painter: _LensPainter(
            radius: radius,
            accent: accent,
            dark: dark,
            velocity: velocity,
            progress: progress,
          ),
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
    required this.progress,
  });

  final double radius;
  final Color accent;
  final bool dark;
  final double velocity;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final RRect rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // 透镜底色：主题色极淡地铺一层，保持「有色玻璃」。
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          [
            accent.withValues(alpha: dark ? 0.30 : 0.16),
            const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.10 : 0.34),
            accent.withValues(alpha: dark ? 0.22 : 0.12),
          ],
          const [0.0, 0.5, 1.0],
        ),
    );

    // 透镜内部的高光片：顶部一条亮面 + 底部一条暗面，做出凸透镜厚度。
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * 0.5),
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.center,
          [
            const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.20 : 0.55),
            const Color(0xFFFFFFFF).withValues(alpha: 0.0),
          ],
        ),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * 0.55, size.width, size.height * 0.45),
      Paint()
        ..shader = ui.Gradient.linear(
          rect.center,
          rect.bottomCenter,
          [
            const Color(0xFF000000).withValues(alpha: 0.0),
            accent.withValues(alpha: dark ? 0.26 : 0.10),
          ],
        ),
    );

    // 速度拉出来的反光：往运动方向偏移，越快越明显。
    final double offset = (velocity * 0.02).clamp(-0.35, 0.35);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(size.width * (-0.2 + offset), 0),
          Offset(size.width * (0.9 + offset), size.height),
          [
            const Color(0xFFFFFFFF).withValues(alpha: 0.0),
            const Color(0xFFFFFFFF).withValues(alpha: (0.08 + velocity.abs() * 0.01).clamp(0.0, 0.18)),
            const Color(0xFFFFFFFF).withValues(alpha: 0.0),
          ],
          const [0.0, 0.45, 1.0],
        ),
    );
    canvas.restore();

    // 透镜边缘：比底栏更亮的一圈。
    canvas.drawRRect(
      rrect.deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          [
            const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.42 : 0.90),
            const Color(0xFFFFFFFF).withValues(alpha: 0.10),
            accent.withValues(alpha: dark ? 0.30 : 0.20),
          ],
          const [0.0, 0.6, 1.0],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _LensPainter old) =>
      old.accent != accent || old.dark != dark || old.velocity != velocity || old.progress != progress;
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
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        scale: _pressed ? 0.94 : 1,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedSlide(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              offset: Offset(0, widget.selected && widget.showLabel ? -0.06 : 0),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                scale: widget.selected ? 1.08 : 1,
                child: Icon(
                  widget.selected ? widget.item.activeIcon : widget.item.icon,
                  size: 23,
                  color: color,
                ),
              ),
            ),
            if (widget.showLabel) ...[
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 220),
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.05,
                  letterSpacing: 0.1,
                  fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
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
