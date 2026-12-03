import 'dart:ui';

import 'package:material_ui/material_ui.dart' hide Icons;

import '../../core/uyou_preferences.dart';
import '../app_icons.dart';

/// 优享版专用视觉：偏 iOS 的玻璃质感、超大圆角、克制的蓝紫渐变。
class UyouStyle {
  UyouStyle._();

  static const Color blue = Color(0xFF0A84FF);
  static const Color indigo = Color(0xFF5E5CE6);
  static const Color pink = Color(0xFFFF375F);
  static const Color green = Color(0xFF30D158);
  static const Color orange = Color(0xFFFF9F0A);
  static const Color vipGold = Color(0xFFE8B44B);
  static const double defaultRadius = 22;
  static double get radius => UyouPreferences.current.cornerRadius;

  static LinearGradient get heroGradient =>
      coverGradient(UyouPreferences.current.coverStyle);

  static LinearGradient coverGradient(String style) {
    return switch (style) {
      'ocean' => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF0077B6), Color(0xFF00A8B5), Color(0xFF48CAE4)],
      ),
      'sunset' => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFF6B6B), Color(0xFFFF8E53), Color(0xFFFFC371)],
      ),
      'mono' => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF3A3A3C), Color(0xFF636366), Color(0xFF8E8E93)],
      ),
      _ => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1C6FFF), Color(0xFF6B5BFF), Color(0xFF9A4DFF)],
      ),
    };
  }

  static String coverLabel(String style) => switch (style) {
    'ocean' => '海洋',
    'sunset' => '落日',
    'mono' => '石墨',
    _ => '极光',
  };

  static LinearGradient get vipGradient => const LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3A2C12), Color(0xFF6B4E1C), Color(0xFFC79A45)],
  );

  static BoxDecoration card(ColorScheme scheme, {double? radius}) =>
      BoxDecoration(
        color: scheme.surfaceContainerLow.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(radius ?? UyouStyle.radius),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.35),
          width: 0.6,
        ),
      );

  static BoxDecoration iconTile(Color color) => BoxDecoration(
    color: color.withValues(alpha: 0.14),
    borderRadius: BorderRadius.circular(14),
  );
}

/// 毛玻璃容器（iOS 顶栏 / 底栏 / 悬浮按钮都用它）。
class UyouGlass extends StatelessWidget {
  const UyouGlass({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding = EdgeInsets.zero,
    this.opacity = 0.72,
    this.blur = 18,
    this.border = true,
  });

  final Widget child;
  final double radius;
  final EdgeInsets padding;
  final double opacity;
  final double blur;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(radius),
            border: border
                ? Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.28),
                    width: 0.6,
                  )
                : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

class UyouPill extends StatelessWidget {
  const UyouPill({
    super.key,
    required this.label,
    this.color = UyouStyle.blue,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              height: 1.1,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// 设置页 / 首页通用的大圆角分组卡片。
class UyouCard extends StatelessWidget {
  const UyouCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(4),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: padding,
      decoration: UyouStyle.card(scheme),
      child: child,
    );
  }
}

/// iOS 风格列表行。
class UyouRow extends StatelessWidget {
  const UyouRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.color = UyouStyle.blue,
    this.showChevron = true,
  });

  final IconData? icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color color;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            if (icon != null) ...[
              Container(
                width: 30,
                height: 30,
                decoration: UyouStyle.iconTile(color),
                child: Icon(icon, size: 17, color: color),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.bodyLarge),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: ExpandableText(
                        subtitle!,
                        threshold: 26,
                        collapsedLines: 1,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                ],
              ),
            ),
            ?trailing,
            if (showChevron && onTap != null) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


/// 长文本折叠：默认只显示一两行，点「展开」看完整内容。
/// 判断依据是字符数而不是测量结果，避免在 ListTile 里做额外布局。
class ExpandableText extends StatefulWidget {
  const ExpandableText(
    this.text, {
    super.key,
    this.style,
    this.threshold = 24,
    this.collapsedLines = 1,
    this.alignment = CrossAxisAlignment.start,
  });

  final String text;
  final TextStyle? style;
  final int threshold;
  final int collapsedLines;
  final CrossAxisAlignment alignment;

  @override
  State<ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<ExpandableText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final needsCollapse = widget.text.length > widget.threshold;
    if (!needsCollapse) {
      return Text(widget.text, style: widget.style);
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: widget.alignment,
      children: [
        Text(
          widget.text,
          style: widget.style,
          maxLines: _expanded ? null : widget.collapsedLines,
          overflow: _expanded ? null : TextOverflow.ellipsis,
        ),
        InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              _expanded ? '收起' : '展开',
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
