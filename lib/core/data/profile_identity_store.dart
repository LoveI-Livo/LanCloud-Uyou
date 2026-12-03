import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 「我的」页账号卡片上可自定义的展示身份（昵称 / 头像）。
///
/// 只改本机显示，不写入蓝奏云账号，也不影响登录态：清空后立刻回到账号原名。
@immutable
class ProfileIdentityData {
  const ProfileIdentityData({this.nickname = '', this.avatarPath = ''});

  /// 自定义昵称；空串表示沿用账号昵称。
  final String nickname;

  /// 自定义头像的本地文件路径；空串表示沿用账号首字母。
  final String avatarPath;

  bool get hasNickname => nickname.trim().isNotEmpty;
  bool get hasAvatar => avatarPath.isNotEmpty;

  ProfileIdentityData copyWith({String? nickname, String? avatarPath}) =>
      ProfileIdentityData(
        nickname: nickname ?? this.nickname,
        avatarPath: avatarPath ?? this.avatarPath,
      );
}

/// 自定义昵称 / 头像的读写（SharedPreferences + 应用支持目录）。
class ProfileIdentity extends Notifier<ProfileIdentityData> {
  static const _keyNickname = 'profile_custom_nickname';
  static const _keyAvatar = 'profile_custom_avatar';

  @override
  ProfileIdentityData build() {
    // 首帧先用默认值渲染，读到持久化内容后再刷新一次。
    _restore();
    return const ProfileIdentityData();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final nickname = prefs.getString(_keyNickname) ?? '';
      final avatar = prefs.getString(_keyAvatar) ?? '';
      // 文件被系统清掉时不要留一个坏路径（会显示成空白头像）。
      final exists = avatar.isNotEmpty && File(avatar).existsSync();
      final next = ProfileIdentityData(
        nickname: nickname,
        avatarPath: exists ? avatar : '',
      );
      if (next.nickname != state.nickname ||
          next.avatarPath != state.avatarPath) {
        state = next;
      }
    } catch (_) {
      // 读不到就保持默认值，不影响启动。
    }
  }

  /// 设置自定义昵称；传空串（或全空白）等于恢复账号原名。
  Future<void> setNickname(String value) async {
    final text = value.trim();
    if (text == state.nickname) return;
    state = state.copyWith(nickname: text);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (text.isEmpty) {
        await prefs.remove(_keyNickname);
      } else {
        await prefs.setString(_keyNickname, text);
      }
    } catch (_) {
      // 持久化失败只影响下次启动，本次仍然生效。
    }
  }

  /// 把用户选中的图片复制到应用私有目录并设为头像。
  ///
  /// 文件名带毫秒时间戳：路径每次都不同，Flutter 的图片缓存不会拿旧图糊在新
  /// 头像上（同一路径改内容时最常见的「换了没反应」）。
  Future<void> setAvatarFromFile(String sourcePath) async {
    final source = File(sourcePath);
    if (!await source.exists()) return;
    final dir = Directory(
      p.join((await getApplicationSupportDirectory()).path, 'profile'),
    );
    await dir.create(recursive: true);
    final ext = p.extension(sourcePath).toLowerCase();
    final suffix = (ext.isEmpty || ext.length > 5) ? '.jpg' : ext;
    final target = File(
      p.join(dir.path, 'avatar_${DateTime.now().millisecondsSinceEpoch}$suffix'),
    );
    await source.copy(target.path);
    // 只留最新的一张，别让私有目录越攒越大。
    for (final entity in dir.listSync()) {
      if (entity is File && entity.path != target.path) {
        try {
          await entity.delete();
        } catch (_) {
          // 删不掉就算了，不影响当前头像。
        }
      }
    }
    state = state.copyWith(avatarPath: target.path);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyAvatar, target.path);
    } catch (_) {
      // 同上：持久化失败不影响本次显示。
    }
  }

  /// 清除自定义头像，回到账号首字母。
  Future<void> clearAvatar() async {
    final old = state.avatarPath;
    state = state.copyWith(avatarPath: '');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyAvatar);
    } catch (_) {
      // 忽略
    }
    if (old.isNotEmpty) {
      try {
        final file = File(old);
        if (await file.exists()) await file.delete();
      } catch (_) {
        // 忽略
      }
    }
  }

  /// 昵称与头像一起恢复默认。
  Future<void> reset() async {
    await setNickname('');
    await clearAvatar();
  }
}

/// 自定义身份状态；固定常驻，不使用 `autoDispose`。
final profileIdentityProvider =
    NotifierProvider<ProfileIdentity, ProfileIdentityData>(ProfileIdentity.new);

/// 账号卡片上最终展示的昵称：自定义优先，没设就用账号昵称。
String displayNickname({
  required String custom,
  required String accountNickname,
  required String uid,
  required String notLoggedIn,
  required String fallbackLabel,
}) {
  final customText = custom.trim();
  if (customText.isNotEmpty) return customText;
  if (accountNickname.isNotEmpty) return accountNickname;
  return uid.isEmpty ? notLoggedIn : fallbackLabel;
}
