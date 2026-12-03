import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

import 'platform_support.dart';

/// 通过原生 ACTION_GET_CONTENT 选择器选取文件（含云盘提供器），
/// 选中内容会被复制到应用缓存并返回本地路径。
///
/// 桌面端没有这条原生通道：换成 file_picker 的系统选择器，
/// 返回的本来就是本地路径，不需要再复制。
class ProviderFilePicker {
  ProviderFilePicker._();

  static const _channel = MethodChannel('lancloud/file_picker');

  static Future<List<String>> pickFiles() async {
    // 桌面端与 iOS 都没有 lancloud/file_picker 通道：走 file_picker 插件。
    if (PlatformSupport.usesPluginPickers) {
      final picked = await FilePicker.pickFiles();
      return [
        for (final file in picked)
          if (file.path != null && file.path!.isNotEmpty) file.path!,
      ];
    }
    final result =
        await _channel.invokeMethod<List<dynamic>>('pickFiles') ?? const [];
    return [for (final path in result) '$path'];
  }

  /// 调系统相机拍一张照片，返回本地路径；用户取消时返回 null；
  /// 设备没有可用相机时抛 `PlatformException(code: 'no_camera')`，
  /// 相机权限被拒绝时抛 `PlatformException(code: 'camera_denied')`。
  ///
  /// Android 走 ACTION_IMAGE_CAPTURE（系统相机 App，全程无需应用自己申请
  /// 权限）；iOS 没有这条原生通道，由 Runner 的 AppDelegate 提供同一套
  /// MethodChannel 实现（系统相机控制器 + NSCameraUsageDescription）。
  static Future<String?> takePhoto() async {
    // 桌面端没有相机入口（界面也不会给出这个选项）
    if (PlatformSupport.isDesktop) {
      throw PlatformException(code: 'no_camera');
    }
    // iOS 与 Android 都走通道；iOS 的通道名同为 lancloud/file_picker。
    final result = await _channel.invokeMethod<List<dynamic>>('takePhoto');
    if (result == null || result.isEmpty) return null;
    return '${result.first}';
  }
}
