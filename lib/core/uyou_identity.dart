import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 用户自定义的昵称 / 头像（按优享账号 uid 分开存）。
class UyouIdentity {
  const UyouIdentity({
    this.uid = '',
    this.name = '',
    this.avatarPath = '',
  });

  final String uid;
  final String name;
  final String avatarPath;

  bool get hasAvatar => avatarPath.isNotEmpty && File(avatarPath).existsSync();

  UyouIdentity copyWith({String? uid, String? name, String? avatarPath}) =>
      UyouIdentity(
        uid: uid ?? this.uid,
        name: name ?? this.name,
        avatarPath: avatarPath ?? this.avatarPath,
      );
}

/// 全局身份存储：首页和「我的」同时监听，改完立刻同步。
class UyouIdentityStore {
  UyouIdentityStore._();

  static final ValueNotifier<UyouIdentity> notifier =
      ValueNotifier<UyouIdentity>(const UyouIdentity());
  static String _loadedUid = '';

  static String _nameKey(String uid) => 'uyou.identity.$uid.name';
  static String _avatarKey(String uid) => 'uyou.identity.$uid.avatar';

  static Future<void> load(String uid) async {
    if (uid.isEmpty) return;
    if (_loadedUid == uid && notifier.value.uid == uid) return;
    _loadedUid = uid;
    final prefs = await SharedPreferences.getInstance();
    notifier.value = UyouIdentity(
      uid: uid,
      name: prefs.getString(_nameKey(uid)) ?? '',
      avatarPath: prefs.getString(_avatarKey(uid)) ?? '',
    );
  }

  static Future<void> setName(String uid, String name) async {
    final prefs = await SharedPreferences.getInstance();
    final clean = name.trim();
    if (clean.isEmpty) {
      await prefs.remove(_nameKey(uid));
    } else {
      await prefs.setString(_nameKey(uid), clean);
    }
    notifier.value = notifier.value.copyWith(uid: uid, name: clean);
  }

  static Future<void> setAvatar(String uid, String sourcePath) async {
    final dir = await getApplicationSupportDirectory();
    final avatarDir = Directory(p.join(dir.path, 'uyou_avatars'));
    if (!avatarDir.existsSync()) {
      await avatarDir.create(recursive: true);
    }
    final ext = p.extension(sourcePath).isEmpty
        ? '.jpg'
        : p.extension(sourcePath).toLowerCase();
    final target = File(
      p.join(
        avatarDir.path,
        '${uid.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_')}_'
        '${DateTime.now().millisecondsSinceEpoch}$ext',
      ),
    );
    await File(sourcePath).copy(target.path);

    final prefs = await SharedPreferences.getInstance();
    final old = prefs.getString(_avatarKey(uid)) ?? '';
    if (old.isNotEmpty && old != target.path) {
      try {
        final oldFile = File(old);
        if (oldFile.existsSync()) await oldFile.delete();
      } catch (_) {}
    }
    await prefs.setString(_avatarKey(uid), target.path);
    notifier.value = notifier.value.copyWith(
      uid: uid,
      avatarPath: target.path,
    );
  }
}
