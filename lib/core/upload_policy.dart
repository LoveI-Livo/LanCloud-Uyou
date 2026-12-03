/// 蓝奏云网页未取到限制时使用的单文件大小上限。
const int kFallbackUploadLimitBytes = 100 * 1024 * 1024;

/// 蓝奏云网页未取到白名单时使用的允许上传扩展名。
const Set<String> kFallbackUploadExtensions = {
  'doc',
  'docx',
  'zip',
  'rar',
  'apk',
  'txt',
  'exe',
  '7z',
  'e',
  'z',
  'ct',
  'ke',
  'cetrainer',
  'db',
  'tar',
  'pdf',
  'w3x',
  'epub',
  'mobi',
  'azw',
  'azw3',
  'osk',
  'osz',
  'xpa',
  'cpk',
  'lua',
  'jar',
  'dmg',
  'ppt',
  'pptx',
  'xls',
  'xlsx',
  'mp3',
  'ipa',
  'iso',
  'img',
  'gho',
  'ttf',
  'ttc',
  'txf',
  'dwg',
  'bat',
  'imazingapp',
  'dll',
  'crx',
  'xapk',
  'conf',
  'deb',
  'rp',
  'rpm',
  'rplib',
  'mobileconfig',
  'appimage',
  'lolgezi',
  'flac',
  'cad',
  'hwt',
  'accdb',
  'ce',
  'xmind',
  'enc',
  'bds',
  'bdi',
  'ssf',
  'it',
  'pkg',
  'cfg',
  'mp4',
  'avi',
  'png',
  'jpeg',
  'jpg',
  'gif',
  'webp',
  'brushset',
};

/// 从账号页面解析出的上传约束。
class LanzouUploadPolicy {
  const LanzouUploadPolicy({
    required this.maxFileBytes,
    required this.allowedExtensions,
  });

  static const fallback = LanzouUploadPolicy(
    maxFileBytes: kFallbackUploadLimitBytes,
    allowedExtensions: kFallbackUploadExtensions,
  );

  final int maxFileBytes;
  final Set<String> allowedExtensions;

  String get limitLabel => formatUploadSize(maxFileBytes);

  bool allowsFile(String name) {
    final extension = uploadExtensionOf(name);
    return extension.isNotEmpty && allowedExtensions.contains(extension);
  }
}

/// 蓝奏云按扩展名做上传白名单，不在名单里的文件（.py / .mkv 这类）会被
/// 服务端直接拒掉。这里把文件换成一个「一定在白名单里」的名字再上传，
/// 内容一个字节都不改：
///
/// - 视频扩展名（mov / mkv / flv / wmv …）→ 换成 `.mp4`，网盘里能直接预览；
/// - 其它类型（py / js / json / md …）→ 追加 `.txt`，原文件名完整保留；
/// - 名单里连 txt 都没有时退回 `.zip`。
///
/// 下载后把追加的扩展名去掉就是原文件。
String uploadSafeName(String name, LanzouUploadPolicy policy) {
  if (policy.allowsFile(name)) return name;
  final extension = uploadExtensionOf(name);
  if (kVideoExtensions.contains(extension) &&
      policy.allowedExtensions.contains('mp4')) {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? '${name.substring(0, dot)}.mp4' : '$name.mp4';
  }
  if (policy.allowedExtensions.contains('txt')) return '$name.txt';
  return '$name.zip';
}

/// 会被换成 `.mp4` 上传的视频扩展名（内容不变，只是换个容器扩展名）。
const Set<String> kVideoExtensions = {
  'mov',
  'mkv',
  'flv',
  'wmv',
  'm4v',
  'ts',
  'webm',
  '3gp',
  'rmvb',
  'rm',
  'mpg',
  'mpeg',
  'asf',
  'vob',
};

String uploadExtensionOf(String name) {
  final fileName = name.split(RegExp(r'[/\\]')).last;
  final dot = fileName.lastIndexOf('.');
  if (dot < 0 || dot == fileName.length - 1) return '';
  return fileName.substring(dot + 1).toLowerCase();
}

String formatUploadSize(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  final decimals = value == value.roundToDouble() ? 0 : 1;
  return '${value.toStringAsFixed(decimals)} ${units[unit]}';
}
