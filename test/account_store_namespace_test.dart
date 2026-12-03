import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lancloud/core/data/account_store.dart';

class _MemoryStorage extends FlutterSecureStorage {
  const _MemoryStorage(this.data);
  final Map<String, String> data;

  @override
  Future<String?> read({required String key, AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions}) async => data[key];

  @override
  Future<void> write({required String key, required String? value, AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions}) async {
    if (value == null) {
      data.remove(key);
    } else {
      data[key] = value;
    }
  }

  @override
  Future<void> delete({required String key, AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions}) async {
    data.remove(key);
  }
}

void main() {
  test('优享账号迁移到独立命名空间，旧键只留普通账号', () async {
    final data = <String, String>{
      'lancloud_accounts': '[{"uid":"normal-1","cookie":"n","kind":"normal"},{"uid":"uyou-1","cookie":"u","kind":"uyou"}]',
      'lancloud_active_uid': 'uyou-1',
    };
    final store = AccountStore.namespaced('uyou', _MemoryStorage(data));
    await store.load();
    expect(store.accounts.map((a) => a.uid), ['uyou-1']);
    expect(store.activeUid, 'uyou-1');
    expect(data['lancloud_uyou_active_uid'], 'uyou-1');
    expect(data['lancloud_accounts'], '[{"uid":"normal-1","cookie":"n","nickname":"","level":"","kind":"normal"}]');
    expect(data['lancloud_active_uid'], 'normal-1');
  });
}
