import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'secure_storage.dart';

/// 账号所属的蓝奏云版本。
enum AccountKind {
  /// 普通版（lanzou.com / lanzoux.com 那一套）
  normal,

  /// 优享版（ilanzou.com）
  uyou,
}

class Account {
  Account({
    required this.uid,
    required this.cookie,
    this.nickname = '',
    this.level = '',
    this.kind = AccountKind.normal,
  });

  final String uid;

  /// 普通版是 Cookie，优享版是一段 JSON（token / uuid / userId / password）。
  String cookie;

  /// 普通版 / 优享版
  AccountKind kind;
  String nickname;

  /// 网页版个人中心截取到的用户等级（如「普」）；空串表示还没取到。
  String level;

  /// 蓝奏云上普通（免费）用户的等级文本。
  static const freeLevel = '普';

  /// 展示用等级：没取到 / 截取失败都按普通用户「普」处理。
  String get levelLabel => level.isEmpty ? freeLevel : level;

  /// 是否普通（免费）账号——等级未知时同样按「普」处理。
  bool get isFreeTier => levelLabel == freeLevel;

  bool get isUyou => kind == AccountKind.uyou;

  /// 列表 / 文件角标用的短标签。
  String get kindLabel => isUyou ? '优享' : '普通';

  Map<String, dynamic> toJson() => {
    'uid': uid,
    'cookie': cookie,
    'nickname': nickname,
    'level': level,
    'kind': kind.name,
  };

  factory Account.fromJson(Map<String, dynamic> j) => Account(
    uid: '${j['uid']}',
    cookie: '${j['cookie']}',
    nickname: '${j['nickname'] ?? ''}',
    level: '${j['level'] ?? ''}',
    kind: '${j['kind'] ?? ''}' == AccountKind.uyou.name
        ? AccountKind.uyou
        : AccountKind.normal,
  );
}

class AccountStore {
  /// [storage] 只用于测试注入内存实现，默认走系统安全存储。
  ///
  /// [namespace] 用于把不同客户端的凭据彻底隔离。iOS 上两个 App 如果
  /// 共用了同一套 Keychain（自签 / 同签名重签时常见），旧代码会把普通版
  /// 和优享版的账号写进同一个 `lancloud_accounts`，后登录的一方会改掉
  /// 另一方的 active uid，看起来就像互相挤下线。
  AccountStore([this._storage = lanCloudSecureStorage]) : namespace = null;

  /// 按客户端命名空间隔离账号，生产环境使用。
  factory AccountStore.namespaced(
    String namespace, [
    FlutterSecureStorage storage = lanCloudSecureStorage,
  ]) => AccountStore._(storage, namespace);

  AccountStore._(this._storage, this.namespace);

  /// 登录凭据放安全存储；测试里注入内存实现。
  final FlutterSecureStorage _storage;

  /// 账号凭据命名空间；null 兼容旧行为和测试。
  final String? namespace;

  String get _keyAccounts =>
      namespace == null ? 'lancloud_accounts' : 'lancloud_${namespace}_accounts';

  String get _keyActive => namespace == null
      ? 'lancloud_active_uid'
      : 'lancloud_${namespace}_active_uid';

  static const _legacyAccounts = 'lancloud_accounts';
  static const _legacyActive = 'lancloud_active_uid';

  List<Account> accounts = [];
  String? activeUid;

  Future<void> load() async {
    try {
      final raw = await _storage.read(key: _keyAccounts);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List;
        accounts = list
            .map((e) => Account.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
      }
      activeUid = await _storage.read(key: _keyActive);

      if (namespace == null) {
        // 双端合一：早先优享版把账号写在 lancloud_uyou_accounts 里，
        // 现在两边共用一份账号表，首次启动时把旧命名空间的账号并进来。
        final uyouRaw = await _storage.read(key: 'lancloud_uyou_accounts');
        if (uyouRaw != null && uyouRaw.isNotEmpty) {
          final List<dynamic> list = jsonDecode(uyouRaw) as List<dynamic>;
          final merged = list
              .map((e) => Account.fromJson((e as Map).cast<String, dynamic>()))
              .where((a) => byUid(a.uid) == null)
              .toList();
          if (merged.isNotEmpty) {
            accounts = <Account>[...accounts, ...merged];
            final uyouActive = await _storage.read(key: 'lancloud_uyou_active_uid');
            if (activeUid == null && uyouActive != null) {
              activeUid = uyouActive;
            }
            await _save();
          }
        }
      }

      if (namespace != null) {
        // 旧版本和普通版共用 lancloud_accounts / lancloud_active_uid。
        // 1. 第一次启用命名空间时，把旧键里的优享账号迁到新键；
        // 2. 旧键里只留普通账号，避免普通版启动后读到优享账号而显示退出；
        // 3. 如果旧 active uid 是优享账号，切回一个普通账号或清空。
        final legacy = await _storage.read(key: _legacyAccounts);
        if (legacy != null && legacy.isNotEmpty) {
          final list = jsonDecode(legacy) as List;
          final all = list
              .map((e) => Account.fromJson((e as Map).cast<String, dynamic>()))
              .toList();
          final uyou = all.where((a) => a.isUyou).toList();
          final normal = all.where((a) => !a.isUyou).toList();
          if (uyou.isNotEmpty) {
            if (raw == null && accounts.isEmpty) {
              accounts = uyou;
              activeUid = accounts.first.uid;
              await _save();
            }
            await _storage.write(
              key: _legacyAccounts,
              value: jsonEncode(normal.map((a) => a.toJson()).toList()),
            );
            final legacyActive = await _storage.read(key: _legacyActive);
            if (uyou.any((a) => a.uid == legacyActive)) {
              if (normal.isNotEmpty) {
                await _storage.write(
                  key: _legacyActive,
                  value: normal.first.uid,
                );
              } else {
                await _storage.delete(key: _legacyActive);
              }
            }
          }
        }
      }
    } catch (_) {
      accounts = [];
      activeUid = null;
    }
    if (accounts.isNotEmpty &&
        (activeUid == null || byUid(activeUid!) == null)) {
      activeUid = accounts.first.uid;
    }
    if (accounts.isEmpty) activeUid = null;
  }

  Account? byUid(String uid) {
    for (final a in accounts) {
      if (a.uid == uid) return a;
    }
    return null;
  }

  Account? get active => activeUid == null ? null : byUid(activeUid!);

  Future<void> upsert(Account account) async {
    final existing = byUid(account.uid);
    if (existing == null) {
      accounts.add(account);
    } else {
      existing.nickname = account.nickname.isEmpty
          ? existing.nickname
          : account.nickname;
      existing.level = account.level.isEmpty ? existing.level : account.level;
      // 重新登录同一个账号时，Cookie / 优享版令牌必须跟着更新，否则会一直
      // 用过期凭据。
      if (account.cookie.isNotEmpty) existing.cookie = account.cookie;
      existing.kind = account.kind;
    }
    activeUid = account.uid;
    await _save();
  }

  Future<void> setActive(String uid) async {
    activeUid = uid;
    await _save();
  }

  Future<void> setNickname(String uid, String nickname) async {
    final account = byUid(uid);
    if (account == null || account.nickname == nickname) return;
    account.nickname = nickname;
    await _save();
  }

  /// 记录网页版个人中心截取到的用户等级；空串（没取到）不覆盖已有值。
  Future<void> setLevel(String uid, String level) async {
    final account = byUid(uid);
    if (account == null || level.isEmpty || account.level == level) return;
    account.level = level;
    await _save();
  }

  Future<void> remove(String uid) async {
    accounts.removeWhere((a) => a.uid == uid);
    if (activeUid == uid) {
      activeUid = accounts.isEmpty ? null : accounts.first.uid;
    }
    await _save();
  }

  // ------------------------------------------------------------------ backup

  /// 备份用：默认不导出 Cookie（Cookie 等同于账号凭据）。
  List<Map<String, Object?>> exportAccounts({bool includeCookies = false}) => [
    for (final a in accounts)
      {
        'uid': a.uid,
        'nickname': a.nickname,
        'level': a.level,
        if (includeCookies) 'cookie': a.cookie,
      },
  ];

  /// 恢复账号：按 uid 合并，本地账号不会被删除。
  ///
  /// Cookie 只做"补空"：本机已有登录态（Cookie 非空）时保留本机的不动，
  /// 避免拿旧备份把当前可能已刷新的会话换掉；本机没有的账号只有在备份带了
  /// Cookie 时才会新增（否则没有凭据，加了也登录不了）。
  /// 返回受影响的账号数量。
  Future<int> importAccounts(
    List<dynamic> raw, {
    String? activeSnapshot,
  }) async {
    var changed = 0;
    for (final entry in raw) {
      if (entry is! Map) continue;
      final uid = '${entry['uid'] ?? ''}';
      if (uid.isEmpty) continue;
      final nickname = '${entry['nickname'] ?? ''}';
      final level = '${entry['level'] ?? ''}';
      final cookie = entry['cookie'] == null ? '' : '${entry['cookie']}';
      final existing = byUid(uid);
      if (existing == null) {
        if (cookie.isEmpty) continue;
        accounts.add(
          Account(uid: uid, cookie: cookie, nickname: nickname, level: level),
        );
        changed += 1;
        continue;
      }
      if (nickname.isNotEmpty && nickname != existing.nickname) {
        existing.nickname = nickname;
        changed += 1;
      }
      if (level.isNotEmpty && level != existing.level) {
        existing.level = level;
        changed += 1;
      }
      if (cookie.isNotEmpty && existing.cookie.isEmpty) {
        existing.cookie = cookie;
        changed += 1;
      }
    }
    if (activeSnapshot != null &&
        activeSnapshot.isNotEmpty &&
        byUid(activeSnapshot) != null &&
        activeUid != activeSnapshot) {
      activeUid = activeSnapshot;
      changed += 1;
    }
    if (changed > 0) await _save();
    return changed;
  }

  Future<void> _save() async {
    await _storage.write(
      key: _keyAccounts,
      value: jsonEncode(accounts.map((a) => a.toJson()).toList()),
    );
    if (activeUid == null) {
      await _storage.delete(key: _keyActive);
    } else {
      await _storage.write(key: _keyActive, value: activeUid);
    }
  }
}
