import 'package:flutter_test/flutter_test.dart';
import 'package:lancloud/core/uyou_size_format.dart';

void main() {
  test('容量使用单值而不是大单位加次单位', () {
    expect(UyouSizeFormat.text(10 * 1024 * 1024 * 1024 * 1024 + 10 * 1024 * 1024 * 1024), '10.01T');
    expect(UyouSizeFormat.text(1 * 1024 * 1024 * 1024 * 1024 + 10 * 1024 * 1024 * 1024), '1.01T');
    expect(UyouSizeFormat.text(20 * 1024 * 1024 * 1024 * 1024), '20T');
    expect(UyouSizeFormat.text(100 * 1024 * 1024 * 1024), '100G');
    expect(UyouSizeFormat.text(0), '0B');
  });
}
