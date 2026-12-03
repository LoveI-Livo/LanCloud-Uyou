/// 容量显示：始终只用一个单位加小数，避免「10 TB 10 GB」这种拼接。
///
/// 10 T + 10 G 会显示成 `10.01T`，1 T + 10 G 会显示成 `1.01T`；
/// 整数容量去掉多余的小数点，例如 `20T`、`100G`。
class UyouSizeFormat {
  UyouSizeFormat._();

  static const units = ['B', 'K', 'M', 'G', 'T', 'P'];

  static String text(int bytes) {
    if (bytes <= 0) return '0B';
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    if (unit == 0) return '${value.toInt()}B';
    final fixed = value.toStringAsFixed(
      unit >= 3 ? 2 : (value >= 100 ? 0 : 1),
    );
    final trimmed = fixed
        .replaceFirst(RegExp(r'\.?0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
    return '$trimmed${units[unit]}';
  }
}
