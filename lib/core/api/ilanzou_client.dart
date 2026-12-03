import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../uyou_size_format.dart';
import 'package:pointycastle/export.dart' as pc;

import 'models.dart';
import '../uyou_transfer.dart';

/// 蓝奏云「优享版」（ilanzou.com）接口客户端。
///
/// 优享版和普通版（lanzou.com）是两套完全不同的后端：
///  - 域名：https://api.ilanzou.com
///  - 鉴权：登录拿 appToken，之后每个请求带 appToken + AES(时间戳)
///  - 加密：AES-128-ECB / PKCS7，密钥 lanZouY-disk-app，十六进制输出
class IlanzouException implements Exception {
  IlanzouException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

class IlanzouProfile {
  const IlanzouProfile({
    required this.account,
    required this.userId,
    required this.nickname,
    this.isVip = false,
    this.vipLabel = '',
    this.usedBytes = 0,
    this.totalBytes = 0,
    this.raw = const {},
  });

  final String account;
  final String userId;
  final String nickname;

  /// 接口返回里能识别出的会员标记（识别不到时按非会员处理）。
  final bool isVip;
  final String vipLabel;

  /// 空间用量；接口没给就是 0。
  final int usedBytes;
  final int totalBytes;
  final Map<String, dynamic> raw;

  String get usedText => _bytesText(usedBytes);
  String get totalText => totalBytes > 0 ? _bytesText(totalBytes) : '不限';

  static String _bytesText(int bytes) => UyouSizeFormat.text(bytes);
}

class IlanzouClient {
  IlanzouClient({String? token, String? uuid, String? userId})
    : _token = token ?? '',
      _uuid = uuid ?? _generateUuid(),
      _userId = userId ?? '';

  static const String host = 'https://api.ilanzou.com';
  static const String site = 'https://www.ilanzou.com';
  static const String _secret = 'lanZouY-disk-app';
  static const String userAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36';

  String _token;
  final String _uuid;
  String _userId;

  String get token => _token;
  String get uuid => _uuid;
  String get userId => _userId;

  Dio _dio({bool redirects = true}) => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 60),
      sendTimeout: const Duration(seconds: 120),
      followRedirects: redirects,
      validateStatus: (_) => true,
      headers: {
        'Origin': site,
        'Referer': '$site/',
        'User-Agent': userAgent,
        'Accept': 'application/json, text/plain, */*',
        'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
      },
    ),
  );

  static String _generateUuid() {
    final now = DateTime.now().microsecondsSinceEpoch;
    final rand = now ^ (now >> 17) ^ 0x9e3779b97f4a7c15;
    String hex(int v, int len) =>
        v.toRadixString(16).padLeft(len, '0').substring(0, len);
    return '${hex(rand, 8)}-${hex(rand >> 13, 4)}-4${hex(rand >> 21, 3)}-'
        '${hex(rand >> 29, 4)}-${hex(now, 12)}';
  }

  /// AES-128-ECB + PKCS7，返回十六进制字符串（优享版所有签名都用它）。
  static String aesHex(String text) {
    final engine = pc.ECBBlockCipher(pc.AESEngine());
    final padded = pc.PaddedBlockCipherImpl(pc.PKCS7Padding(), engine)
      ..init(
        true,
        pc.PaddedBlockCipherParameters<
          pc.CipherParameters?,
          pc.CipherParameters?
        >(pc.KeyParameter(Uint8List.fromList(_keyBytes())), null),
      );
    final input = Uint8List.fromList(utf8.encode(text));
    final out = padded.process(input);
    return out.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static List<int> _keyBytes() => utf8.encode(_secret);

  String _baseQuery({bool proved = true}) {
    final ts = aesHex('${DateTime.now().millisecondsSinceEpoch}');
    final params = <String, String>{
      'uuid': _uuid,
      'devType': '6',
      'devCode': _uuid,
      'devModel': 'chrome',
      'devVersion': '125',
      'appVersion': '',
      'timestamp': ts,
      if (proved) 'appToken': _token,
      'extra': '2',
    };
    return params.entries
        .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
  }

  Map<String, dynamic> _root(Response<dynamic> res) {
    final data = res.data;
    Map<String, dynamic> json;
    if (data is Map) {
      json = data.cast<String, dynamic>();
    } else if (data is String && data.isNotEmpty) {
      try {
        json = (jsonDecode(data) as Map).cast<String, dynamic>();
      } catch (_) {
        throw IlanzouException('优享版返回内容无法解析');
      }
    } else {
      throw IlanzouException('优享版返回为空（HTTP ${res.statusCode}）');
    }
    final code = json['code'];
    if (code != 200) {
      final msg = '${json['msg'] ?? '请求失败'}';
      throw IlanzouException(msg, code: '$code');
    }
    return json;
  }

  Future<Map<String, dynamic>> _send(
    String path, {
    String method = 'GET',
    bool proved = true,
    Map<String, dynamic>? query,
    Object? body,
  }) async {
    final qs = [
      _baseQuery(proved: proved),
      if (query != null)
        ...query.entries.map(
          (e) => '${e.key}=${Uri.encodeQueryComponent('${e.value}')}',
        ),
    ].join('&');
    final res = await _dio().request<dynamic>(
      '$host$path?$qs',
      data: body,
      options: Options(method: method, contentType: Headers.jsonContentType),
    );
    return _root(res);
  }

  /// 账号密码登录，成功后返回用户资料。
  Future<IlanzouProfile> login(String account, String password) async {
    final json = await _send(
      '/unproved/login',
      method: 'POST',
      proved: false,
      body: {'loginName': account, 'loginPwd': password},
    );
    final data = json['data'];
    final token = data is Map ? '${data['appToken'] ?? ''}' : '';
    if (token.isEmpty) throw IlanzouException('优享版登录失败：没有拿到令牌');
    _token = token;

    final mapJson = await _send('/proved/user/account/map');
    return _profileFromMap(account, mapJson['map']);
  }

  /// 校验已有令牌是否还能用（切换账号时用）。
  Future<IlanzouProfile> profile(String account) async {
    final mapJson = await _send('/proved/user/account/map');
    return _profileFromMap(account, mapJson['map']);
  }

  /// 兼容接口把空间返回成数字（字节）或 "1.2GB" 这类字符串。
  int? _parseBytes(dynamic value) {
    if (value is num) return value.toInt();
    final text = '${value ?? ''}'.trim().toUpperCase().replaceAll(' ', '');
    if (text.isEmpty) return null;
    final plain = int.tryParse(text);
    if (plain != null) return plain;
    final match = RegExp(r'([0-9.]+)(B|KB|MB|GB|TB|PB)').firstMatch(text);
    if (match == null) return null;
    final number = double.tryParse(match.group(1)!);
    if (number == null) return null;
    const units = {
      'B': 1,
      'KB': 1024,
      'MB': 1024 * 1024,
      'GB': 1024 * 1024 * 1024,
      'TB': 1024 * 1024 * 1024 * 1024,
      'PB': 1024 * 1024 * 1024 * 1024 * 1024,
    };
    return (number * (units[match.group(2)!] ?? 1)).toInt();
  }

  IlanzouProfile _profileFromMap(String account, dynamic rawMap) {
    final map = rawMap is Map
        ? rawMap.cast<String, dynamic>()
        : <String, dynamic>{};
    _userId = '${map['userId'] ?? ''}';
    final nick =
        '${map['account'] ?? map['nickName'] ?? map['nickname'] ?? account}';
    var vip = false;
    var vipLabel = '';
    var used = 0;
    var total = 0;
    // 优享版账号接口的空间字段单位是 KiB：
    // usedSize / totalSize / vipSize / rewardSize，总空间 = 三者相加。
    // vipSize > 0 就是已开通优享会员（会员 10T 就体现在这里）。
    int kib(dynamic v) =>
        v is num ? v.toInt() : (int.tryParse('${v ?? ''}'.trim()) ?? 0);
    final usedKiB = kib(map['usedSize']);
    final totalKiB =
        kib(map['totalSize']) + kib(map['vipSize']) + kib(map['rewardSize']);
    final vipKiB = kib(map['vipSize']);
    if (usedKiB > 0) used = usedKiB * 1024;
    if (totalKiB > 0) total = totalKiB * 1024;
    if (vipKiB > 0) vip = true;
    for (final entry in map.entries) {
      final key = entry.key.toLowerCase();
      final value = entry.value;
      // 上面已按 KiB 处理过这四个字段，别让通用循环再按字节覆盖。
      if (key == 'usedsize' ||
          key == 'totalsize' ||
          key == 'vipsize' ||
          key == 'rewardsize') {
        continue;
      }
      if (key.contains('vip') || key.contains('member')) {
        if (value == true || value == 1 || '$value'.toLowerCase() == 'true') {
          vip = true;
        } else if (value is num && value > 0) {
          vip = true;
        }
        if (key.contains('level') ||
            key.contains('name') ||
            key.contains('type')) {
          final text = '$value'.trim();
          if (text.isNotEmpty && text != 'null' && text != '0') vipLabel = text;
        }
      }
      final keyUsed = key.contains('used') || key.contains('spaceused');
      final keyTotal =
          key.contains('total') ||
          key.contains('capacity') ||
          key.contains('maxspace') ||
          key.contains('quota');
      final number = _parseBytes(value);
      if (number != null && number > 0) {
        if (keyUsed) used = number;
        if (keyTotal) total = number;
      }
    }
    if (vipLabel.isEmpty && vip) vipLabel = '优享会员';
    if (vip && vipLabel == '会员') vipLabel = '优享会员';
    return IlanzouProfile(
      account: account,
      userId: _userId,
      nickname: nick.isEmpty ? account : nick,
      isVip: vip,
      vipLabel: vipLabel,
      usedBytes: used,
      totalBytes: total,
      raw: map,
    );
  }

  /// 列表：优享版一次最多 60 条，按 offset 翻页。
  Future<({List<LzFolder> folders, List<LzFile> files})> list(
    String folderId,
  ) async {
    final folders = <LzFolder>[];
    final files = <LzFile>[];
    var offset = 1;
    while (true) {
      final json = await _send(
        '/proved/record/file/list',
        query: {'offset': offset, 'limit': 60, 'folderId': folderId, 'type': 0},
      );
      final list = (json['list'] as List? ?? const []);
      for (final raw in list) {
        if (raw is! Map) continue;
        final item = raw.cast<String, dynamic>();
        final isFolder = '${item['fileType'] ?? ''}' == '2';
        if (isFolder) {
          folders.add(
            LzFolder(
              id: '${item['folderId'] ?? ''}',
              name: '${item['folderName'] ?? ''}',
              desc: '${item['folderDesc'] ?? ''}',
            ),
          );
        } else {
          final kb = int.tryParse('${item['fileSize'] ?? 0}') ?? 0;
          files.add(
            LzFile(
              id: '${item['fileId'] ?? ''}',
              name: '${item['fileName'] ?? ''}',
              time: '${item['updTime'] ?? item['addTime'] ?? ''}',
              size: _sizeText(kb * 1024),
            ),
          );
        }
      }
      final totalPage = int.tryParse('${json['totalPage'] ?? 1}') ?? 1;
      final current = int.tryParse('${json['offset'] ?? offset}') ?? offset;
      if (current >= totalPage || list.isEmpty) break;
      offset += 1;
    }
    return (folders: folders, files: files);
  }


  /// 优享会员回收站：/proved/record/recycle/list。
  Future<List<LzFile>> recycleFiles() async {
    final json = await _send(
      '/proved/record/recycle/list',
      query: {'offset': 1, 'limit': 60},
    );
    final list = (json['list'] as List? ?? const []);
    final files = <LzFile>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      if (int.tryParse('${raw['fileType'] ?? 0}') == 2) continue;
      final id = '${raw['fileId'] ?? ''}';
      if (id.isEmpty) continue;
      final kb = int.tryParse('${raw['fileSize'] ?? 0}') ?? 0;
      files.add(
        LzFile(
          id: id,
          name: '${raw['fileName'] ?? ''}',
          time: '${raw['updTime'] ?? raw['addTime'] ?? ''}',
          size: _sizeText(kb * 1024),
        ),
      );
    }
    return files;
  }

  /// 从回收站恢复。
  Future<void> restoreFromRecycle(String id) async {
    await _send(
      '/proved/file/resume',
      method: 'POST',
      body: {'fileIds': id, 'folderIds': ''},
    );
  }

  /// 回收站彻底删除单个文件。
  Future<void> purgeFromRecycle(String id) async {
    await _send(
      '/proved/file/delete',
      method: 'POST',
      body: {'fileIds': id, 'folderIds': '', 'status': -1},
    );
  }

  /// 清空回收站。
  Future<void> emptyRecycle() async {
    await _send(
      '/proved/file/delete',
      method: 'POST',
      body: {'fileIds': -1, 'folderIds': '', 'status': -1},
    );
  }

  Future<void> mkdir(String parentId, String name) async {
    await _send(
      '/proved/file/folder/save',
      method: 'POST',
      body: {'folderDesc': '', 'folderId': parentId, 'folderName': name},
    );
  }

  Future<void> rename(
    String id, {
    required bool isFolder,
    required String name,
  }) async {
    if (isFolder) {
      await _send(
        '/proved/file/folder/edit',
        method: 'POST',
        body: {'folderDesc': '', 'folderId': id, 'folderName': name},
      );
    } else {
      await _send(
        '/proved/file/edit',
        method: 'POST',
        body: {'fileDesc': '', 'fileId': id, 'fileName': name},
      );
    }
  }

  Future<void> remove(String id, {required bool isFolder}) async {
    await _send(
      '/proved/file/delete',
      method: 'POST',
      body: {
        'folderIds': isFolder ? id : '',
        'fileIds': isFolder ? '' : id,
        'status': 0,
      },
    );
  }

  Future<void> move(
    String id, {
    required bool isFolder,
    required String targetFolderId,
  }) async {
    await _send(
      '/proved/file/folder/move',
      method: 'POST',
      body: {
        'folderIds': isFolder ? id : '',
        'fileIds': isFolder ? '' : id,
        'targetFolderId': targetFolderId,
      },
    );
  }

  /// 取下载直链：接口 302 到对象存储，需要手动读 Location。
  ///
  /// 这个接口虽然挂在 unproved 下，但必须带上登录后的 appToken 与
  /// enable=0；少任何一个服务端都会返回「缺失参数」。参数顺序与官方
  /// 客户端的 redirect 请求保持一致。
  Future<String> downloadUrl(String fileId) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final tsHex = Uri.encodeQueryComponent(
      aesHex('$ts'),
    );
    final qs = [
      'uuid=${Uri.encodeQueryComponent(_uuid)}',
      'devType=6',
      'devCode=${Uri.encodeQueryComponent(_uuid)}',
      'devModel=chrome',
      'devVersion=125',
      'appVersion=',
      'timestamp=$tsHex',
      'appToken=${Uri.encodeQueryComponent(_token)}',
      'enable=0',
      'downloadId=${Uri.encodeQueryComponent(aesHex('$fileId|$_userId'))}',
      'auth=${Uri.encodeQueryComponent(aesHex('$fileId|$ts'))}',
    ].join('&');
    final res = await _dio(redirects: false).get<dynamic>(
      '$host/unproved/file/redirect?$qs',
      options: Options(
        headers: {'Referer': '$site/', 'User-Agent': userAgent},
      ),
    );
    final status = res.statusCode ?? 0;
    if (status >= 300 && status < 400) {
      final location = res.headers.value('location');
      if (location != null && location.isNotEmpty) return location;
    }
    final body = res.data;
    if (body is Map && body['msg'] != null) {
      throw IlanzouException('${body['msg']}');
    }
    throw IlanzouException('优享版下载地址解析失败（HTTP $status）');
  }

  /// 上传：先换七牛 upToken；≤8MB 表单直传，超过走七牛分片上传。
  /// 大文件不再整份读进内存，MD5 也是流式计算。
  Future<void> uploadFile({
    required File file,
    required String folderId,
    void Function(int sent, int total)? onProgress,
    int chunkSizeMb = 8,
    int uploadLimitKbps = 0,
    CancelToken? cancelToken,
  }) async {
    final size = await file.length();
    final digest = await _fileMd5(file);
    final name = p.basename(file.path);

    final tokenJson = await _send(
      '/proved/7n/getUpToken',
      method: 'POST',
      body: {
        'fileId': '',
        'fileName': name,
        'fileSize': (size + 1023) ~/ 1024,
        'folderId': folderId,
        'md5': digest,
        'type': 1,
      },
    );
    final rawData = tokenJson['data'];
    final upToken =
        '${tokenJson['upToken'] ?? (rawData is Map ? rawData['upToken'] : '') ?? ''}';
    if (upToken.isEmpty) throw IlanzouException('优享版上传令牌获取失败');

    final now = DateTime.now();
    final key =
        'disk/${now.year}/${now.month}/${now.day}/$_accountName/'
        '${now.millisecondsSinceEpoch.toString().padLeft(16, '0')}';

    late final String token;
    if (size <= 8 * 1024 * 1024) {
      final form = FormData.fromMap({
        'token': upToken,
        'key': key,
        'fname': name,
        'file': uploadLimitKbps > 0
            // 表单直传也要限速：Dio 读多少写多少，限速流会自然拖慢上传。
            ? MultipartFile.fromStream(
                () => UyouTransfer.throttled(
                  file.openRead(),
                  limitKbps: uploadLimitKbps,
                ),
                size,
                filename: name,
              )
            : await MultipartFile.fromFile(file.path, filename: name),
      });
      final upRes = await _dio().post<dynamic>(
        'https://upload.qiniup.com/',
        data: form,
        options: Options(contentType: 'multipart/form-data'),
        onSendProgress: onProgress,
        cancelToken: cancelToken,
      );
      token = upRes.data is Map ? '${upRes.data['token'] ?? ''}' : '';
    } else {
      token = await _uploadByParts(
        file: file,
        size: size,
        key: key,
        name: name,
        upToken: upToken,
        onProgress: onProgress,
        chunkSizeMb: chunkSizeMb,
        uploadLimitKbps: uploadLimitKbps,
        cancelToken: cancelToken,
      );
    }
    if (token.isEmpty) throw IlanzouException('优享版文件上传失败');

    for (var i = 0; i < 30; i++) {
      final date = _httpDate(DateTime.now());
      final json = await _send(
        '/unproved/7n/results',
        method: 'POST',
        proved: false,
        query: {'tokenList': token, 'tokenTime': date},
      );
      final list = json['list'] as List? ?? const [];
      if (list.isNotEmpty && list.first is Map) {
        final item = (list.first as Map).cast<String, dynamic>();
        if ('${item['status'] ?? 0}' == '1') return;
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    throw IlanzouException('优享版文件回执超时，请到网页确认');
  }

  Future<String> _uploadByParts({
    required File file,
    required int size,
    required String key,
    required String name,
    required String upToken,
    void Function(int sent, int total)? onProgress,
    int chunkSizeMb = 8,
    int uploadLimitKbps = 0,
    CancelToken? cancelToken,
  }) async {
    // 七牛分片最小 4MB；上限给到 64MB，避免误设太大导致单片超时。
    final mb = chunkSizeMb < 4 ? 4 : (chunkSizeMb > 64 ? 64 : chunkSizeMb);
    final partSize = mb * 1024 * 1024;
    final objectKey = base64UrlEncode(utf8.encode(key));
    final base =
        'https://upload.qiniup.com/buckets/wpanstore-lanzou/objects/$objectKey/uploads';
    final headers = {
      'Authorization': 'UpToken $upToken',
      'Origin': site,
      'Referer': '$site/',
      'User-Agent': userAgent,
    };
    final init = await _dio().post<dynamic>(
      base,
      data: '',
      options: Options(
        headers: headers,
        contentType: 'application/octet-stream',
      ),
      cancelToken: cancelToken,
    );
    final initData = init.data is Map
        ? (init.data as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    final uploadId = '${initData['uploadId'] ?? ''}';
    if (uploadId.isEmpty) {
      throw IlanzouException(
        '优享版分片上传初始化失败（HTTP ${init.statusCode}）',
      );
    }

    final parts = <Map<String, dynamic>>[];
    var offset = 0;
    while (offset < size) {
      final stop = offset + partSize < size ? offset + partSize : size;
      final number = parts.length + 1;
      final partRes = await _dio().put<dynamic>(
        '$base/$uploadId/$number',
        data: uploadLimitKbps > 0
            ? UyouTransfer.throttled(
                file.openRead(offset, stop),
                limitKbps: uploadLimitKbps,
              )
            : file.openRead(offset, stop),
        options: Options(
          headers: {
            ...headers,
            'Content-Length': '${stop - offset}',
            'Content-Type': 'application/octet-stream',
          },
        ),
        onSendProgress: (sent, total) {
          onProgress?.call(offset + sent, size);
        },
        cancelToken: cancelToken,
      );
      final partData = partRes.data is Map
        ? (partRes.data as Map).cast<String, dynamic>()
        : <String, dynamic>{};
      final etag = '${partData['etag'] ?? ''}';
      if (etag.isEmpty) {
        throw IlanzouException(
          '优享版第 $number 片上传失败（HTTP ${partRes.statusCode}）',
        );
      }
      parts.add({'partNumber': number, 'etag': etag});
      offset = stop;
    }

    final commit = await _dio().post<dynamic>(
      '$base/$uploadId',
      data: jsonEncode({'fname': name, 'parts': parts}),
      options: Options(
        headers: headers,
        contentType: 'application/json',
      ),
      cancelToken: cancelToken,
    );
    final commitData = commit.data is Map
        ? (commit.data as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    final token = '${commitData['token'] ?? ''}';
    if (token.isEmpty) {
      throw IlanzouException(
        '优享版分片合并失败（HTTP ${commit.statusCode}）',
      );
    }
    return token;
  }

  Future<String> _fileMd5(File file) async {
    final sink = _DigestSink();
    final input = crypto.md5.startChunkedConversion(sink);
    await for (final chunk in file.openRead()) {
      input.add(chunk);
    }
    input.close();
    return '${sink.value}';
  }
  static String _sizeText(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'K', 'M', 'G', 'T'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    final text = value >= 100 || unit == 0
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);
    return '$text ${units[unit]}';
  }

  String _accountName = '';

  set accountName(String value) => _accountName = value;

  static String _httpDate(DateTime t) {
    const week = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const month = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final local = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    final offset = local.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hh = two(offset.inHours.abs());
    final mm = two(offset.inMinutes.abs() % 60);
    return '${week[local.weekday - 1]} ${month[local.month - 1]} '
        '${two(local.day)} ${local.year} ${two(local.hour)}:${two(local.minute)}:'
        '${two(local.second)} GMT$sign$hh$mm';
  }
}


class _DigestSink implements Sink<crypto.Digest> {
  crypto.Digest? value;

  @override
  void add(crypto.Digest data) => value = data;

  @override
  void close() {}
}
