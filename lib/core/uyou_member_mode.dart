import 'package:shared_preferences/shared_preferences.dart';

/// 优享版会员模式的本地开关。
///
/// 优享版（ilanzou）会员：10T 存储空间、单文件 10GB（分片直传）、批量下载/在线预览/
/// 回收站。接口里没有稳定的会员字段可读，所以这里给一个显式开关：默认按
/// 优享会员处理（本机构建就是给已开通优享会员的账号用的），也可以在「我的」
/// 里退回免费账号的 10GB / 100MB 保守模式。
class UyouMemberMode {
  UyouMemberMode._();

  static const _key = 'uyou.member_mode.v1';
  static const int freeLimit = 100 * 1024 * 1024;
  static const int memberLimit = 10 * 1024 * 1024 * 1024;
  static const int freeSpace = 10 * 1024 * 1024 * 1024;
  static const int memberSpace = 10 * 1024 * 1024 * 1024 * 1024;

  static bool _enabled = true;
  static bool get enabled => _enabled;
  static int get uploadLimit => _enabled ? memberLimit : freeLimit;
  static int get spaceTotal => _enabled ? memberSpace : freeSpace;
  static String get limitText => _enabled ? '10GB' : '100MB';
  static String get spaceText => _enabled ? '10T' : '10GB';

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_key) ?? true;
    } catch (_) {
      _enabled = true;
    }
  }

  static Future<void> setEnabled(bool value) async {
    _enabled = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {}
  }
}
