import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Icons;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/uyou_transfer_manager.dart';
import 'app_icons.dart';
import 'glass.dart';

/// 「实时显示」开关：是否允许在首页顶部常驻一条实时活动。
///
/// 第一次进首页会问一次（就像其它 App 启动时请求通知 / 实时活动权限），
/// 之后可以在设置里随时关掉，不会反复弹。
class LiveActivitySettings extends ChangeNotifier {
  LiveActivitySettings._();

  static final LiveActivitySettings instance = LiveActivitySettings._();

  static const _keyEnabled = 'uyou_live_activity_enabled';
  static const _keyAsked = 'uyou_live_activity_asked';

  bool _enabled = true;
  bool _asked = false;
  bool _loaded = false;

  bool get enabled => _enabled;
  bool get asked => _asked;
  bool get loaded => _loaded;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_keyEnabled) ?? true;
    _asked = prefs.getBool(_keyAsked) ?? false;
    _loaded = true;
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, value);
  }

  Future<void> markAsked() async {
    if (_asked) return;
    _asked = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAsked, true);
  }
}

/// 首页顶部的胶囊式实时活动。
///
/// 有传输任务时展开成「进度环 + 文件名 + 速度」，没有任务时收起成一条很窄的
/// 状态条（显示空间用量），全程用动画过渡，不打断滚动。
class LiveActivityCapsule extends StatefulWidget {
  const LiveActivityCapsule({
    super.key,
    this.onTap,
    this.storageText,
    this.storageProgress,
  });

  final VoidCallback? onTap;

  /// 没有传输任务时显示的容量文案（如 `10.01T / 10.01T`）。
  final String? storageText;
  final double? storageProgress;

  @override
  State<LiveActivityCapsule> createState() => _LiveActivityCapsuleState();
}

class _LiveActivityCapsuleState extends State<LiveActivityCapsule> {
  final UyouTransferManager _manager = UyouTransferManager.instance;
  Timer? _ticker;
  double _speed = 0;
  int _lastSent = 0;
  UyouTransferTask? _task;

  @override
  void initState() {
    super.initState();
    LiveActivitySettings.instance.addListener(_onSettings);
    _manager.addListener(_onTransfers);
    _sync();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    LiveActivitySettings.instance.removeListener(_onSettings);
    _manager.removeListener(_onTransfers);
    super.dispose();
  }

  void _onSettings() => setState(() {});

  void _onTransfers() => _sync();

  bool _ready = false;

  void _sync() {
    final active = _manager.tasks.where((t) => t.isActive).toList();
    final next = active.isEmpty ? null : active.first;
    if (next?.id != _task?.id) {
      _lastSent = next?.sent ?? 0;
      _speed = 0;
      _ticker?.cancel();
      if (next != null) {
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
          final task = _task;
          if (task == null) return;
          final delta = task.sent - _lastSent;
          _lastSent = task.sent;
          if (mounted) setState(() => _speed = delta.toDouble());
        });
      }
    }
    if (!_ready) {
      _task = next;
      _ready = true;
      return;
    }
    if (mounted) setState(() => _task = next);
  }

  String _speedText(double bytesPerSecond) {
    if (bytesPerSecond <= 0) return '';
    final text = UyouTransferManager.sizeText(bytesPerSecond.round());
    return '$text/s';
  }

  @override
  Widget build(BuildContext context) {
    final settings = LiveActivitySettings.instance;
    if (!settings.enabled) return const SizedBox.shrink();
    final task = _task;
    return AnimatedSize(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: task == null
              ? _idle(context)
              : _active(context, task),
        ),
      ),
    );
  }

  Widget _idle(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = widget.storageText;
    if (text == null) return const SizedBox.shrink();
    return Padding(
      key: const ValueKey('idle'),
      padding: const EdgeInsets.only(top: 8),
      child: GlassSurface(
        radius: 18,
        blur: 14,
        opacity: 0.22,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        highlight: 0.7,
        shadow: false,
        child: Row(
          children: [
            _LiveDot(color: scheme.primary, active: false),
            const SizedBox(width: 8),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: (widget.storageProgress ?? 0).clamp(0.0, 1.0),
                  minHeight: 3,
                  backgroundColor: scheme.onSurface.withValues(alpha: 0.08),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    scheme.primary.withValues(alpha: 0.65),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              text,
              style: TextStyle(
                fontSize: 10.5,
                height: 1,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _active(BuildContext context, UyouTransferTask task) {
    final scheme = Theme.of(context).colorScheme;
    final upload = task.kind == UyouTransferKind.upload;
    final color = upload ? UyouAccent.blue : UyouAccent.green;
    final speed = _speedText(_speed);
    return Padding(
      key: ValueKey(task.id),
      padding: const EdgeInsets.only(top: 8),
      child: GlassSurface(
        radius: 22,
        blur: 18,
        opacity: 0.34,
        highlight: 1,
        shadow: false,
        padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
        child: Row(
          children: [
            _PulseRing(progress: task.progress, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.15,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      task.statusText,
                      task.sizeText,
                      if (speed.isNotEmpty) speed,
                    ].where((e) => e.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.1,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

/// 首次进入首页时询问「是否允许实时显示」。
Future<void> requestLiveActivityPermission(BuildContext context) async {
  final settings = LiveActivitySettings.instance;
  await settings.load();
  if (settings.asked) return;
  await settings.markAsked();
  if (!context.mounted) return;
  final bool? allowed = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (context) => const _LiveActivitySheet(),
  );
  if (allowed != null) {
    await settings.setEnabled(allowed);
  }
}

class _LiveActivitySheet extends StatelessWidget {
  const _LiveActivitySheet();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: GlassSurface(
          radius: 28,
          blur: 26,
          opacity: 0.52,
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [UyouAccent.blue, UyouAccent.indigo],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: UyouAccent.blue.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(Icons.bolt_boost, color: Color(0xFFFFFFFF), size: 26),
              ),
              const SizedBox(height: 14),
              Text(
                '允许实时显示？',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '开启后，上传 / 下载进度会以实时活动的方式常驻首页顶部，'
                '退出 App 也能在通知栏看到进度，随时点开继续查看。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('暂不开启'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('允许'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 优享版强调色（避免 UI 层到处 import UyouStyle 造成循环依赖）。
class UyouAccent {
  UyouAccent._();

  static const Color blue = Color(0xFF0A84FF);
  static const Color indigo = Color(0xFF5E5CE6);
  static const Color green = Color(0xFF30D158);
  static const Color orange = Color(0xFFFF9F0A);
}

class _LiveDot extends StatefulWidget {
  const _LiveDot({required this.color, required this.active});

  final Color color;
  final bool active;

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = widget.active ? _controller.value : 0.35;
        return Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(alpha: 0.55 + 0.45 * t),
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.25 + 0.35 * t),
                blurRadius: 6 + 4 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 进度环：外圈轨道 + 内圈渐变进度 + 中心节奏光点。
class _PulseRing extends StatelessWidget {
  const _PulseRing({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 34,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: progress.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => CustomPaint(
          painter: _RingPainter(progress: value, color: color),
          child: Center(
            child: Text(
              '${(value * 100).round()}',
              style: TextStyle(
                fontSize: 9.5,
                height: 1,
                fontWeight: FontWeight.w700,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = size.shortestSide / 2 - 2;
    final Paint track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.16);
    canvas.drawCircle(center, radius, track);
    final Paint arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: [color.withValues(alpha: 0.35), color],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.max(0.02, progress) * 2 * math.pi,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress || old.color != color;
}
