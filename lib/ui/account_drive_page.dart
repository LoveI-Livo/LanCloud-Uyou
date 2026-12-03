import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/account_state.dart';
import 'drive_page.dart';
import 'uyou_drive_page.dart';

/// 网盘页按当前账号的版本分流：
/// 普通版走原来的 [DrivePage]（Cookie + 网页接口），
/// 优享版走 [UyouDrivePage]（ilanzou app 接口）。
class AccountDrivePage extends ConsumerWidget {
  const AccountDrivePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(accountStateProvider);
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final account = state.store.active;
        if (account != null && account.isUyou) {
          return UyouDrivePage(key: ValueKey('uyou-${account.uid}'));
        }
        return const DrivePage();
      },
    );
  }
}
