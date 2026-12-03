import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'platform_support.dart';
import 'shared_downloads_gateway.dart';

/// 默认下载目录的解析能力。
abstract interface class DownloadPathService {
  Future<String> defaultDownloadDirPath();
}

/// 生产实现：Android 优先公共 Downloads，iOS 用应用文档目录，
/// 桌面端用系统下载目录。
///
/// iOS 上没有「外部存储」这回事：`getExternalStorageDirectory()` 在 iOS 上
/// 会直接抛 UnsupportedError。以前这里不区分平台，一调就把整条下载链路
/// 打断（下载按钮点了没反应 / 报错）。现在每个平台只调自己确实支持的接口，
/// 并且逐级兜底，任何一级失败都还能退到文档目录。
class PlatformDownloadPathService implements DownloadPathService {
  const PlatformDownloadPathService({required this.sharedDownloads});

  final SharedDownloadsGateway sharedDownloads;

  @override
  Future<String> defaultDownloadDirPath() async {
    if (PlatformSupport.isAndroid) {
      final shared = await sharedDownloads.defaultDirectoryPath();
      if (shared != null && shared.isNotEmpty) return shared;
      final external =
          await _tryDirectory(getExternalStorageDirectory) ??
          await _tryDirectory(getApplicationDocumentsDirectory) ??
          Directory.systemTemp;
      return p.join(external.path, 'LanCloud');
    }
    if (PlatformSupport.isIOS) {
      // 文档目录在「文件」App 里可见（Info.plist 已开 UIFileSharingEnabled），
      // 用户下载完能直接在系统「文件」里找到。
      final docs =
          await _tryDirectory(getApplicationDocumentsDirectory) ??
          await _tryDirectory(getApplicationSupportDirectory) ??
          Directory.systemTemp;
      return p.join(docs.path, 'LanCloud');
    }
    final base =
        await _tryDirectory(getDownloadsDirectory) ??
        await _tryDirectory(getApplicationDocumentsDirectory) ??
        Directory.systemTemp;
    return p.join(base.path, 'LanCloud');
  }

  /// 取目录，取不到（该平台不支持 / 权限缺失）时返回 null 交给下一级兜底。
  static Future<Directory?> _tryDirectory(
    Future<Directory?> Function() read,
  ) async {
    try {
      return await read();
    } catch (_) {
      return null;
    }
  }
}

/// 应用级默认目录解析服务；无状态且常驻。
final downloadPathServiceProvider = Provider<DownloadPathService>(
  (ref) => PlatformDownloadPathService(
    sharedDownloads: ref.watch(sharedDownloadsGatewayProvider),
  ),
);
