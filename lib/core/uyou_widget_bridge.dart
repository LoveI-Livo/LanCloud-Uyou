import 'dart:io';

import 'package:flutter/services.dart';

import 'uyou_transfer_manager.dart';

/// 桌面小组件的 Dart 侧桥：把容量和当前传输任务推给 Android 原生。
///
/// 只做「一次调用、失败就静默」——小组件不是核心功能，用户没添加组件、
/// 或者跑在 iOS 上时不应该影响任何页面。
class UyouWidgetBridge {
  UyouWidgetBridge._();

  static const MethodChannel _channel = MethodChannel('lancloud/uyou_widget');

  static String _lastSignature = '';

  /// 推送一次小组件数据；[storageText] 形如 `10.01T / 10.01T`。
  static Future<void> sync({
    required String storageText,
    required double usedRatio,
  }) async {
    if (!Platform.isAndroid) return;
    final active = UyouTransferManager.instance.tasks
        .where((t) => t.isActive)
        .toList();
    final task = active.isEmpty ? null : active.first;

    // 进度每秒都在变，签名里只放整数百分比，避免无意义的跨线程调用。
    final signature = [
      storageText,
      (usedRatio * 1000).round(),
      task?.id ?? '',
      task == null ? -1 : (task.progress * 100).round(),
      task?.state.name ?? '',
    ].join('|');
    if (signature == _lastSignature) return;
    _lastSignature = signature;

    try {
      await _channel.invokeMethod<void>('update', {
        'storageText': storageText,
        'usedRatio': usedRatio.clamp(0.0, 1.0),
        'transferTitle': task?.name ?? '',
        'transferSub': task == null
            ? ''
            : '${task.statusText} · ${task.sizeText}'.trim(),
        'hasTransfer': task != null,
      });
      if (task == null) {
        // iOS：没有任务时收掉锁屏 / 灵动岛上的实时活动。
        await _channel.invokeMethod<void>('liveEnd');
      } else {
        await _channel.invokeMethod<void>('liveUpdate', {
          'transferTitle': task.name,
          'transferSub': '${task.statusText} · ${task.sizeText}'.trim(),
          'usedRatio': task.progress,
          'isUpload': task.kind == UyouTransferKind.upload,
        });
      }
    } catch (_) {
      // 老版本原生侧没有这个通道，或者当前平台不支持：忽略。
    }
  }

  /// 退出登录 / 清空账号时把组件恢复成空态。
  static Future<void> clear() async {
    if (!Platform.isAndroid) return;
    _lastSignature = '';
    try {
      await _channel.invokeMethod<void>('clear');
    } catch (_) {}
  }
}
