import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Icons;

import '../../core/account_state.dart';
import '../../core/api/ilanzou_client.dart';
import '../../core/api/models.dart';
import '../../core/api/uyou_session.dart';
import '../../core/data/account_store.dart';
import '../../core/uyou_identity.dart';
import '../../core/uyou_member_mode.dart';
import '../../core/uyou_preferences.dart';
import '../../core/uyou_transfer_manager.dart';
import '../../core/uyou_widget_bridge.dart';
import '../app_icons.dart';
import '../live_activity.dart';
import '../motion.dart';
import '../uyou_drive_page.dart';
import 'uyou_settings_page.dart';
import 'uyou_style.dart';
import 'uyou_transfers_page.dart';

/// 优享版首页：账号/会员信息 + 空间 + 快捷操作 + 最近文件。
class UyouHomePage extends ConsumerStatefulWidget {
  const UyouHomePage({super.key, required this.onOpenProfile});

  final VoidCallback onOpenProfile;

  @override
  ConsumerState<UyouHomePage> createState() => _UyouHomePageState();
}

class _UyouHomePageState extends ConsumerState<UyouHomePage> {
  IlanzouProfile? _profile;
  List<LzFolder> _folders = [];
  List<LzFile> _files = [];
  bool _loading = true;
  String? _error;

  Account? get _account => ref.read(accountStateProvider).store.active;

  IlanzouClient? get _client {
    final account = _account;
    if (account == null) return null;
    try {
      return ref.read(uyouSessionProvider).clientFor(account);
    } catch (_) {
      return null;
    }
  }

  int _storageVersion = UyouTransferManager.instance.storageVersion;
  int _profileVersion = UyouTransferManager.instance.profileVersion;

  @override
  void initState() {
    super.initState();
    _load();
    LiveActivitySettings.instance.load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) requestLiveActivityPermission(context);
    });
    UyouTransferManager.instance.addListener(_onTransfers);
    final account = _account;
    if (account != null) UyouIdentityStore.load(account.uid);
  }

  void _onTransfers() {
    final manager = UyouTransferManager.instance;
    final storageChanged = manager.storageVersion != _storageVersion;
    final profileChanged = manager.profileVersion != _profileVersion;
    _storageVersion = manager.storageVersion;
    _profileVersion = manager.profileVersion;
    if (storageChanged) {
      _load(silent: true);
    } else if (profileChanged) {
      _refreshProfile();
    }
    _syncWidget();
  }

  Future<void> _refreshProfile() async {
    final client = _client;
    final account = _account;
    if (client == null || account == null) return;
    try {
      final profile = await client.profile(
        account.uid.replaceFirst('uyou_', ''),
      );
      if (mounted) setState(() => _profile = profile);
    } catch (_) {}
  }

  @override
  void dispose() {
    UyouTransferManager.instance.removeListener(_onTransfers);
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    final client = _client;
    final account = _account;
    if (client == null || account == null) {
      setState(() {
        _loading = false;
        _error = '账号不可用，请重新登录';
      });
      return;
    }
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final profile = await client.profile(
        account.uid.replaceFirst('uyou_', ''),
      );
      final list = await client.list('0');
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _folders = list.folders;
        _files = list.files;
        _loading = false;
      });
      _syncWidget();
      // 顺手把昵称/等级写回账号，切换账号时显示一致。
      try {
        final store = ref.read(accountStateProvider).store;
        await store.setNickname(account.uid, profile.nickname);
        await store.setLevel(
      account.uid,
      (profile.isVip || UyouMemberMode.enabled) ? '优享会员' : '免费',
    );
      } catch (_) {}
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is IlanzouException ? e.message : '加载失败：$e';
      });
    }
  }

  /// 把容量与传输进度推给桌面小组件；没加组件时原生侧会直接忽略。
  void _syncWidget() {
    final profile = _profile;
    if (profile == null) return;
    final total = profile.totalBytes;
    UyouWidgetBridge.sync(
      storageText: '${profile.usedText} / ${profile.totalText}',
      usedRatio: total > 0 ? profile.usedBytes / total : 0,
    );
  }

  void _openDrive({String? action}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UyouDrivePage(initialAction: action),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    if (account == null) return const SizedBox.shrink();
    return ValueListenableBuilder<UyouPreferences>(
      valueListenable: UyouPreferences.notifier,
      builder: (context, prefs, _) => _buildContent(context, account, prefs),
    );
  }

  Widget _buildContent(
    BuildContext context,
    Account account,
    UyouPreferences prefs,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '蓝奏云优享',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.4,
                                      ),
                                ),
                                if (prefs.homeGreeting)
                                  Text(
                                    _greeting(account),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: '传输',
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const UyouTransfersPage(),
                              ),
                            ),
                            icon: const Icon(Icons.swap_vert),
                          ),
                          IconButton(
                            tooltip: '设置',
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const UyouSettingsPage(),
                              ),
                            ),
                            icon: const Icon(Icons.settings_outlined),
                          ),
                          ValueListenableBuilder<UyouIdentity>(
                            valueListenable: UyouIdentityStore.notifier,
                            builder: (context, identity, _) {
                              final name = identity.name.isNotEmpty
                                  ? identity.name
                                  : account.nickname;
                              return IconButton(
                                tooltip: '我的',
                                onPressed: widget.onOpenProfile,
                                icon: CircleAvatar(
                                  radius: 16,
                                  backgroundColor: UyouStyle.blue.withValues(
                                    alpha: 0.16,
                                  ),
                                  backgroundImage: identity.hasAvatar
                                      ? FileImage(File(identity.avatarPath))
                                      : null,
                                  child: identity.hasAvatar
                                      ? null
                                      : Text(
                                          _initial(name, account.uid),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: UyouStyle.blue,
                                          ),
                                        ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      LiveActivityCapsule(
                        storageText: _profile == null
                            ? null
                            : '${_profile!.usedText} / ${_profile!.totalText}',
                        storageProgress: _profile == null || _profile!.totalBytes <= 0
                            ? null
                            : _profile!.usedBytes / _profile!.totalBytes,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const UyouTransfersPage(),
                          ),
                        ),
                      ),
                      if (prefs.homeHero) ...[
                        const SizedBox(height: 12),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 40),
                          child: _heroCard(context, account, prefs),
                        ),
                      ],
                      if (!_loading && _error == null) _statsRow(context),
                      if (_loading) ...[
                        const SizedBox(height: 20),
                        const LinearProgressIndicator(),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        UyouCard(
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            _error!,
                            style: TextStyle(color: scheme.error),
                          ),
                        ),
                      ],
                      if (prefs.homeQuick && _visibleQuickActions(prefs).isNotEmpty) ...[
                        const SizedBox(height: 18),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 120),
                          child: _quickActions(prefs),
                        ),
                      ],
                      if (prefs.homeRecent) ...[
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Text(
                              '最近文件',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: () => _openDrive(),
                              child: const Text('全部'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (prefs.homeRecent)
              SliverPadding(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                104 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (!_loading && _folders.isEmpty && _files.isEmpty)
                    UyouCard(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        children: [
                          Icon(
                            Icons.cloud_off,
                            size: 36,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 10),
                          const Text('还没有文件，点上面的按钮传一个'),
                        ],
                      ),
                    ),
                  for (final folder in _folders.take(3)) _folderRow(folder),
                  for (final file in _files.take(5)) _fileRow(file),
                ]),
              ),
            )
            else
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 104 + MediaQuery.viewPaddingOf(context).bottom,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _heroCard(
    BuildContext context,
    Account account,
    UyouPreferences prefs,
  ) {
    final profile = _profile;
    final vip = (profile?.isVip ?? false) || UyouMemberMode.enabled;
    final used = profile?.usedBytes ?? 0;
    final apiTotal = profile?.totalBytes ?? 0;
    final total = apiTotal;
    final totalText = profile != null && profile.totalBytes > 0
        ? profile.totalText
        : '—';
    final ratio = total > 0 ? (used / total).clamp(0.0, 1.0) : null;
    return ValueListenableBuilder<UyouIdentity>(
      valueListenable: UyouIdentityStore.notifier,
      builder: (context, identity, _) {
        final fallback = account.nickname.isEmpty
            ? (profile?.nickname ?? '优享用户')
            : account.nickname;
        final nickname = identity.name.isNotEmpty ? identity.name : fallback;
        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0B2E63).withValues(alpha: 0.26),
                blurRadius: 34,
                spreadRadius: -8,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: UyouStyle.coverGradient(prefs.coverStyle),
                    ),
                  ),
                ),
                // 玻璃镜面：左上角一团高光 + 底部压暗，让渐变不「平」。
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(-0.65, -0.85),
                          radius: 1.1,
                          colors: [
                            Colors.white.withValues(alpha: 0.34),
                            Colors.white.withValues(alpha: 0.06),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            const Color(0xFF06101F).withValues(alpha: 0.22),
                          ],
                          stops: const [0.55, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                    child: ClipOval(
                      child: identity.hasAvatar
                          ? Image.file(
                              File(identity.avatarPath),
                              width: 46,
                              height: 46,
                              fit: BoxFit.cover,
                            )
                          : Center(
                              child: Text(
                                _initial(nickname, account.uid),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nickname,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${vip ? prefs.vipTitle : '免费账号'} · '
                          '$totalText 空间',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (ratio != null) ...[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 5,
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  '已用 ${profile?.usedText ?? '0B'} / $totalText',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 11,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (!vip || prefs.showBenefitSpace)
                    UyouPill(
                      label: '$totalText 空间',
                      color: Colors.white,
                    ),
                  if (!vip || prefs.showBenefitFile)
                    UyouPill(
                      label: vip
                          ? '单文件 ${prefs.fileLabel}'
                          : '单文件 100MB',
                      color: Colors.white,
                    ),
                  if (vip && prefs.showBenefitSpeed)
                    UyouPill(label: prefs.speedLabel, color: Colors.white),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  ),
);
      },
    );
  }

  String _greeting(Account account) {
    final hour = DateTime.now().hour;
    final name = account.nickname.isEmpty ? '你好' : account.nickname;
    if (hour < 6) return '夜深了，$name';
    if (hour < 12) return '早上好，$name';
    if (hour < 18) return '下午好，$name';
    return '晚上好，$name';
  }

  Widget _statsRow(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final used = _profile?.usedText ?? '—';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          _stat(context, '${_folders.length}', '文件夹'),
          const SizedBox(width: 8),
          _stat(context, '${_files.length}', '文件'),
          const SizedBox(width: 8),
          _stat(context, used, '已用空间', color: scheme.primary),
        ],
      ),
    );
  }

  Widget _stat(
    BuildContext context,
    String value,
    String label, {
    Color? color,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: UyouCard(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: color ?? scheme.onSurface,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  List<(String, IconData, Color, String?)> _visibleQuickActions(
    UyouPreferences prefs,
  ) {
    final all = [
      if (prefs.quickUpload)
        ('上传文件', Icons.upload_file_outlined, UyouStyle.blue, 'file'),
      if (prefs.quickPhoto)
        ('上传照片', Icons.image_outlined, UyouStyle.green, 'image'),
      if (prefs.quickAudio)
        ('上传音频', Icons.music_note_outlined, UyouStyle.pink, 'audio'),
      if (prefs.quickDoc)
        ('上传文档', Icons.description_outlined, UyouStyle.indigo, 'doc'),
      if (prefs.quickArchive)
        ('上传压缩包', Icons.folder_zip_outlined, UyouStyle.vipGold, 'archive'),
      if (prefs.quickFolder)
        ('新建文件夹', Icons.create_new_folder_outlined, UyouStyle.green,
            'folder'),
      if (prefs.quickAll)
        ('全部文件', Icons.folder_open_outlined, UyouStyle.indigo, null),
    ];
    if (all.isEmpty) return all;
    return all;
  }

  Widget _quickActions(UyouPreferences prefs) {
    final actions = _visibleQuickActions(prefs);
    if (actions.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = actions.length >= 4 ? 4 : actions.length;
        final gap = 8.0;
        final width =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final action in actions)
              SizedBox(
                width: width,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _openDrive(action: action.$4),
                  child: UyouCard(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: UyouStyle.iconTile(action.$3),
                          child: Icon(action.$2, size: 18, color: action.$3),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          action.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _folderRow(LzFolder folder) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: UyouCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          leading: Container(
            width: 38,
            height: 38,
            decoration: UyouStyle.iconTile(UyouStyle.indigo),
            child: const Icon(Icons.folder, color: UyouStyle.indigo, size: 20),
          ),
          title: ExpandableText(
            folder.name,
            threshold: 22,
            collapsedLines: 1,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          subtitle: Text(folder.desc.isEmpty ? '文件夹' : folder.desc),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: () => _openDrive(action: 'folder:${folder.id}:${folder.name}'),
        ),
      ),
    );
  }

  Widget _fileRow(LzFile file) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: UyouCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          leading: Container(
            width: 38,
            height: 38,
            decoration: UyouStyle.iconTile(UyouStyle.blue),
            child: const Icon(
              Icons.insert_drive_file_outlined,
              color: UyouStyle.blue,
              size: 20,
            ),
          ),
          title: Row(
            children: [
              Flexible(
                child: ExpandableText(
                  _displayName(file.name),
                  threshold: 20,
                  collapsedLines: 1,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              const SizedBox(width: 6),
              const UyouPill(label: '优享', color: UyouStyle.indigo),
            ],
          ),
          subtitle: Text('${file.size} · ${file.time}'),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: () => _openDrive(),
        ),
      ),
    );
  }

  String _displayName(String name) {
    if (UyouPreferences.current.showExtensions) return name;
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? name : name.substring(0, dot);
  }

  String _initial(String nickname, String uid) {
    final name = nickname.trim().isNotEmpty ? nickname.trim() : uid;
    return name.substring(0, 1).toUpperCase();
  }
}
