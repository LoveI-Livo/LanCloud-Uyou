import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'uyou_size_format.dart';

/// 优享版本地缓存：上传压缩临时文件、下载中转文件、WebView / 图片缓存等。
///
/// 只清缓存目录，不动账号、登录状态、昵称头像、会员模式、设置和已经保存到
/// 系统目录的文件。
class UyouCacheManager {
  UyouCacheManager._();

  static Future<List<Directory>> _dirs() async {
    final paths = <String>{};
    final dirs = <Directory>[];
    void add(Directory dir) {
      if (paths.add(dir.path)) dirs.add(dir);
    }

    final tmp = Directory.systemTemp;
    add(Directory(p.join(tmp.path, 'lancloud-uyou')));
    add(Directory(p.join(tmp.path, 'lancloud-compress')));
    try {
      add(await getTemporaryDirectory());
    } catch (_) {}
    try {
      add(await getApplicationCacheDirectory());
    } catch (_) {}
    return dirs;
  }

  static Future<int> sizeBytes() async {
    var total = 0;
    for (final dir in await _dirs()) {
      if (!await dir.exists()) continue;
      try {
        await for (final entity in dir.list(recursive: true, followLinks: false)) {
          if (entity is File) {
            try {
              total += await entity.length();
            } catch (_) {}
          }
        }
      } catch (_) {}
    }
    return total;
  }

  static String sizeText(int bytes) => UyouSizeFormat.text(bytes);

  /// 清理全部缓存，保留账号与设置。
  static Future<int> clear() async {
    final before = await sizeBytes();
    for (final dir in await _dirs()) {
      if (!await dir.exists()) continue;
      try {
        await for (final entity in dir.list(followLinks: false)) {
          try {
            await entity.delete(recursive: true);
          } catch (_) {}
        }
      } catch (_) {}
    }
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    return before;
  }
}
