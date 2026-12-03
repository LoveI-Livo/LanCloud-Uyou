/// 文件系统层面的文件名清洗。
///
/// 下载完成后要按原文件名落盘，但蓝奏云里的文件名可能带 `/`、`:`、`?`
/// 这类字符——iOS / Android 的文件系统不允许，写入会直接失败（用户看到
/// 的就是「下载失败」，而且重试多少次都一样）。这里统一换成下划线，
/// 并处理超长文件名、隐藏文件、空文件名。
library;

/// 把文件名清洗成各平台都能落盘的形式。
///
/// [maxLength] 按字符数粗略限制：文件系统限的是 255 字节，中文一字三字节，
/// 120 个字符足够安全，同时保留扩展名。
String sanitizeFileName(String name, {int maxLength = 120}) {
  var safe = name
      .replaceAll(RegExp(r'[/\\:*?"<>|]'), '_')
      .replaceAll(RegExp(r'[\x00-\x1f]'), '')
      .trim();
  // 以点开头在类 Unix 上是隐藏文件：用户会以为「没下下来」。
  while (safe.startsWith('.')) {
    safe = safe.substring(1).trimLeft();
  }
  if (safe.isEmpty) return 'file';
  if (safe.length <= maxLength) return safe;

  final dot = safe.lastIndexOf('.');
  // 只有「点不在开头、且扩展名不太长」才当扩展名处理，避免把 a.b.c 误拆。
  final hasExt = dot > 0 && safe.length - dot <= 12;
  final ext = hasExt ? safe.substring(dot) : '';
  final base = hasExt ? safe.substring(0, dot) : safe;
  final keep = maxLength - ext.length;
  if (keep <= 0) return safe.substring(0, maxLength);
  return base.substring(0, keep) + ext;
}
