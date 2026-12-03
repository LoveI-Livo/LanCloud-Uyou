import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Icons;

import '../../core/account_state.dart';
import '../../core/uyou_member_mode.dart';
import '../../core/uyou_preferences.dart';
import '../app_icons.dart';
import '../uyou_drive_page.dart';
import 'uyou_home_page.dart';
import 'uyou_login_page.dart';
import 'uyou_profile_page.dart';
import 'uyou_style.dart';

/// 优享版专用 App 外壳：三页 + iOS 风格悬浮底栏。
///
/// 这里完全绕开普通版的主壳：没有普通版账号、没有网页登录入口，
/// 只有优享版账号与优享版网盘。
class UyouRoot extends ConsumerStatefulWidget {
  const UyouRoot({super.key});

  @override
  ConsumerState<UyouRoot> createState() => _UyouRootState();
}

class _UyouRootState extends ConsumerState<UyouRoot> {
  final PageController _controller = PageController();
  int _index = 0;
  bool _memberLoaded = false;

  @override
  void initState() {
    super.initState();
    UyouMemberMode.load().then((_) {
      if (mounted) setState(() => _memberLoaded = true);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int index) {
    if (_index == index) return;
    final prefs = UyouPreferences.current;
    if (prefs.haptics) HapticFeedback.selectionClick();
    setState(() => _index = index);
    _controller.animateToPage(
      index,
      duration: prefs.animations
          ? const Duration(milliseconds: 320)
          : Duration.zero,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(accountStateProvider);
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final account = state.store.active;
        final ready = account != null && account.isUyou;
        if (!ready) {
          return const UyouLoginPage();
        }
        if (!_memberLoaded) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final scheme = Theme.of(context).colorScheme;
        final prefs = UyouPreferences.current;
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(prefs.textScale),
          ),
          child: Scaffold(
            backgroundColor: scheme.surface,
            extendBody: true,
            body: PageView(
              controller: _controller,
              physics: const ClampingScrollPhysics(),
              onPageChanged: (i) => setState(() => _index = i),
              children: [
                UyouHomePage(onOpenProfile: () => _go(2)),
                const UyouDrivePage(tabIndex: 1),
                UyouProfilePage(onOpenHome: () => _go(0)),
              ],
            ),
            bottomNavigationBar: _floatingBar(context, scheme, prefs),
          ),
        );
      },
    );
  }

  Widget _floatingBar(
    BuildContext context,
    ColorScheme scheme,
    UyouPreferences prefs,
  ) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final docked = prefs.bottomBarStyle == 'docked';
    final minimal = prefs.bottomBarStyle == 'minimal';
    final horizontal = docked || minimal ? 10.0 : 20.0;
    final height = prefs.bottomBarCompact ? 48.0 : 56.0;
    final radius = minimal ? 22.0 : (docked ? 24.0 : 30.0);
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 8 + bottom),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: minimal
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: docked ? 0.06 : 0.10),
                    blurRadius: docked ? 16 : 28,
                    offset: Offset(0, docked ? 4 : 10),
                  ),
                ],
        ),
        child: UyouGlass(
          radius: radius,
          opacity: minimal ? prefs.glassOpacity * 0.62 : prefs.glassOpacity,
          blur: prefs.glassBlur,
          padding: const EdgeInsets.all(5),
          child: SizedBox(
            height: height,
            child: Row(
              children: [
                _item(
                  context,
                  prefs,
                  0,
                  Icons.browse_outlined,
                  Icons.browse_outlined,
                  '首页',
                ),
                _item(
                  context,
                  prefs,
                  1,
                  Icons.folder_outlined,
                  Icons.folder,
                  '文件',
                ),
                _item(
                  context,
                  prefs,
                  2,
                  Icons.person_outline,
                  Icons.person,
                  '我的',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(
    BuildContext context,
    UyouPreferences prefs,
    int index,
    IconData icon,
    IconData selectedIcon,
    String label,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _index == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => _go(index),
        child: AnimatedContainer(
          duration: prefs.animations
              ? const Duration(milliseconds: 220)
              : Duration.zero,
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? selectedIcon : icon,
                size: 22,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              if (prefs.bottomBarLabels) ...[
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.0,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
