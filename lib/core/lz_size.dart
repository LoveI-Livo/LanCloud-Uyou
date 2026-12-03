/// 蓝奏云返回的大小文本与字节数的换算。
///
/// 接口（doupload.php 的文件列表）给的是 `"1.2 M"` 这种写法；网页统计页
/// 还会出现 `"1.2MB"`、`"1,234 B"`、`"3.5GB"`，以及不带单位的纯数字
/// （字节）。这里统一解析，避免不同来源的统计各算各的。
library;

/// 蓝奏云大小文本 → 字节数。解析不出来返回 0。
///
/// 纯数字（没有单位）按字节处理：网页统计里的 `"1,234"` 就是字节数，
/// 不再像以前那样一律当作 MB（那会把几百字节的文件夹算成几百 MB）。
int lzSizeToBytes(String raw) {
  final text = raw.trim().replaceAll(',', '').replaceAll(' ', '').toUpperCase();
  if (text.isEmpty) return 0;
  final m = RegExp(r'^([\d.]+)([BKMGTP]?)(?:I?B)?$').firstMatch(text);
  if (m == null) return 0;
  final value = double.tryParse(m.group(1)!) ?? 0;
  final unit = m.group(2) ?? '';
  return (value * lzUnitFactor(unit)).round();
}

/// 单位换算系数（B 与空单位都是 1）。
double lzUnitFactor(String unit) => switch (unit.toUpperCase()) {
  'K' => 1024,
  'M' => 1024 * 1024,
  'G' => 1024 * 1024 * 1024,
  'T' => 1024 * 1024 * 1024 * 1024,
  'P' => 1024 * 1024 * 1024 * 1024 * 1024,
  _ => 1,
};
