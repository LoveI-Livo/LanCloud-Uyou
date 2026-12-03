import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/account_store.dart';
import 'ilanzou_client.dart';

/// 优享版账号凭据：存在 Account.cookie 里的 JSON。
///
/// 优享版令牌会过期，过期后要用账号密码重新登录，所以密码也一起放进
/// 系统安全存储（和普通版 Cookie 同一份 AccountStore）。
class UyouCredentials {
  const UyouCredentials({
    required this.token,
    required this.uuid,
    required this.userId,
    required this.account,
    required this.password,
  });

  final String token;
  final String uuid;
  final String userId;
  final String account;
  final String password;

  String encode() => jsonEncode({
    'token': token,
    'uuid': uuid,
    'userId': userId,
    'account': account,
    'password': password,
  });

  static UyouCredentials? decode(String raw) {
    try {
      final map = (jsonDecode(raw) as Map).cast<String, dynamic>();
      final token = '${map['token'] ?? ''}';
      if (token.isEmpty) return null;
      return UyouCredentials(
        token: token,
        uuid: '${map['uuid'] ?? ''}',
        userId: '${map['userId'] ?? ''}',
        account: '${map['account'] ?? ''}',
        password: '${map['password'] ?? ''}',
      );
    } catch (_) {
      return null;
    }
  }
}

/// 优享版客户端缓存：按 uid 复用同一个 [IlanzouClient]。
class UyouSession {
  final Map<String, IlanzouClient> _clients = {};

  IlanzouClient clientFor(Account account) {
    final cached = _clients[account.uid];
    if (cached != null) return cached;
    final cred = UyouCredentials.decode(account.cookie);
    if (cred == null) {
      throw IlanzouException('优享版账号信息损坏，请重新登录');
    }
    final client = IlanzouClient(
      token: cred.token,
      uuid: cred.uuid,
      userId: cred.userId,
    )..accountName = cred.account;
    _clients[account.uid] = client;
    return client;
  }

  void put(String uid, IlanzouClient client) => _clients[uid] = client;

  void remove(String uid) => _clients.remove(uid);

  void clear() => _clients.clear();
}

final uyouSessionProvider = Provider<UyouSession>((ref) => UyouSession());
