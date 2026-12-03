import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:video_compress/video_compress.dart';

import 'upload_formats.dart';

/// 上传前的体积治理。
///
/// 蓝奏云免费账号单个文件上限 100MB，而且不允许分片；所以超过上限时只能
/// 把「这一个文件」压小，绝不能拆成多个分片或压缩包分卷。
///
/// 规则：
///  - 图片：等比缩小 + JPEG 重编码，逐步降质直到低于上限；
///  - 视频：调用系统转码（iOS AVFoundation / Android MediaCodec）逐级降质；
///  - 其它文件：整份打包成单个 zip（deflate），仍超限则报错，不拆分。
class CompressedUpload {
  const CompressedUpload({
    required this.path,
    required this.name,
    required this.size,
    required this.compressed,
    this.note = '',
  });

  final String path;
  final String name;
  final int size;

  /// 是否真的做过压缩（false 表示原文件没超限，直接用）。
  final bool compressed;
  final String note;

  String get sizeText {
    final mb = size / (1024 * 1024);
    return mb >= 1
        ? '${mb.toStringAsFixed(1)} MB'
        : '${(size / 1024).round()} KB';
  }
}

class UploadTooLargeException implements Exception {
  UploadTooLargeException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UploadCompressor {
  UploadCompressor._();

  /// 蓝奏云普通账号的单文件上限。
  static const int limitBytes = 100 * 1024 * 1024;

  /// 优享版会员默认单文件上限：10GB，超过走分片上传，不再按 400MB 压缩。
  static const int memberLimitBytes = 10 * 1024 * 1024 * 1024;

  static const Set<String> _imageExt = {
    'jpg',
    'jpeg',
    'png',
    'bmp',
    'webp',
    'gif',
  };
  static const Set<String> _videoExt = {
    'mp4',
    'mov',
    'm4v',
    'avi',
    'mkv',
    '3gp',
    'flv',
    'wmv',
    'webm',
  };

  /// 把 [path] 处理成一个不超过 100MB 的单文件；没超限时原样返回。
  static Future<CompressedUpload> prepare(
    String path, {
    int limit = limitBytes,
    void Function(String status)? onStatus,
    bool autoZipUnsupported = false,
  }) async {
    final file = File(path);
    final size = await file.length();
    final name = p.basename(path);
    final supported = UyouUploadFormats.isSupported(name);
    if (size <= limit) {
      if (!autoZipUnsupported || supported) {
        return CompressedUpload(
          path: path,
          name: name,
          size: size,
          compressed: false,
        );
      }
      onStatus?.call('格式「${UyouUploadFormats.extension(name)}」未收录，正在打包…');
      final outDir = Directory(
        p.join(Directory.systemTemp.path, 'lancloud-compress'),
      );
      await outDir.create(recursive: true);
      final zipped = await _zipSingleFile(file, outDir, name);
      if (zipped != null) return zipped;
      return CompressedUpload(
        path: path,
        name: name,
        size: size,
        compressed: false,
      );
    }

    final ext = p.extension(name).replaceFirst('.', '').toLowerCase();
    final outDir = Directory(
      p.join(Directory.systemTemp.path, 'lancloud-compress'),
    );
    await outDir.create(recursive: true);

    if (_imageExt.contains(ext)) {
      onStatus?.call('正在压缩图片…');
      final result = await _compressImage(file, outDir, name, limit);
      if (result != null) return result;
    } else if (_videoExt.contains(ext)) {
      onStatus?.call('正在压缩视频…');
      final result = await _compressVideo(
        file,
        limit: limit,
        onStatus: onStatus,
      );
      if (result != null) return result;
    }

    onStatus?.call('正在打包压缩…');
    final zipped = await _zipSingleFile(file, outDir, name);
    if (zipped != null && zipped.size <= limit) return zipped;

    throw UploadTooLargeException('「$name」压缩后仍超过 100MB，蓝奏云免费账号无法上传（不分片）');
  }

  static Future<CompressedUpload?> _compressImage(
    File file,
    Directory outDir,
    String name,
    int limit,
  ) async {
    final bytes = await file.readAsBytes();
    var image = img.decodeImage(bytes);
    if (image == null) return null;

    final base = p.basenameWithoutExtension(name);
    // 先限制长边，避免超大照片解码/编码过慢
    if (image.width > 2560 || image.height > 2560) {
      image = img.copyResize(
        image,
        width: image.width >= image.height ? 2560 : null,
        height: image.height > image.width ? 2560 : null,
        interpolation: img.Interpolation.average,
      );
    }

    var quality = 88;
    var scale = 1.0;
    for (var attempt = 0; attempt < 8; attempt++) {
      final current = scale >= 1.0
          ? image
          : img.copyResize(
              image,
              width: (image.width * scale).round(),
              height: (image.height * scale).round(),
              interpolation: img.Interpolation.average,
            );
      final encoded = img.encodeJpg(current, quality: quality);
      if (encoded.length <= limit) {
        final target = File(p.join(outDir.path, '${base}_compressed.jpg'));
        await target.writeAsBytes(encoded);
        return CompressedUpload(
          path: target.path,
          name: p.basename(target.path),
          size: encoded.length,
          compressed: true,
          note: '图片已压缩：${(encoded.length / 1024 / 1024).toStringAsFixed(1)}MB',
        );
      }
      if (quality > 60) {
        quality -= 12;
      } else {
        scale *= 0.75;
        quality = 82;
      }
    }
    return null;
  }

  static const List<VideoQuality> _videoQualities = [
    VideoQuality.MediumQuality,
    VideoQuality.LowQuality,
    VideoQuality.Res640x480Quality,
  ];

  static Future<CompressedUpload?> _compressVideo(
    File file, {
    required int limit,
    void Function(String status)? onStatus,
  }) async {
    for (final quality in _videoQualities) {
      onStatus?.call('正在转码视频（${quality.name}）…');
      try {
        final info = await VideoCompress.compressVideo(
          file.path,
          quality: quality,
          deleteOrigin: false,
        );
        final outPath = info?.path;
        if (outPath == null) continue;
        final out = File(outPath);
        if (!await out.exists()) continue;
        final length = await out.length();
        if (length > 0 && length <= limit) {
          final target = File(
            p.join(
              Directory.systemTemp.path,
              'lancloud-compress',
              '${p.basenameWithoutExtension(file.path)}_compressed.mp4',
            ),
          );
          try {
            await target.parent.create(recursive: true);
            await out.copy(target.path);
          } catch (_) {
            return CompressedUpload(
              path: out.path,
              name: p.basename(out.path),
              size: length,
              compressed: true,
              note: '视频已转码压缩',
            );
          }
          return CompressedUpload(
            path: target.path,
            name: p.basename(target.path),
            size: length,
            compressed: true,
            note: '视频已转码压缩',
          );
        }
        try {
          await out.delete();
        } catch (_) {}
      } catch (_) {
        // 换更低档位再试
      }
    }
    return null;
  }

  /// 单个文件整份打包（不分卷、不分片）。
  static Future<CompressedUpload?> _zipSingleFile(
    File file,
    Directory outDir,
    String name,
  ) async {
    final targetPath = p.join(
      outDir.path,
      '${p.basenameWithoutExtension(name)}_compressed.zip',
    );
    try {
      final encoder = ZipFileEncoder();
      encoder.create(targetPath, level: ZipFileEncoder.gzip);
      await encoder.addFile(file, name);
      await encoder.close();
      final out = File(targetPath);
      final length = await out.length();
      if (length <= 0) return null;
      return CompressedUpload(
        path: targetPath,
        name: p.basename(targetPath),
        size: length,
        compressed: true,
        note: '已打包压缩为单个 zip',
      );
    } catch (_) {
      return null;
    }
  }
}
