import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Icons;

import '../../core/account_state.dart';
import '../../core/api/ilanzou_client.dart';
import '../../core/api/uyou_session.dart';
import '../../core/app_info.dart';
import '../../core/data/account_store.dart';
import '../../core/media_picker.dart';
import '../../core/uyou_identity.dart';
import '../../core/uyou_member_mode.dart';
import '../../core/uyou_preferences.dart';
import '../../core/uyou_size_format.dart';
import '../../core/uyou_transfer_manager.dart';
import '../app_icons.dart';
import 'uyou_recycle_page.dart';
import 'uyou_settings_page.dart';
import 'uyou_transfers_page.dart';
import 'uyou_style.dart';

/// 优享版「我的」：头像/昵称可点改，会员卡 + 回收站/设置入口。
class UyouProfilePage extends ConsumerStatefulWidget {
  const UyouProfilePage({super.key, required this.onOpenHome});

  final VoidCallback onOpenHome;

  @override
  ConsumerState<UyouProfilePage> createState() => _UyouProfilePageState();
}

class _UyouProfilePageState extends ConsumerState<UyouProfilePage> {
  IlanzouProfile? _profile;

  Account? get _account => ref.read(accountStateProvider).store.active;

  int _profileVersion = UyouTransferManager.instance.profileVersion;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    UyouTransferManager.instance.addListener(_onTransfers);
    final account = _account;
    if (account != null) UyouIdentityStore.load(account.uid);
  }

  void _onTransfers() {
    final version = UyouTransferManager.instance.profileVersion;
    if (version == _profileVersion) return;
    _profileVersion = version;
    _loadProfile();
  }

  @override
  void dispose() {
    UyouTransferManager.instance.removeListener(_onTransfers);
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final account = _account;
    if (account == null) return;
    try {
      final client = ref.read(uyouSessionProvider).clientFor(account);
      final profile = await client.profile(
        account.uid.replaceFirst('uyou_', ''),
      );
      if (mounted) {
        setState(() {
          _profile = profile;
        });
      }
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  Future<void> _editName(String current) async {
    final controller = TextEditingController(text: current);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('修改昵称'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 24,
          decoration: const InputDecoration(
            hintText: '输入显示名称',
            counterText: '',
          ),
          onSubmitted: (v) => Navigator.of(context).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    final account = _account;
    if (value == null || account == null) return;
    await UyouIdentityStore.setName(account.uid, value);
  }

  Future<void> _editAvatar() async {
    final account = _account;
    if (account == null) return;
    try {
      final picked = await MediaPicker.pick(MediaKind.image);
      if (picked.isEmpty) return;
      await UyouIdentityStore.setAvatar(account.uid, picked.first.path);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('头像选择失败：$e')));
    }
  }

  Future<void> _openRecycle() async {
    final account = _account;
    if (account == null) return;
    final client = ref.read(uyouSessionProvider).clientFor(account);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UyouRecyclePage(client: client),
      ),
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const UyouSettingsPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final account = _account;
    if (account == null) return const SizedBox.shrink();
    final profile = _profile;
    final vip = (profile?.isVip ?? false) || UyouMemberMode.enabled;
    return ListenableBuilder(
      listenable: UyouPreferences.notifier,
      builder: (context, _) {
        final prefs = UyouPreferences.current;
        return Scaffold(
      backgroundColor: scheme.surface,
      body: ValueListenableBuilder<UyouIdentity>(
        valueListenable: UyouIdentityStore.notifier,
        builder: (context, identity, _) {
          final fallback = account.nickname.isEmpty
              ? (profile?.nickname ?? account.uid)
              : account.nickname;
          final name = identity.name.isNotEmpty ? identity.name : fallback;
          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.paddingOf(context).top + 10,
              16,
              116 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '我的',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: '设置',
                    onPressed: _openSettings,
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _identityCard(context, name, identity, prefs),
              const SizedBox(height: 16),
              if (prefs.showVipCard) _vipCard(context, vip, profile, prefs),
              if (prefs.showVipCard && prefs.profileStats) ...[
                const SizedBox(height: 10),
                _storageStats(context, profile, vip, prefs),
              ],
              const SizedBox(height: 16),
              UyouCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    UyouRow(
                      title: '回收站',
                      subtitle: '恢复误删文件 · 会员功能',
                      onTap: _openRecycle,
                      color: UyouStyle.orange,
                    ),
                    const Divider(height: 1, indent: 14),
                    UyouRow(
                      title: '传输',
                      subtitle: '上传 / 下载进度、暂停、重试与删除',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const UyouTransfersPage(),
                        ),
                      ),
                      color: UyouStyle.green,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Text(
                  '蓝奏云优享 · $appVersion ($appBuild)',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
                  ),
                ),
              ),
            ],
          );
        },
      ),
        );
      },
    );
  }

  Widget _identityCard(
    BuildContext context,
    String name,
    UyouIdentity identity,
    UyouPreferences prefs,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return UyouCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        children: [
          GestureDetector(
            onTap: _editAvatar,
            child: Container(
              width: 88,
              height: 88,
              padding: prefs.avatarRing ? const EdgeInsets.all(3) : EdgeInsets.zero,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: prefs.avatarRing
                    ? UyouStyle.coverGradient(prefs.coverStyle)
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: UyouStyle.blue.withValues(alpha: 0.18),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipOval(
                child: identity.hasAvatar
                    ? Image.file(
                        File(identity.avatarPath),
                        width: 88,
                        height: 88,
                        fit: BoxFit.cover,
                      )
                    : Center(
                        child: Text(
                          name.substring(0, 1).toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: () => _editName(identity.name.isNotEmpty ? identity.name : name),
            behavior: HitTestBehavior.opaque,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: _editAvatar,
            child: Text(
              '点击头像更换 · 点击名称修改',
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _vipCard(
    BuildContext context,
    bool vip,
    IlanzouProfile? profile,
    UyouPreferences prefs,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final used = profile?.usedText ?? '0B';
    final usedBytes = profile?.usedBytes ?? 0;
    final spaceText = profile != null && profile.totalBytes > 0
        ? profile.totalText
        : '—';
    final totalBytes = profile?.totalBytes ?? 0;
    final ratio = totalBytes > 0 ? (usedBytes / totalBytes).clamp(0.0, 1.0) : null;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: vip ? UyouStyle.vipGradient : null,
        color: vip ? null : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(26),
        border: vip
            ? Border.all(color: const Color(0x55FFD37A), width: 1)
            : Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                vip ? prefs.vipTitle : '免费账号',
                style: TextStyle(
                  color: vip ? Colors.white : scheme.onSurface,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const Spacer(),
              Text(
                spaceText,
                style: TextStyle(
                  color: vip ? const Color(0xFFFFD37A) : scheme.onSurfaceVariant,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '已用 $used / $spaceText',
            style: TextStyle(
              fontSize: 12,
              color: vip
                  ? Colors.white.withValues(alpha: 0.75)
                  : scheme.onSurfaceVariant,
            ),
          ),
          if (ratio != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 4,
                backgroundColor: vip
                    ? Colors.white.withValues(alpha: 0.16)
                    : scheme.surfaceContainerHigh,
                valueColor: AlwaysStoppedAnimation(
                  vip ? const Color(0xFFFFD37A) : scheme.primary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!vip || prefs.showBenefitSpace)
                _benefit(vip, profile != null && profile.totalBytes > 0 ? '${profile.totalText} 空间' : '会员空间'),
              if (!vip || prefs.showBenefitFile)
                _benefit(vip, vip ? '${prefs.fileLabel} 单文件' : '100MB 单文件'),
              if (vip && prefs.showBenefitSpeed) _benefit(vip, prefs.speedLabel),
              if (vip && prefs.showBenefitRecycle) _benefit(vip, '回收站'),
              if (vip && prefs.showBenefitPreview) _benefit(vip, '在线预览'),
              if (vip && prefs.showBenefitBatch) _benefit(vip, '批量下载'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _storageStats(
    BuildContext context,
    IlanzouProfile? profile,
    bool vip,
    UyouPreferences prefs,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final used = profile?.usedText ?? '0B';
    final total = profile?.totalBytes ?? 0;
    final totalText = profile != null && total > 0
        ? profile.totalText
        : '—';
    final free = total > 0 && profile != null
        ? UyouSizeFormat.text((total - profile.usedBytes).clamp(0, total))
        : '—';
    Widget item(String value, String label) => Expanded(
      child: UyouCard(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
    return Row(
      children: [
        item(used, '已用'),
        const SizedBox(width: 8),
        item(totalText, '总空间'),
        const SizedBox(width: 8),
        item(free, '剩余'),
      ],
    );
  }

  Widget _benefit(bool vip, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: vip
            ? Colors.white.withValues(alpha: 0.12)
            : UyouStyle.blue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          color: vip ? Colors.white : UyouStyle.blue,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
