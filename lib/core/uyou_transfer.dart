import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

/// 带限速的下载 / 上传流工具。
///
/// 限速是「平均速率」：网络本身更慢时不额外等待；网络更快时按字节数
/// 计算应到达的时间，超过就暂停一下。0 表示不限速。
class UyouTransfer {
  UyouTransfer._();

  static Future<void> downloadToFile({
    required String url,
    required String targetPath,
    int limitKbps = 0,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final res = await Dio(
      BaseOptions(
        followRedirects: true,
        validateStatus: (_) => true,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 60),
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
              'AppleWebKit/537.36 (KHTML, like Gecko) '
              'Chrome/125.0.0.0 Safari/537.36',
        },
      ),
    ).get<ResponseBody>(
      url,
      options: Options(responseType: ResponseType.stream),
      cancelToken: cancelToken,
    );
    final status = res.statusCode ?? 0;
    if (status >= 400) {
      throw HttpException('下载失败（HTTP $status）', uri: Uri.parse(url));
    }
    final body = res.data;
    if (body == null) throw const HttpException('下载响应为空');
    final total =
        int.tryParse(res.headers.value('content-length') ?? '') ?? 0;
    final file = File(targetPath);
    await file.parent.create(recursive: true);
    final sink = file.openWrite();
    final stopwatch = Stopwatch()..start();
    var received = 0;
    final limitBytes = limitKbps > 0 ? limitKbps * 1024 : 0;
    try {
      await for (final chunk in body.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
        if (limitBytes > 0) {
          final expectedMs = received * 1000 / limitBytes;
          final ahead = expectedMs - stopwatch.elapsedMilliseconds;
          if (ahead > 0) {
            await Future<void>.delayed(Duration(milliseconds: ahead.round()));
          }
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  /// 把任意字节流按 KB/s 限速后交给 Dio 的 multipart / 分片上传。
  static Stream<List<int>> throttled(
    Stream<List<int>> source, {
    required int limitKbps,
  }) async* {
    final limitBytes = limitKbps > 0 ? limitKbps * 1024 : 0;
    final stopwatch = Stopwatch()..start();
    var sent = 0;
    await for (final chunk in source) {
      yield chunk;
      sent += chunk.length;
      if (limitBytes > 0) {
        final expectedMs = sent * 1000 / limitBytes;
        final ahead = expectedMs - stopwatch.elapsedMilliseconds;
        if (ahead > 0) {
          await Future<void>.delayed(Duration(milliseconds: ahead.round()));
        }
      }
    }
  }

  static String speedText(int kbps) {
    if (kbps <= 0) return '不限速';
    if (kbps >= 1024) {
      final mb = kbps / 1024;
      return mb >= 10
          ? '${mb.toStringAsFixed(0)} MB/s'
          : '${mb.toStringAsFixed(1)} MB/s';
    }
    return '$kbps KB/s';
  }

  static String etaText(int received, int total, int kbps) {
    if (total <= 0 || received <= 0) return '';
    final remain = total - received;
    if (remain <= 0) return '';
    final speed = kbps > 0 ? kbps * 1024 : received;
    final seconds = remain / speed;
    if (seconds < 1) return '即将完成';
    if (seconds < 60) return '约 ${seconds.round()} 秒';
    return '约 ${(seconds / 60).round()} 分钟';
  }

  static String fileNameFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return 'download';
    final name = p.basename(uri.path);
    return name.isEmpty ? 'download' : name;
  }
}
