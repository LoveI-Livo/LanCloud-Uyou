import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/account_state.dart';
import '../core/data/account_store.dart';
import '../core/api/ilanzou_client.dart';
import '../core/api/uyou_session.dart';
import 'common.dart';

/// 「我的」页里的优享版会员卡。
///
/// 只在该账号是优享版（[Account.isUyou]）时出现，位置紧贴账号卡下方，
/// 视觉沿用普通版「我的」页的 SegmentedList / ListTile，不另起一套风格：
/// * 第一行是会员状态（接口能识别出会员就显示会员名，识别不出就显示账号等级）
/// * 第二行是容量：会员 10T + 原有 10G，接口返回的就是相加后的总量
/// * 第三行是权益条目：单文件上限、下载速度，会员才有
class UyouMembershipCard extends ConsumerStatefulWidget {
  const UyouMembershipCard({super.key});

  @override
  ConsumerState<UyouMembershipCard> createState() => _UyouMembershipCardState();
}

class _UyouMembershipCardState extends ConsumerState<UyouMembershipCard> {
  IlanzouProfile? _profile;
  bool _loading = true;

  Account? get _account => ref.read(accountStateProvider).store.active;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final account = _account;
    if (account == null || !account.isUyou) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final client = ref.read(uyouSessionProvider).clientFor(account);
      final profile = await client.profile(
        account.uid.replaceFirst('uyou_', ''),
      );
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountStateProvider).store.active;
    if (account == null || !account.isUyou) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final profile = _profile;
    final vip = profile?.isVip ?? account.level == '会员';
    final total = profile?.totalBytes ?? 0;
    final used = profile?.usedBytes ?? 0;
    final ratio = total > 0 ? (used / total).clamp(0.0, 1.0) : null;

    return SegmentedList(
      children: [
        ListTile(
          leading: Icon(
            vip ? Icons.workspace_premium : Icons.cloud_outlined,
            color: vip ? const Color(0xFFE8B44B) : scheme.primary,
          ),
          title: Text(vip ? (profile?.vipLabel.isNotEmpty == true
              ? profile!.vipLabel
              : '优享会员') : '优享版 · 免费账号'),
          subtitle: Text(
            vip ? '会员空间与原有空间合并计算' : '开通会员后可享 10T 空间',
          ),
          trailing: _loading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  Icons.refresh,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
          onTap: () {
            setState(() => _loading = true);
            _load();
          },
        ),
        ListTile(
          leading: const Icon(Icons.pie_chart_outline),
          title: Row(
            children: [
              Expanded(child: Text('空间 ${profile?.usedText ?? '—'} / ${profile?.totalText ?? '—'}')),
              Text(
                ratio == null ? '' : '${(ratio * 100).toStringAsFixed(1)}%',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 4,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
          ),
        ),
        if (vip) ...[
          ListTile(
            leading: const Icon(Icons.upload_file_outlined),
            title: const Text('单文件上限'),
            subtitle: const Text('会员按账号等级放宽，超出会提示压缩'),
          ),
          ListTile(
            leading: const Icon(Icons.bolt_outlined),
            title: const Text('下载速度'),
            subtitle: const Text('会员通道，具体以服务端限速为准'),
          ),
        ],
      ],
    );
  }
}
