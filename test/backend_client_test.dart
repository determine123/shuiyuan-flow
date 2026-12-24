import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shuiyuan_flow/backend_client.dart';
import 'package:shuiyuan_flow/forum_api.dart';

void main() {
  test('解析 /api/v1/config 契约', () {
    final cfg = BackendConfig.fromJson({
      'service': 'shuiyuan-flow-mobile',
      'version': '1.1.0',
      'communityOrigin': 'https://shuiyuan.sjtu.edu.cn',
      'featuredTag': '精品',
      'authEnabled': true,
      'cacheEnabled': true,
      'rateLimit': {'limit': 20, 'windowSeconds': 60},
    });
    expect(cfg.version, '1.1.0');
    expect(cfg.featuredTag, '精品');
    expect(cfg.rateLimit, 20);
    expect(cfg.windowSeconds, 60);
    expect(cfg.authEnabled, isTrue);
  });

  test('仅接受合法的 http(s) 代理地址并构造同源路径', () {
    expect(BackendClient.tryParse(''), isNull);
    expect(BackendClient.tryParse('javascript:alert(1)'), isNull);
    expect(BackendClient.tryParse('ftp://example.com'), isNull);
    expect(BackendClient.tryParse('not-a-url'), isNull);

    final client = BackendClient.tryParse('https://flow.example.com/mobile/');
    expect(client, isNotNull);
    expect(client!.endpoint('/latest.json').toString(),
        'https://flow.example.com/api/discourse/latest.json');
    expect(client.endpoint('/t/42/posts.json', {'post_ids[0]': '7'}).toString(),
        'https://flow.example.com/api/discourse/t/42/posts.json?post_ids%5B0%5D=7');
    expect(client.credentialHeaders('k', 'c'), {
      'X-Shuiyuan-Key': 'k',
      'X-Shuiyuan-Client-Id': 'c',
    });
    client.close();
  });

  test('解析统一错误包与 429 重试提示', () {
    final limited = http.Response.bytes(
      utf8.encode(jsonEncode({'error': '请求过于频繁', 'code': 'RATE_LIMITED', 'retryAfter': 12})),
      429,
      headers: {'retry-after': '12'},
    );
    expect(BackendClient.errorFrom(limited).message, contains('12 秒'));

    final forbidden = http.Response.bytes(
      utf8.encode(jsonEncode({'error': '该接口未列入允许范围。', 'code': 'FORBIDDEN'})),
      403,
    );
    expect(BackendClient.errorFrom(forbidden).message, contains('FORBIDDEN'));
  });

  test('DiscourseRepository 可经代理转发凭据头', () async {
    final requests = <http.Request>[];
    final client = _RecordingClient(requests);
    final repo = DiscourseRepository(
      apiKey: 'secret-key',
      clientId: 'cid-123',
      client: client,
      proxy: Uri.parse('https://flow.example.com'),
    );
    await repo.currentUser();
    expect(requests.single.url.toString(),
        'https://flow.example.com/api/discourse/session/current.json');
    expect(requests.single.headers['X-Shuiyuan-Key'], 'secret-key');
    expect(requests.single.headers['X-Shuiyuan-Client-Id'], 'cid-123');
    expect(requests.single.headers.containsKey('User-Api-Key'), isFalse);
    repo.close();
  });
}

class _RecordingClient extends http.BaseClient {
  final List<http.Request> requests;
  _RecordingClient(this.requests);
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request as http.Request);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode({
        'current_user': {'username': 'tester'},
      }))),
      200,
      headers: {'content-type': 'application/json'},
    );
  }
}
