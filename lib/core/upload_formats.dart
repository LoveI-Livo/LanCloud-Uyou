import 'package:path/path.dart' as p;

/// 上传格式清单与分组。
///
/// 这里不是「服务端白名单」，而是客户端能直接识别并原样上传的常见格式。
/// 不在这份清单里的扩展名会按用户设置自动打包成 zip 再上传，避免因为
/// 小众后缀被接口拒绝，也让网盘里保持「一个源文件一个包」。
class UyouUploadFormats {
  UyouUploadFormats._();

  static const Map<String, List<String>> groups = {
    '图片': [
      'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif',
      'tif', 'tiff', 'svg', 'ico', 'avif', 'jxl',
    ],
    '视频': [
      'mp4', 'mov', 'm4v', 'avi', 'mkv', 'webm', 'flv', 'wmv',
      '3gp', 'mts', 'm2ts', 'ts', 'mpg', 'mpeg',
    ],
    '音频': [
      'mp3', 'wav', 'flac', 'aac', 'ogg', 'm4a', 'wma', 'opus',
      'mid', 'midi', 'amr', 'aiff', 'ape',
    ],
    '文档': [
      'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt',
      'md', 'rtf', 'odt', 'ods', 'odp', 'csv', 'tsv', 'epub',
      'mobi', 'azw3', 'pages', 'numbers', 'key',
    ],
    '压缩包': [
      'zip', 'rar', '7z', 'tar', 'gz', 'bz2', 'xz', 'zst', 'iso',
      'dmg', 'apk', 'ipa', 'exe', 'msi', 'deb', 'rpm', 'pkg',
    ],
    '代码': [
      'json', 'xml', 'yaml', 'yml', 'html', 'htm', 'css', 'js',
      'ts', 'dart', 'py', 'java', 'kt', 'go', 'rs', 'c', 'cpp',
      'h', 'hpp', 'sh', 'php', 'rb', 'swift', 'sql', 'ini', 'toml',
      'gradle', 'lock',
    ],
    '字体': ['ttf', 'otf', 'woff', 'woff2'],
    '其他': [
      'stl', 'obj', 'fbx', '3ds', 'blend', 'psd', 'ai', 'sketch',
      'fig', 'xmind', 'torrent',
    ],
  };

  static final Set<String> supported = {
    for (final list in groups.values) ...list,
  };

  static String extension(String fileName) =>
      p.extension(fileName).replaceFirst('.', '').toLowerCase();

  static bool isSupported(String fileName) =>
      supported.contains(extension(fileName));

  static List<String> extensionsFor(String group) =>
      groups[group] ?? const [];

  /// 可在线预览的扩展名（浏览器原生能打开的格式）。
  static bool isPreviewable(String fileName) {
    const preview = {
      'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'svg', 'ico', 'avif',
      'mp4', 'mov', 'm4v', 'webm',
      'mp3', 'wav', 'aac', 'm4a', 'ogg', 'flac',
      'pdf', 'txt', 'md', 'json', 'csv', 'html', 'htm', 'xml',
      'epub',
    };
    return preview.contains(extension(fileName));
  }

  static String groupOf(String fileName) {
    final ext = extension(fileName);
    for (final entry in groups.entries) {
      if (entry.value.contains(ext)) return entry.key;
    }
    return '其他';
  }
}
