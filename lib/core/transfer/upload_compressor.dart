import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 压缩后的上传文件：路径、最终文件名和大小。
class CompressedUpload {
  const CompressedUpload({
    required this.path,
    required this.name,
    required this.size,
  });

  final String path;
  final String name;
  final int size;
}

/// 上传前把超限文件压到单文件上限以内。
///
/// 蓝奏云免费账号单个文件只认 100MB，超过直接上传会被服务端拒掉。这里的
/// 规则是「一条文件压成一条」：
/// * 视频走原生 AVAssetExportSession，按预设逐级降清晰度，直到小于上限；
/// * 图片用纯 Dart 解码后逐级降分辨率、降 JPEG 质量；
/// * 其它文件单独打成一个 zip（Deflate 最高压缩级别）。
///
/// 全程只产出一个文件，不切片、不拆包、不把多个文件混在一个压缩包里。
/// 压不下去时返回 null，由调用方给出「无法压缩到限制以内」的明确提示。
class UploadCompressor {
  UploadCompressor._();

  /// 硬上限：无论账号限制多少，超过 100MB 一律先压到 100MB 以下。
  static const int hardLimitBytes = 100 * 1024 * 1024;

  /// 留一点余量，避免压到 99.99MB 被服务端按四舍五入挡回来。
  static const int _safetyBytes = 2 * 1024 * 1024;

  static const MethodChannel _channel = MethodChannel(
    'lancloud/file_picker',
  );

  static const Set<String> _videoExtensions = {
    'mp4',
    'mov',
    'm4v',
    'avi',
    'mkv',
    'wmv',
    'flv',
    'webm',
    '3gp',
    'mpg',
    'mpeg',
    'ts',
    'm2ts',
  };

  static const Set<String> _imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'heic',
    'heif',
    'webp',
    'bmp',
    'tif',
    'tiff',
  };

  /// 把 [source] 压到 [limitBytes] 以内；已经够小就原样返回。
  ///
  /// 返回 null 表示这个文件压不到限制以内。
  static Future<CompressedUpload?> compress({
    required File source,
    required String name,
    required int limitBytes,
  }) async {
    final int size;
    try {
      size = await source.length();
    } catch (_) {
      return null;
    }
    final int limit = math.min(limitBytes, hardLimitBytes);
    if (size < limit) {
      return CompressedUpload(path: source.path, name: name, size: size);
    }
    final int target = math.max(limit - _safetyBytes, 1 * 1024 * 1024);
    final String ext = p.extension(name).replaceFirst('.', '').toLowerCase();

    final Directory dir = await _workDirectory();
    final String baseName = p.basenameWithoutExtension(name).isEmpty
        ? 'file'
        : p.basenameWithoutExtension(name);

    if (_videoExtensions.contains(ext)) {
      final result = await _compressVideo(source, target, dir, baseName);
      if (result != null && await result.length() < limit) {
        return CompressedUpload(
          path: result.path,
          name: '$baseName.mp4',
          size: await result.length(),
        );
      }
      // 视频压不动时退一步打 zip：多数视频已经压过，基本没收益，但比直接
      // 放弃强；仍然超限就由下面的逻辑判失败。
    } else if (_imageExtensions.contains(ext)) {
      final result = await _compressImage(source, target, dir, baseName);
      if (result != null && await result.length() < limit) {
        return CompressedUpload(
          path: result.path,
          name: '$baseName.jpg',
          size: await result.length(),
        );
      }
    }

    final File? zipped = await _zipSingle(source, name, dir, baseName);
    if (zipped != null && await zipped.length() < limit) {
      return CompressedUpload(
        path: zipped.path,
        name: '$baseName.zip',
        size: await zipped.length(),
      );
    }
    return null;
  }

  static Future<Directory> _workDirectory() async {
    final Directory base = await getTemporaryDirectory();
    final Directory dir = Directory(p.join(base.path, 'lancloud-compress'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static String _stamp() => DateTime.now().microsecondsSinceEpoch.toString();

  /// 视频：原生逐级降预设，取第一个小于目标的产物。
  static Future<File?> _compressVideo(
    File source,
    int target,
    Directory dir,
    String baseName,
  ) async {
    final String output = p.join(dir.path, '${baseName}-${_stamp()}.mp4');
    try {
      final Map<String, Object?>? result = await _channel
          .invokeMapMethod<String, Object?>('compressVideo', <String, Object?>{
            'path': source.path,
            'targetBytes': target,
            'outputPath': output,
          });
      final String path = '${result?['path'] ?? ''}';
      if (path.isEmpty) return null;
      final File file = File(path);
      return await file.exists() ? file : null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 图片：解码后按 0.75 倍逐级缩，同时降 JPEG 质量。
  static Future<File?> _compressImage(
    File source,
    int target,
    Directory dir,
    String baseName,
  ) async {
    try {
      final img.Image? decoded = img.decodeImage(await source.readAsBytes());
      if (decoded == null) return null;
      double scale = 1.0;
      int quality = 90;
      for (int attempt = 0; attempt < 8; attempt += 1) {
        final img.Image working = scale >= 1.0
            ? decoded
            : img.copyResize(
                decoded,
                width: math.max((decoded.width * scale).round(), 1),
                height: math.max((decoded.height * scale).round(), 1),
                interpolation: img.Interpolation.average,
              );
        final Uint8List bytes = img.encodeJpg(working, quality: quality);
        if (bytes.length < target) {
          final File file = File(
            p.join(dir.path, '${baseName}-${_stamp()}.jpg'),
          );
          await file.writeAsBytes(bytes, flush: true);
          return file;
        }
        if (quality > 60) {
          quality -= 10;
        } else {
          scale *= 0.75;
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 其它文件：单独打成一个 zip，Deflate 最高级别。
  static Future<File?> _zipSingle(
    File source,
    String name,
    Directory dir,
    String baseName,
  ) async {
    final String zipPath = p.join(dir.path, '$baseName-${_stamp()}.zip');
    try {
      final File zipFile = File(zipPath);
      if (await zipFile.exists()) await zipFile.delete();
      final ZipFileEncoder encoder = ZipFileEncoder();
      encoder.create(zipPath, level: 9);
      await encoder.addFile(source, p.basename(name), 9);
      await encoder.close();
      return zipFile.existsSync() ? zipFile : null;
    } catch (_) {
      return null;
    }
  }
}
