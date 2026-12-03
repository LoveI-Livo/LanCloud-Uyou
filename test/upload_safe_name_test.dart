import 'package:flutter_test/flutter_test.dart';
import 'package:lancloud/core/upload_policy.dart';

void main() {
  const policy = LanzouUploadPolicy.fallback;

  test('白名单内的扩展名保持原名', () {
    expect(uploadSafeName('a.mp4', policy), 'a.mp4');
    expect(uploadSafeName('a.JPG', policy), 'a.JPG');
    expect(uploadSafeName('归档.zip', policy), '归档.zip');
  });

  test('代码等文本类型追加 .txt，原文件名完整保留', () {
    expect(uploadSafeName('main.py', policy), 'main.py.txt');
    expect(uploadSafeName('server.js', policy), 'server.js.txt');
    expect(uploadSafeName('data.json', policy), 'data.json.txt');
    expect(uploadSafeName('README.md', policy), 'README.md.txt');
  });

  test('无扩展名或点开头的名字也补上 .txt', () {
    expect(uploadSafeName('Makefile', policy), 'Makefile.txt');
    expect(uploadSafeName('.env', policy), '.env.txt');
  });

  test('白名单外的视频换成 .mp4，网盘里能直接预览', () {
    expect(uploadSafeName('clip.mov', policy), 'clip.mp4');
    expect(uploadSafeName('clip.MKV', policy), 'clip.mp4');
  });

  test('白名单里没有 txt 时退回 .zip', () {
    const narrow = LanzouUploadPolicy(
      maxFileBytes: kFallbackUploadLimitBytes,
      allowedExtensions: {'zip'},
    );
    expect(uploadSafeName('main.py', narrow), 'main.py.zip');
    expect(uploadSafeName('clip.mov', narrow), 'clip.mov.zip');
  });
}
