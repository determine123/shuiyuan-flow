import 'dart:convert';

import 'package:shuiyuan_flow/models.dart';

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shuiyuan_flow/media_image.dart';

void main() {
  tearDown(() {
    CommunityImageLoader.debugSetClient(null);
  });

  group('isCommunityMediaUrl', () {
    test('识别水源站内资源与代理地址', () {
      expect(
        isCommunityMediaUrl('https://shuiyuan.sjtu.edu.cn/uploads/a.png'),
        isTrue,
      );
      expect(
        isCommunityMediaUrl('https://shuiyuan.sjtu.edu.cn/user_avatar/x/1.png'),
        isTrue,
      );
      expect(isCommunityMediaUrl('https://cdn.example.com/a.png'), isFalse);
      expect(isCommunityMediaUrl('/uploads/a.png'), isFalse);
      expect(isCommunityMediaUrl('data:image/png;base64,AAAA'), isFalse);
    });
  });

  test('最新发布按创建时间排序，旧帖新回复不置顶，未知日期排末尾', () {
    final topics = [
      Topic.fromJson({'id': 9}),
      Topic.fromJson({
        'id': 1,
        'created_at': '2025-01-01',
        'last_posted_at': '2026-01-01',
      }),
      Topic.fromJson({'id': 2, 'created_at': '2025-02-01'}),
    ]..sort(Topic.newestFirst);
    expect(topics.map((t) => t.id), [2, 1, 9]);
  });

  group('CommunityImageLoader', () {
    const url = 'https://shuiyuan.sjtu.edu.cn/uploads/test.png';
    const auth = MediaAuth(apiKey: 'secret', clientId: 'client');

    test('跨域跳转到外部图片时移除凭据', () async {
      final seen = <http.Request>[];
      CommunityImageLoader.debugSetClient(
        MockClient((request) async {
          seen.add(request);
          if (seen.length == 1) {
            return http.Response(
              '',
              302,
              headers: {'location': 'https://cdn.example.org/api/media?url=x'},
            );
          }
          return http.Response.bytes([1], 200);
        }),
      );
      await CommunityImageLoader.load(url, auth);
      expect(seen.first.followRedirects, isFalse);
      expect(seen.first.headers['User-Api-Key'], 'secret');
      expect(seen.last.headers.values, isNot(contains('secret')));
      expect(auth.credentialHeadersFor(seen.last.url.toString()), isEmpty);
    });

    test('已授权的 403 提示权限不足，空响应不影响下一次重试', () async {
      var calls = 0;
      CommunityImageLoader.debugSetClient(
        MockClient((request) async {
          calls++;
          if (calls == 1) return http.Response('', 403);
          return http.Response.bytes(calls == 2 ? [] : [1], 200);
        }),
      );
      for (final hint in ['权限不足', '内容为空']) {
        await expectLater(
          CommunityImageLoader.load(url, auth),
          throwsA(
            isA<MediaLoadException>().having(
              (e) => e.message,
              '提示',
              contains(hint),
            ),
          ),
        );
      }
      expect(await CommunityImageLoader.load(url, auth), [1]);
    });

    test('请求站内图片时携带 User API 凭据', () async {
      final requests = <http.BaseRequest>[];
      http.Response? response;
      CommunityImageLoader.debugSetClient(
        MockClient.streaming((request, bodyStream) async {
          requests.add(request);
          return http.StreamedResponse(
            Stream.value(Uint8List.fromList([0xFF, 0xD8, 0xFF])),
            200,
            headers: {'content-type': 'image/jpeg'},
            request: request,
          );
        }),
      );
      const auth = MediaAuth(apiKey: 'key-123', clientId: 'client-123');
      final bytes = await CommunityImageLoader.load(
        'https://shuiyuan.sjtu.edu.cn/uploads/a.jpg',
        auth,
      );
      expect(bytes, [0xFF, 0xD8, 0xFF]);
      expect(requests, hasLength(1));
      // 直连水源时必须用 Discourse User API 标准头，代理才用 X-Shuiyuan-*。
      expect(requests.first.headers['User-Api-Key'], 'key-123');
      expect(requests.first.headers['User-Api-Client-Id'], 'client-123');
      expect(requests.first.headers.containsKey('X-Shuiyuan-Key'), isFalse);
      expect(requests.first.headers['Accept'], contains('image/'));
      expect(response, isNull);
    });

    test('经同源代理加载图片时改发 X-Shuiyuan-* 头', () async {
      final headers = <String, String>{};
      CommunityImageLoader.debugSetClient(
        MockClient((request) async {
          headers.addAll(request.headers);
          return http.Response.bytes(
            [9],
            200,
            headers: {'content-type': 'image/png'},
          );
        }),
      );
      final auth = MediaAuth(
        proxy: Uri.parse('http://192.168.1.5:4173'),
        apiKey: 'key-p',
        clientId: 'client-p',
      );
      await CommunityImageLoader.load(
        'http://192.168.1.5:4173/api/media?url=${Uri.encodeQueryComponent('https://shuiyuan.sjtu.edu.cn/uploads/a.png')}',
        auth,
      );
      expect(headers['X-Shuiyuan-Key'], 'key-p');
      expect(headers['X-Shuiyuan-Client-Id'], 'client-p');
      expect(headers.containsKey('User-Api-Key'), isFalse);
    });

    test('代理 /api/media 地址也会携带代理凭据头（修复前漏发）', () async {
      final headers = <String, String>{};
      CommunityImageLoader.debugSetClient(
        MockClient((request) async {
          headers.addAll(request.headers);
          return http.Response.bytes(
            [7],
            200,
            headers: {'content-type': 'image/png'},
          );
        }),
      );
      final auth = MediaAuth(
        proxy: Uri.parse('http://192.168.1.5:4173'),
        apiKey: 'key-m',
        clientId: 'client-m',
      );
      final proxied =
          'http://192.168.1.5:4173/api/media?url=${Uri.encodeQueryComponent('https://shuiyuan.sjtu.edu.cn/uploads/x.png')}';
      await CommunityImageLoader.load(proxied, auth);
      expect(headers['X-Shuiyuan-Key'], 'key-m');
      expect(headers['X-Shuiyuan-Client-Id'], 'client-m');
    });

    test('isProxyUrl 只匹配同主机同端口的 /api/media', () {
      final auth = MediaAuth(proxy: Uri.parse('http://192.168.1.5:4173'));
      expect(
        auth.isProxyUrl('http://192.168.1.5:4173/api/media?url=x'),
        isTrue,
      );
      // 旧地址不再接收当前凭据。
      expect(
        auth.isProxyUrl('http://192.168.1.9:4173/api/media?url=x'),
        isFalse,
      );
      expect(
        auth.isProxyUrl('http://192.168.1.5:4173/api/discourse/latest.json'),
        isFalse,
      );
      expect(
        auth.isProxyUrl('https://shuiyuan.sjtu.edu.cn/uploads/a.png'),
        isFalse,
      );
    });

    test('未配置凭据时不发送凭据头', () async {
      final headers = <String, String>{};
      CommunityImageLoader.debugSetClient(
        MockClient((request) async {
          headers.addAll(request.headers);
          return http.Response.bytes(
            [1, 2, 3],
            200,
            headers: {'content-type': 'image/png'},
          );
        }),
      );
      await CommunityImageLoader.load(
        'https://shuiyuan.sjtu.edu.cn/uploads/b.png',
        MediaAuth.none,
      );
      expect(headers.containsKey('User-Api-Key'), isFalse);
      expect(headers.containsKey('User-Api-Client-Id'), isFalse);
      expect(headers.containsKey('X-Shuiyuan-Key'), isFalse);
    });

    test('401/403 给出需要登录的提示且不重试', () async {
      var calls = 0;
      CommunityImageLoader.debugSetClient(
        MockClient((request) async {
          calls += 1;
          return http.Response('{"error":"login required"}', 403);
        }),
      );
      await expectLater(
        CommunityImageLoader.load(
          'https://shuiyuan.sjtu.edu.cn/uploads/c.png',
          MediaAuth.none,
        ),
        throwsA(
          isA<MediaLoadException>()
              .having((e) => e.message, 'message', contains('需要登录'))
              .having((e) => e.retryable, 'retryable', isFalse),
        ),
      );
      expect(calls, 1);
    });

    test('404 给出图片不存在的提示，非图片内容类型被拒绝', () async {
      CommunityImageLoader.debugSetClient(
        MockClient((request) async => http.Response('nope', 404)),
      );
      await expectLater(
        CommunityImageLoader.load(
          'https://shuiyuan.sjtu.edu.cn/uploads/d.png',
          MediaAuth.none,
        ),
        throwsA(
          isA<MediaLoadException>().having(
            (e) => e.message,
            'message',
            contains('不存在'),
          ),
        ),
      );

      CommunityImageLoader.debugSetClient(
        MockClient(
          (request) async => http.Response(
            '<html></html>',
            200,
            headers: {'content-type': 'text/html'},
          ),
        ),
      );
      await expectLater(
        CommunityImageLoader.load(
          'https://shuiyuan.sjtu.edu.cn/uploads/e.png',
          MediaAuth.none,
        ),
        throwsA(
          isA<MediaLoadException>().having(
            (e) => e.message,
            'message',
            contains('不是图片'),
          ),
        ),
      );
    });

    test('相同地址与凭据命中内存缓存，换账号后重新请求', () async {
      var calls = 0;
      CommunityImageLoader.debugSetClient(
        MockClient((request) async {
          calls += 1;
          return http.Response.bytes(
            [calls],
            200,
            headers: {'content-type': 'image/png'},
          );
        }),
      );
      const url = 'https://shuiyuan.sjtu.edu.cn/uploads/f.png';
      const alice = MediaAuth(apiKey: 'k1', clientId: 'c1');
      const bob = MediaAuth(apiKey: 'k2', clientId: 'c2');
      await CommunityImageLoader.load(url, alice);
      await CommunityImageLoader.load(url, alice);
      expect(calls, 1);
      await CommunityImageLoader.load(url, bob);
      expect(calls, 2);
    });

    test('代理错误包中的中文提示会透出给用户', () async {
      CommunityImageLoader.debugSetClient(
        MockClient(
          (request) async => http.Response(
            jsonEncode({'error': '图片需要登录后才能访问。', 'code': 'AUTH_REQUIRED'}),
            403,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      await expectLater(
        CommunityImageLoader.load(
          'https://shuiyuan.sjtu.edu.cn/uploads/g.png',
          MediaAuth.none,
        ),
        throwsA(
          isA<MediaLoadException>().having(
            (e) => e.message,
            'message',
            contains('需要登录'),
          ),
        ),
      );
    });
  });

  group('imageProviderFor', () {
    test('站内与代理图片走带凭据的 Provider，外站与 data 保持 NetworkImage', () {
      final auth = MediaAuth(
        proxy: Uri.parse('https://proxy.example.com'),
        apiKey: 'k',
        clientId: 'c',
      );
      expect(
        imageProviderFor('https://shuiyuan.sjtu.edu.cn/uploads/a.png', auth),
        isA<CommunityImageProvider>(),
      );
      expect(
        imageProviderFor(
          'https://proxy.example.com/api/media?url=https%3A%2F%2Fshuiyuan.sjtu.edu.cn%2Fuploads%2Fa.png',
          auth,
        ),
        isA<CommunityImageProvider>(),
      );
      expect(
        imageProviderFor('https://cdn.example.com/a.png', auth),
        isA<NetworkImage>(),
      );
      expect(
        imageProviderFor('data:image/png;base64,AAAA', auth),
        isA<NetworkImage>(),
      );
    });
  });

  group('CommunityImage', () {
    testWidgets('加载失败显示原因，点击可重试并成功渲染', (tester) async {
      var calls = 0;
      CommunityImageLoader.debugSetClient(
        MockClient((request) async {
          calls += 1;
          if (calls == 1) {
            return http.Response(
              jsonEncode({'error': '图片服务暂时不可用', 'code': 'UPSTREAM_ERROR'}),
              502,
            );
          }
          return http.Response.bytes(
            _tinyPng,
            200,
            headers: {'content-type': 'image/png'},
          );
        }),
      );
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 120,
                height: 120,
                child: CommunityImage(
                  'https://shuiyuan.sjtu.edu.cn/uploads/h.png',
                  auth: const MediaAuth(apiKey: 'k', clientId: 'c'),
                ),
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pump();
      expect(find.textContaining('点击重试'), findsOneWidget);

      await tester.tap(find.textContaining('点击重试'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pump();
      expect(calls, 2);
      expect(find.textContaining('点击重试'), findsNothing);
    });
  });
}

/// 1×1 透明 PNG。
const List<int> _tinyPng = [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];
