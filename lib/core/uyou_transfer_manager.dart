import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import 'api/ilanzou_client.dart';
import 'api/models.dart';
import 'system_file_saver.dart';
import 'transfer/upload_compressor.dart';
import 'uyou_member_mode.dart';
import 'uyou_preferences.dart';
import 'uyou_size_format.dart';
import 'uyou_transfer.dart';

enum UyouTransferKind { upload, download }

enum UyouTransferState { queued, running, paused, done, failed, canceled }

class UyouTransferTask {
  UyouTransferTask({
    required this.id,
    required this.kind,
    required this.name,
    required this.client,
    this.localPath,
    this.folderId,
    this.remoteFile,
  });

  final String id;
  final UyouTransferKind kind;
  final IlanzouClient client;
  String name;
  final String? localPath;
  final String? folderId;
  final LzFile? remoteFile;

  UyouTransferState state = UyouTransferState.queued;
  int sent = 0;
  int total = 0;
  String? error;
  CancelToken? _cancel;
  DateTime? startedAt;

  bool get isActive =>
      state == UyouTransferState.queued || state == UyouTransferState.running;

  double get progress => total > 0 ? (sent / total).clamp(0.0, 1.0) : 0;

  String get sizeText {
    if (total <= 0) return '';
    final percent = (progress * 100).toStringAsFixed(0);
    return '${UyouTransferManager.sizeText(sent)} / '
        '${UyouTransferManager.sizeText(total)} · $percent%';
  }

  String get statusText => switch (state) {
    UyouTransferState.queued => '等待中',
    UyouTransferState.running => kind == UyouTransferKind.upload
        ? '上传中'
        : '下载中',
    UyouTransferState.paused => '已暂停',
    UyouTransferState.done => '已完成',
    UyouTransferState.failed => '失败：${error ?? '未知错误'}',
    UyouTransferState.canceled => '已取消',
  };
}

/// 优享版上传 / 下载任务队列。界面只通过这个单例读写进度，
/// 这样首页、文件页、我的页和传输页看到的都是同一份状态。
class UyouTransferManager extends ChangeNotifier with WidgetsBindingObserver {
  UyouTransferManager._();

  static final UyouTransferManager instance = UyouTransferManager._();

  Timer? _profilePulse;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _startProfilePulse();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) {
      _profilePulse?.cancel();
      _profilePulse = null;
      WidgetsBinding.instance.removeObserver(this);
    }
  }

  /// 会员真实空间会随官方后台调整；页面打开期间按 30 秒节拍通知
  /// 首页、我的、文件页和设置页重新拉取账号信息，不依赖传输完成或手动刷新。
  void _startProfilePulse() {
    if (_profilePulse != null) return;
    WidgetsBinding.instance.addObserver(this);
    _profilePulse = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      _profileVersion++;
      notifyListeners();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && hasListeners) {
      _profileVersion++;
      notifyListeners();
    }
  }

  final List<UyouTransferTask> _tasks = [];
  int _seq = 0;
  int _storageVersion = 0;
  int _profileVersion = 0;
  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

  List<UyouTransferTask> get tasks => List.unmodifiable(_tasks);
  int get storageVersion => _storageVersion;
  int get profileVersion => _profileVersion;
  bool get hasActive => _tasks.any((task) => task.isActive);

  List<String> addUploads({
    required IlanzouClient client,
    required List<String> paths,
    required String folderId,
  }) {
    final ids = <String>[];
    for (final path in paths) {
      final name = p.basename(path);
      final task = UyouTransferTask(
        id: 'u${DateTime.now().microsecondsSinceEpoch}_${_seq++}',
        kind: UyouTransferKind.upload,
        name: name,
        client: client,
        localPath: path,
        folderId: folderId,
      );
      _tasks.insert(0, task);
      ids.add(task.id);
      _run(task);
    }
    _notify(force: true);
    return ids;
  }

  List<String> addDownloads({
    required IlanzouClient client,
    required List<LzFile> files,
  }) {
    final ids = <String>[];
    for (final file in files) {
      final task = UyouTransferTask(
        id: 'd${DateTime.now().microsecondsSinceEpoch}_${_seq++}',
        kind: UyouTransferKind.download,
        name: file.name,
        client: client,
        remoteFile: file,
      );
      _tasks.insert(0, task);
      ids.add(task.id);
      _run(task);
    }
    _notify(force: true);
    return ids;
  }

  void pause(String id) {
    final task = _find(id);
    if (task == null || !task.isActive) return;
    task.state = UyouTransferState.paused;
    task._cancel?.cancel('paused');
    _notify(force: true);
  }

  void resume(String id) {
    final task = _find(id);
    if (task == null) return;
    if (task.state == UyouTransferState.paused ||
        task.state == UyouTransferState.failed ||
        task.state == UyouTransferState.canceled) {
      task.state = UyouTransferState.queued;
      task.error = null;
      task.sent = 0;
      _run(task);
      _notify(force: true);
    }
  }

  void retry(String id) => resume(id);

  void remove(String id) {
    final task = _find(id);
    if (task == null) return;
    task._cancel?.cancel('removed');
    _tasks.remove(task);
    _notify(force: true);
  }

  void clearFinished() {
    _tasks.removeWhere(
      (task) =>
          task.state == UyouTransferState.done ||
          task.state == UyouTransferState.failed ||
          task.state == UyouTransferState.canceled,
    );
    _notify(force: true);
  }

  UyouTransferTask? _find(String id) {
    for (final task in _tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  Future<void> _run(UyouTransferTask task) async {
    task.state = UyouTransferState.running;
    task.error = null;
    task.startedAt = DateTime.now();
    task._cancel = CancelToken();
    _notify(force: true);
    try {
      if (task.kind == UyouTransferKind.upload) {
        await _runUpload(task);
      } else {
        await _runDownload(task);
      }
      if (task.state != UyouTransferState.paused &&
          task.state != UyouTransferState.canceled) {
        task.state = UyouTransferState.done;
        task.sent = task.total > 0 ? task.total : task.sent;
        _storageVersion++;
        _profileVersion++;
      }
    } catch (e) {
      if (task.state == UyouTransferState.paused ||
          task.state == UyouTransferState.canceled) {
        // 暂停 / 删除已经写过状态，不再覆盖。
      } else if (e is DioException && CancelToken.isCancel(e)) {
        task.state = UyouTransferState.canceled;
      } else {
        task.state = UyouTransferState.failed;
        task.error = '$e';
      }
    } finally {
      task._cancel = null;
      _notify(force: true);
    }
  }

  /// 把待上传文件压到会员单文件上限以内；没超限就原样上传。
  Future<CompressedUpload> _prepareUpload(String path) async {
    final file = File(path);
    final name = p.basename(path);
    final size = await file.length();
    final limit = UyouMemberMode.uploadLimit;
    if (size <= limit) {
      return CompressedUpload(path: path, name: name, size: size);
    }
    final compressed = await UploadCompressor.compress(
      source: file,
      name: name,
      limitBytes: limit,
    );
    if (compressed == null) {
      throw FileSystemException('文件超过 ${UyouSizeFormat.text(limit)}，压缩后仍无法上传', path);
    }
    return compressed;
  }

  Future<void> _runUpload(UyouTransferTask task) async {
    final path = task.localPath;
    if (path == null || task.folderId == null) {
      throw const FileSystemException('上传文件不存在');
    }
    final prefs = UyouPreferences.current;
    final prepared = await _prepareUpload(path);
    task.name = prepared.name;
    task.total = prepared.size;
    task.sent = 0;
    _notify(force: true);
    try {
      await task.client.uploadFile(
        file: File(prepared.path),
        folderId: task.folderId!,
        chunkSizeMb: prefs.chunkSizeMb,
        uploadLimitKbps: prefs.uploadLimitKbps,
        cancelToken: task._cancel,
        onProgress: (sent, total) {
          task.sent = sent;
          task.total = total > 0 ? total : task.total;
          _notify();
        },
      );
    } finally {
      if (prepared.path != path) {
        try {
          await File(prepared.path).delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _runDownload(UyouTransferTask task) async {
    final file = task.remoteFile;
    if (file == null) throw const FileSystemException('下载文件不存在');
    final tempDir = Directory(
      p.join(Directory.systemTemp.path, 'lancloud-uyou'),
    );
    await tempDir.create(recursive: true);
    final target = p.join(tempDir.path, '${task.id}-${file.name}');
    final url = await task.client.downloadUrl(file.id);
    await UyouTransfer.downloadToFile(
      url: url,
      targetPath: target,
      limitKbps: UyouPreferences.current.downloadLimitKbps,
      cancelToken: task._cancel,
      onProgress: (received, total) {
        task.sent = received;
        task.total = total > 0 ? total : task.total;
        _notify();
      },
    );
    await SystemFileSaver.save(
      sourcePath: target,
      fileName: file.name,
      mime: 'application/octet-stream',
    );
    try {
      await File(target).delete();
    } catch (_) {}
  }

  void _notify({bool force = false}) {
    final now = DateTime.now();
    if (!force && now.difference(_lastNotify).inMilliseconds < 180) return;
    _lastNotify = now;
    notifyListeners();
  }

  static String sizeText(int bytes) => UyouSizeFormat.text(bytes);
}

