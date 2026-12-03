import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

import 'platform_support.dart';

/// 相册里可选的媒体类型。
enum MediaKind { image, video }

/// 选中的一个媒体文件（已落在本地临时目录，可直接进上传队列）。
class PickedMedia {
  const PickedMedia({required this.path, required this.name});

  final String path;
  final String name;
}

/// 从系统相册选取照片 / 视频，返回可直接上传的本地文件。
///
/// iOS 走 Runner 里的 `lancloud/file_picker#pickMedia`：原生用 PHPicker 多选，
/// 照片统一转成 JPG、视频统一转成 MP4。蓝奏云的上传白名单只认这两类扩展名，
/// 相册里的 HEIC / MOV 原样上传会被服务端挡掉，所以必须先归一格式。
///
/// Android 与桌面端走 file_picker 的系统选择器，返回原文件。
class MediaPicker {
  MediaPicker._();

  static const _channel = MethodChannel('lancloud/file_picker');

  static Future<List<PickedMedia>> pick(MediaKind kind) async {
    if (!PlatformSupport.isIOS) {
      // file_picker 13 起 pickFiles 默认就是多选（单选用 pickFile）。
      final picked = await FilePicker.pickFiles(
        type: kind == MediaKind.image ? FileType.image : FileType.video,
      );
      return [
        for (final file in picked)
          if (file.path != null && file.path!.isNotEmpty)
            PickedMedia(path: file.path!, name: file.name),
      ];
    }
    // 原生侧可能因为上一次相册没关干净而迟迟不回结果；这里加一个兜底
    // 超时，保证调用方（以及「选完再点一次」的按钮）永远不会被卡死。
    final result = await _channel
        .invokeListMethod<Object?>('pickMedia', {
          'type': kind == MediaKind.image ? 'image' : 'video',
          'multiple': true,
        })
        .timeout(
          const Duration(minutes: 5),
          onTimeout: () => const <Object?>[],
        );
    if (result == null) return const [];
    final picked = <PickedMedia>[];
    for (final item in result) {
      if (item is! Map) continue;
      final path = '${item['path'] ?? ''}';
      if (path.isEmpty) continue;
      final name = '${item['name'] ?? ''}';
      picked.add(
        PickedMedia(
          path: path,
          name: name.isEmpty ? path.split('/').last : name,
        ),
      );
    }
    return picked;
  }
}
