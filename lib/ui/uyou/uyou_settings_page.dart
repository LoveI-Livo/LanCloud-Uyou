import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Icons;

import '../../core/account_session.dart';
import '../../core/account_state.dart';
import '../../core/api/ilanzou_client.dart';
import '../../core/api/uyou_session.dart';
import '../../core/app_info.dart';
import '../../core/data/account_store.dart';
import '../../core/theme_settings_state.dart';
import '../../core/uyou_cache_manager.dart';
import '../../core/uyou_identity.dart';
import '../../core/uyou_member_mode.dart';
import '../../core/uyou_preferences.dart';
import '../../core/uyou_transfer.dart';
import '../../core/uyou_transfer_manager.dart';
import '../app_icons.dart';
import '../live_activity.dart';
import '../../core/uyou_widget_bridge.dart';
import 'uyou_about_page.dart';
import 'uyou_login_page.dart';
import 'uyou_style.dart';
import 'uyou_transfers_page.dart';

/// 设置：账号、会员、外观、底栏、首页、文件页、传输、交互与关于。
class UyouSettingsPage extends ConsumerStatefulWidget {
  const UyouSettingsPage({super.key});

  @override
  ConsumerState<UyouSettingsPage> createState() => _UyouSettingsPageState();
}

class _UyouSettingsPageState extends ConsumerState<UyouSettingsPage> {
  Account? get _account => ref.read(accountStateProvider).store.active;
  int? _cacheBytes;
  bool _cacheBusy = false;
  IlanzouProfile? _profile;
  int _profileVersion = UyouTransferManager.instance.profileVersion;

  @override
  void initState() {
    super.initState();
    _refreshCache();
    Future<void>.microtask(_loadProfile);
    UyouTransferManager.instance.addListener(_onTransfers);
  }

  @override
  void dispose() {
    UyouTransferManager.instance.removeListener(_onTransfers);
    super.dispose();
  }

  void _onTransfers() {
    final version = UyouTransferManager.instance.profileVersion;
    if (version == _profileVersion) return;
    _profileVersion = version;
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final account = _account;
    if (account == null) return;
    try {
      final client = ref.read(uyouSessionProvider).clientFor(account);
      final profile = await client.profile(
        account.uid.replaceFirst('uyou_', ''),
      );
      if (mounted) setState(() => _profile = profile);
    } catch (_) {}
  }

  Future<void> _refreshCache() async {
    final bytes = await UyouCacheManager.sizeBytes();
    if (!mounted) return;
    setState(() => _cacheBytes = bytes);
  }

  Future<void> _clearCache() async {
    if (_cacheBusy) return;
    if (UyouTransferManager.instance.hasActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('有传输任务正在进行，请先暂停或删除后再清理缓存')),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清理缓存'),
        content: Text(
          '将删除上传压缩临时文件、下载中转文件、选择文件副本、图片缓存与 '
          'WebView 缓存（${_cacheBytes == null ? '统计中' : UyouCacheManager.sizeText(_cacheBytes!)}）。'
          '\n\n账号、登录状态、昵称头像、会员模式、设置和已保存到系统目录的文件都会保留。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _cacheBusy = true);
    final cleared = await UyouCacheManager.clear();
    if (!mounted) return;
    setState(() => _cacheBusy = false);
    await _refreshCache();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已清理 ${UyouCacheManager.sizeText(cleared)} 缓存')),
    );
  }

  Future<void> _editText(
    String title,
    String current,
    Future<void> Function(String) save,
  ) async {
    final controller = TextEditingController(text: current);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 24,
          decoration: InputDecoration(hintText: '留空恢复默认'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await save(value);
  }

  Future<void> _switchAccount(Account account) async {
    if (account.uid == _account?.uid) return;
    Navigator.of(context).pop();
    await ref.read(accountSessionProvider).switchAccount(account.uid);
  }

  Future<void> _logout() async {
    final account = _account;
    if (account == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录'),
        content: Text('确定退出「${account.nickname}」吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    ref.read(uyouSessionProvider).remove(account.uid);
    await ref.read(accountSessionProvider).removeAccount(account.uid);
    await UyouWidgetBridge.clear();
  }

  void _showAccounts() {
    final accounts = ref
        .read(accountStateProvider)
        .store
        .accounts
        .where((a) => a.isUyou)
        .toList();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                '优享版账号',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final account in accounts)
              ValueListenableBuilder<UyouIdentity>(
                valueListenable: UyouIdentityStore.notifier,
                builder: (context, identity, _) {
                  final name = account.uid == identity.uid
                      ? identity.name
                      : '';
                  final shown = name.isNotEmpty
                      ? name
                      : account.nickname.isEmpty
                      ? account.uid
                      : account.nickname;
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: UyouStyle.blue.withValues(alpha: 0.14),
                      backgroundImage:
                          account.uid == identity.uid && identity.hasAvatar
                          ? FileImage(File(identity.avatarPath))
                          : null,
                      child: identity.hasAvatar
                          ? null
                          : Text(
                              shown.substring(0, 1).toUpperCase(),
                              style: const TextStyle(
                                color: UyouStyle.blue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                    title: Text(shown),
                    subtitle: Text(account.uid),
                    trailing: account.uid == _account?.uid
                        ? const Icon(Icons.check, color: UyouStyle.blue)
                        : null,
                    onTap: () => _switchAccount(account),
                  );
                },
              ),
            ListTile(
              title: const Text('添加优享版账号'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const UyouLoginPage(popOnSuccess: true),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _resetAppearance() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('恢复默认外观'),
        content: const Text('会把颜色、底栏、首页、文件页和传输设置全部恢复默认，'
            '不会影响账号与会员模式。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('恢复'),
          ),
        ],
      ),
    );
    if (ok == true) await UyouPreferences.reset();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeSettingsStateProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([UyouPreferences.notifier, theme.revision]),
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final account = _account;
        final prefs = UyouPreferences.current;
        final member = UyouMemberMode.enabled;
        return Scaffold(
          backgroundColor: scheme.surface,
          appBar: AppBar(
            backgroundColor: scheme.surface,
            surfaceTintColor: Colors.transparent,
            title: const Text('设置'),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              24 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            children: [
              _collapsibleSection(
                context,
                '账号',
                initiallyExpanded: true,
                children: [
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    UyouRow(
                      title: account == null
                          ? '未登录'
                          : (account.nickname.isEmpty
                                ? account.uid
                                : account.nickname),
                      subtitle: account == null ? '添加优享版账号' : account.uid,
                      onTap: _showAccounts,
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    UyouRow(
                      title: account == null ? '登录优享版' : '退出登录',
                      subtitle: account == null ? null : '不会删除本地缓存',
                      onTap: account == null
                          ? () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const UyouLoginPage(),
                              ),
                            )
                          : _logout,
                    ),
                  ],
                ),
              ),
                ]),
              const SizedBox(height: 10),
              _collapsibleSection(
                context,
                '会员',
                initiallyExpanded: true,
                children: [
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    UyouRow(
                      title: '优享会员模式',
                      subtitle: member
                          ? '${_profile != null && _profile!.totalBytes > 0 ? _profile!.totalText : '—'} 空间'
                                ' · 单文件 10GB 分片直传'
                          : '免费模式 · 10GB 空间 / 100MB 单文件',
                      showChevron: false,
                      trailing: Switch(
                        value: member,
                        onChanged: (value) async {
                          await UyouMemberMode.setEnabled(value);
                          setState(() {});
                        },
                      ),
                    ),
                  ],
                ),
              ),
                ]),
              const SizedBox(height: 10),
              _collapsibleSection(
                context,
                '会员权益展示',
                initiallyExpanded: false,
                children: [
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _textRow(
                      context,
                      title: '会员名称',
                      value: prefs.vipTitle,
                      onTap: () => _editText(
                        '会员名称',
                        prefs.vipTitle,
                        (value) => UyouPreferences.save(
                          prefs.copyWith(vipTitle: value.isEmpty ? '优享会员' : value),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _switchRow(
                      context,
                      title: '显示会员卡片',
                      subtitle: '我的页顶部的会员信息卡',
                      value: prefs.showVipCard,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(showVipCard: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '空间权益',
                      subtitle: '显示存储空间标签',
                      value: prefs.showBenefitSpace,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(showBenefitSpace: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '单文件权益',
                      subtitle: '显示单文件大小标签',
                      value: prefs.showBenefitFile,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(showBenefitFile: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '速度权益',
                      subtitle: '显示上传与下载速度标签',
                      value: prefs.showBenefitSpeed,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(showBenefitSpeed: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '回收站权益',
                      subtitle: '显示回收站标签',
                      value: prefs.showBenefitRecycle,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(showBenefitRecycle: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '在线预览权益',
                      subtitle: '显示在线预览标签',
                      value: prefs.showBenefitPreview,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(showBenefitPreview: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '批量下载权益',
                      subtitle: '显示批量下载标签',
                      value: prefs.showBenefitBatch,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(showBenefitBatch: value),
                      ),
                    ),
                  ],
                ),
              ),
                ]),
              const SizedBox(height: 10),
              _collapsibleSection(
                context,
                '外观',
                initiallyExpanded: false,
                children: [
              _choiceCard(
                context,
                title: '主题模式',
                subtitle: '跟随系统 / 浅色 / 深色',
                value: theme.themeMode,
                items: const [
                  ('system', '跟随系统'),
                  ('light', '浅色'),
                  ('dark', '深色'),
                ],
                onChanged: theme.setThemeMode,
              ),
              const SizedBox(height: 10),
              _appearanceColors(context, theme),
              const SizedBox(height: 10),
              _appearanceColorsExtra(context, theme),
              const SizedBox(height: 10),
              _choiceCard(
                context,
                title: '封面风格',
                subtitle: '首页账号卡与我的页头像底色',
                value: prefs.coverStyle,
                items: const [
                  ('aurora', '极光'),
                  ('ocean', '海洋'),
                  ('sunset', '落日'),
                  ('mono', '石墨'),
                ],
                onChanged: (value) =>
                    UyouPreferences.save(prefs.copyWith(coverStyle: value)),
              ),
              const SizedBox(height: 10),
              _sliderCard(
                context,
                title: '卡片圆角',
                subtitle: '${prefs.cornerRadius.toStringAsFixed(0)} px',
                value: prefs.cornerRadius,
                min: 12,
                max: 32,
                divisions: 10,
                onChanged: (value) => UyouPreferences.save(
                  prefs.copyWith(cornerRadius: value),
                ),
              ),
              const SizedBox(height: 10),
              _sliderCard(
                context,
                title: '界面字号',
                subtitle: '${(prefs.textScale * 100).round()}%',
                value: prefs.textScale,
                min: 0.9,
                max: 1.2,
                divisions: 6,
                onChanged: (value) =>
                    UyouPreferences.save(prefs.copyWith(textScale: value)),
              ),
                ]),
              const SizedBox(height: 10),
              _collapsibleSection(
                context,
                '悬浮底栏',
                initiallyExpanded: false,
                children: [
              _choiceCard(
                context,
                title: '底栏样式',
                subtitle: '悬浮胶囊 / 贴底 / 极简',
                value: prefs.bottomBarStyle,
                items: const [
                  ('floating', '悬浮'),
                  ('docked', '贴底'),
                  ('minimal', '极简'),
                ],
                onChanged: (value) =>
                    UyouPreferences.save(prefs.copyWith(bottomBarStyle: value)),
              ),
              const SizedBox(height: 10),
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _switchRow(
                      context,
                      title: '显示文字',
                      subtitle: '底栏图标下方显示「首页 / 文件 / 我的」',
                      value: prefs.bottomBarLabels,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(bottomBarLabels: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '紧凑底栏',
                      subtitle: '降低高度与图标尺寸',
                      value: prefs.bottomBarCompact,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(bottomBarCompact: value),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _sliderCard(
                context,
                title: '毛玻璃透明度',
                subtitle: '${(prefs.glassOpacity * 100).round()}%',
                value: prefs.glassOpacity,
                min: 0.55,
                max: 1,
                divisions: 9,
                onChanged: (value) =>
                    UyouPreferences.save(prefs.copyWith(glassOpacity: value)),
              ),
              const SizedBox(height: 10),
              _sliderCard(
                context,
                title: '毛玻璃模糊',
                subtitle: prefs.glassBlur.toStringAsFixed(0),
                value: prefs.glassBlur,
                min: 0,
                max: 40,
                divisions: 8,
                onChanged: (value) =>
                    UyouPreferences.save(prefs.copyWith(glassBlur: value)),
              ),
                ]),
              const SizedBox(height: 10),
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: ListenableBuilder(
                  listenable: LiveActivitySettings.instance,
                  builder: (context, _) {
                    final live = LiveActivitySettings.instance;
                    return _switchRow(
                      context,
                      title: '实时显示',
                      subtitle: '首页顶部常驻传输进度（实时活动）',
                      value: live.enabled,
                      onChanged: (value) => live.setEnabled(value),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              _collapsibleSection(
                context,
                '首页',
                initiallyExpanded: false,
                children: [
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _switchRow(
                      context,
                      title: '显示账号卡',
                      subtitle: '昵称、会员与空间用量',
                      value: prefs.homeHero,
                      onChanged: (value) =>
                          UyouPreferences.save(prefs.copyWith(homeHero: value)),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '显示问候语',
                      subtitle: '按时段显示「早上好 / 下午好」',
                      value: prefs.homeGreeting,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(homeGreeting: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '显示快捷操作',
                      subtitle: '上传、照片、文件夹、全部文件',
                      value: prefs.homeQuick,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(homeQuick: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '显示最近文件',
                      subtitle: '最近文件夹与文件列表',
                      value: prefs.homeRecent,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(homeRecent: value),
                      ),
                    ),
                  ],
                ),
              ),
              if (prefs.homeQuick) ...[
                const SizedBox(height: 10),
                UyouCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      _switchRow(
                        context,
                        title: '快捷：上传文件',
                        value: prefs.quickUpload,
                        onChanged: (value) => UyouPreferences.save(
                          prefs.copyWith(quickUpload: value),
                        ),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _switchRow(
                        context,
                        title: '快捷：上传照片',
                        value: prefs.quickPhoto,
                        onChanged: (value) => UyouPreferences.save(
                          prefs.copyWith(quickPhoto: value),
                        ),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _switchRow(
                        context,
                        title: '快捷：上传音频',
                        value: prefs.quickAudio,
                        onChanged: (value) => UyouPreferences.save(
                          prefs.copyWith(quickAudio: value),
                        ),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _switchRow(
                        context,
                        title: '快捷：上传文档',
                        value: prefs.quickDoc,
                        onChanged: (value) => UyouPreferences.save(
                          prefs.copyWith(quickDoc: value),
                        ),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _switchRow(
                        context,
                        title: '快捷：上传压缩包',
                        value: prefs.quickArchive,
                        onChanged: (value) => UyouPreferences.save(
                          prefs.copyWith(quickArchive: value),
                        ),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _switchRow(
                        context,
                        title: '快捷：新建文件夹',
                        value: prefs.quickFolder,
                        onChanged: (value) => UyouPreferences.save(
                          prefs.copyWith(quickFolder: value),
                        ),
                      ),
                      const Divider(height: 1, indent: 14, endIndent: 14),
                      _switchRow(
                        context,
                        title: '快捷：全部文件',
                        value: prefs.quickAll,
                        onChanged: (value) => UyouPreferences.save(
                          prefs.copyWith(quickAll: value),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
                ]),
              const SizedBox(height: 10),
              _collapsibleSection(
                context,
                '文件页',
                initiallyExpanded: false,
                children: [
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _switchRow(
                      context,
                      title: '默认网格视图',
                      subtitle: '打开文件页时使用网格而不是列表',
                      value: prefs.defaultGrid,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(defaultGrid: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '显示文件扩展名',
                      subtitle: '关闭后列表里只显示主文件名',
                      value: prefs.showExtensions,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(showExtensions: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '紧凑列表',
                      subtitle: '更小的行高，一屏显示更多文件',
                      value: prefs.compactList,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(compactList: value),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _choiceCard(
                context,
                title: '默认排序',
                subtitle: '名称 / 大小 / 时间',
                value: prefs.defaultSort,
                items: const [
                  ('name', '名称'),
                  ('size', '大小'),
                  ('time', '时间'),
                ],
                onChanged: (value) =>
                    UyouPreferences.save(prefs.copyWith(defaultSort: value)),
              ),
                ]),
              const SizedBox(height: 10),
              _collapsibleSection(
                context,
                '我的页面',
                initiallyExpanded: false,
                children: [
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _switchRow(
                      context,
                      title: '头像圆环',
                      subtitle: '用封面渐变描边头像',
                      value: prefs.avatarRing,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(avatarRing: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '空间统计卡片',
                      subtitle: '显示已用、总空间与剩余',
                      value: prefs.profileStats,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(profileStats: value),
                      ),
                    ),
                  ],
                ),
              ),
                ]),
              const SizedBox(height: 10),
              _collapsibleSection(
                context,
                '传输',
                initiallyExpanded: false,
                children: [
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: UyouRow(
                  title: '传输任务',
                  subtitle: '查看上传 / 下载进度、暂停、继续、重试、删除',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const UyouTransfersPage(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _choiceCard(
                context,
                title: '分片大小',
                subtitle: '大文件上传时每片的大小（七牛最小 4MB）',
                value: '${prefs.chunkSizeMb}',
                items: const [
                  ('4', '4 MB'),
                  ('8', '8 MB'),
                  ('16', '16 MB'),
                  ('32', '32 MB'),
                ],
                onChanged: (value) => UyouPreferences.save(
                  prefs.copyWith(chunkSizeMb: int.parse(value)),
                ),
              ),
              const SizedBox(height: 10),
              _switchRowCard(
                context,
                title: '不支持的格式自动打包',
                subtitle: '不在常见格式清单里的文件，上传前自动压成 zip',
                value: prefs.autoZipUnsupported,
                onChanged: (value) => UyouPreferences.save(
                  prefs.copyWith(autoZipUnsupported: value),
                ),
              ),
              const SizedBox(height: 10),
              _sliderCard(
                context,
                title: '下载限速',
                subtitle: UyouTransfer.speedText(prefs.downloadLimitKbps),
                value: prefs.downloadLimitKbps.toDouble(),
                min: 0,
                max: 10240,
                divisions: 20,
                onChanged: (value) => UyouPreferences.save(
                  prefs.copyWith(downloadLimitKbps: value.round()),
                ),
              ),
              const SizedBox(height: 10),
              _sliderCard(
                context,
                title: '上传限速',
                subtitle: UyouTransfer.speedText(prefs.uploadLimitKbps),
                value: prefs.uploadLimitKbps.toDouble(),
                min: 0,
                max: 10240,
                divisions: 20,
                onChanged: (value) => UyouPreferences.save(
                  prefs.copyWith(uploadLimitKbps: value.round()),
                ),
              ),
                ]),
              const SizedBox(height: 10),
              _collapsibleSection(
                context,
                '交互',
                initiallyExpanded: false,
                children: [
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _switchRow(
                      context,
                      title: '页面动画',
                      subtitle: '底栏切换与卡片过渡',
                      value: prefs.animations,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(animations: value),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _switchRow(
                      context,
                      title: '触感反馈',
                      subtitle: '选择、切换与长按时的轻微震动',
                      value: prefs.haptics,
                      onChanged: (value) => UyouPreferences.save(
                        prefs.copyWith(haptics: value),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _choiceCard(
                context,
                title: '系统动画',
                subtitle: '跟随系统 / 始终开启 / 关闭全局动画',
                value: theme.motionMode,
                items: const [
                  ('auto', '跟随系统'),
                  ('on', '始终开启'),
                  ('off', '关闭'),
                ],
                onChanged: theme.setMotionMode,
              ),
                ]),
              const SizedBox(height: 10),
              _collapsibleSection(
                context,
                '存储与缓存',
                initiallyExpanded: false,
                children: [
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    UyouRow(
                      title: '缓存大小',
                      subtitle: _cacheBytes == null
                          ? '统计中…'
                          : UyouCacheManager.sizeText(_cacheBytes!),
                      showChevron: false,
                      trailing: IconButton(
                        onPressed: _refreshCache,
                        icon: const Icon(Icons.refresh, size: 20),
                        tooltip: '重新统计',
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    UyouRow(
                      title: _cacheBusy ? '正在清理…' : '清理全部缓存',
                      subtitle: '临时包、下载中转、图片缓存、WebView 缓存；保留账号与设置',
                      onTap: _cacheBusy ? null : _clearCache,
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    UyouRow(
                      title: '清除已完成传输记录',
                      subtitle: '只删除列表记录，不影响已保存的文件',
                      onTap: () {
                        UyouTransferManager.instance.clearFinished();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已清除传输记录')),
                        );
                      },
                    ),
                  ],
                ),
              ),
                ]),
              const SizedBox(height: 10),
              _collapsibleSection(
                context,
                '关于',
                initiallyExpanded: false,
                children: [
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    UyouRow(
                      title: '关于、免责声明与更新记录',
                      subtitle: '版本 $appVersion ($appBuild) · 仓库地址 · 开源许可',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const UyouAboutPage(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
                ]),
              const SizedBox(height: 18),
              TextButton(
                onPressed: _resetAppearance,
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                child: const Text('恢复默认外观'),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  '蓝奏云优享 · $appVersion ($appBuild)',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _appearanceColors(
    BuildContext context,
    ThemeSettingsState theme,
  ) {
    final scheme = Theme.of(context).colorScheme;
    const colors = [
      (0xFF0A84FF, '蓝'),
      (0xFF5E5CE6, '紫'),
      (0xFFFF375F, '粉'),
      (0xFF30D158, '绿'),
      (0xFFFF9F0A, '橙'),
      (0xFF64D2FF, '青'),
      (0xFFE8B44B, '金'),
      (0xFF8E8E93, '石墨'),
    ];
    return UyouCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('主题颜色', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(
            '选择后关闭动态取色，使用固定主题色',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final color in colors)
                GestureDetector(
                  onTap: () async {
                    if (theme.dynamicColor) await theme.setDynamicColor(false);
                    await theme.setThemeSeed(color.$1);
                  },
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Color(color.$1),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: theme.themeSeed == color.$1 &&
                                !theme.dynamicColor
                            ? scheme.onSurface
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: theme.themeSeed == color.$1 && !theme.dynamicColor
                        ? const Icon(Icons.check, color: Colors.white, size: 18)
                        : null,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _appearanceColorsExtra(
    BuildContext context,
    ThemeSettingsState theme,
  ) {
    return UyouCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          _switchRow(
            context,
            title: '动态取色',
            subtitle: 'Android 12+ 跟随系统壁纸取色',
            value: theme.dynamicColor,
            onChanged: theme.setDynamicColor,
          ),
          const Divider(height: 1, indent: 14, endIndent: 14),
          _switchRow(
            context,
            title: '深黑模式',
            subtitle: '深色主题使用纯黑背景',
            value: theme.oledBlack,
            onChanged: theme.setOledBlack,
          ),
        ],
      ),
    );
  }

  Widget _textRow(
    BuildContext context, {
    required String title,
    required String value,
    required VoidCallback onTap,
  }) {
    return UyouRow(
      title: title,
      subtitle: value,
      onTap: onTap,
    );
  }

  Widget _collapsibleSection(
    BuildContext context,
    String title, {
    bool initiallyExpanded = false,
    required List<Widget> children,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return UyouCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: PageStorageKey<String>('uyou-settings-$title'),
          initiallyExpanded: initiallyExpanded,
          maintainState: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 1),
          childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
          iconColor: scheme.primary,
          collapsedIconColor: scheme.onSurfaceVariant,
          title: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          children: children,
        ),
      ),
    );
  }

  Widget _switchRow(
    BuildContext context, {
    required String title,
    String? subtitle,
    required bool value,
    required Future<void> Function(bool) onChanged,
  }) {
    return UyouRow(
      title: title,
      subtitle: subtitle,
      showChevron: false,
      trailing: Switch(
        value: value,
        onChanged: (v) => onChanged(v),
      ),
    );
  }

  Widget _switchRowCard(
    BuildContext context, {
    required String title,
    String? subtitle,
    required bool value,
    required Future<void> Function(bool) onChanged,
  }) {
    return UyouCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: _switchRow(
        context,
        title: title,
        subtitle: subtitle,
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  Widget _choiceCard(
    BuildContext context, {
    required String title,
    String? subtitle,
    required String value,
    required List<(String, String)> items,
    required Future<void> Function(String) onChanged,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return UyouCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in items)
                ChoiceChip(
                  label: Text(item.$2),
                  selected: value == item.$1,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => onChanged(item.$1),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sliderCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required Future<void> Function(double) onChanged,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return UyouCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: (v) => onChanged(v),
          ),
        ],
      ),
    );
  }
}
