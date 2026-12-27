import 'dart:io';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shuiyuan_flow/forum_html.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuiyuan_flow/update_page.dart';

void main() {
  test('分段响应不足剩余长度时继续请求且不重复写入', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final f = File('${dir.path}/a.part');
    await f.writeAsBytes([1, 2]);
    final ranges = <String?>[];
    final client = MockClient((r) async {
      ranges.add(r.headers['range']);
      if (ranges.length == 1)
        return http.Response.bytes(
          [3],
          206,
          headers: {'content-range': 'bytes 2-2/5'},
        );
      return http.Response.bytes(
        [4, 5],
        206,
        headers: {'content-range': 'bytes 3-4/5'},
      );
    });
    await downloadUpdate(client, Uri.https('example.org', '/a'), f, 5, (_) {});
    expect(ranges, ['bytes=2-', 'bytes=3-']);
    expect(await f.readAsBytes(), [1, 2, 3, 4, 5]);
  });
  test('续传区间起点错误时保留断点', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final f = File('${dir.path}/a.part');
    await f.writeAsBytes([1, 2]);
    await expectLater(
      downloadUpdate(
        MockClient(
          (_) async => http.Response.bytes(
            [3, 4],
            206,
            headers: {'content-range': 'bytes 1-2/4'},
          ),
        ),
        Uri.https('example.org', '/a'),
        f,
        4,
        (_) {},
      ),
      throwsA(isA<HttpException>()),
    );
    expect(await f.readAsBytes(), [1, 2]);
  });

  test('重连间隔递增，等待期间取消后不再下载', () async {
    final times = <int>[];
    var count = 0;
    await retryTransfer(
      () async {
        count++;
        throw const SocketException('offline');
      },
      cancelled: () => times.length == 4,
      onRetry: (_) {},
      waitForRetry: (n, t) async {
        times.add(t);
      },
    );
    expect(times, [1, 2, 4, 8]);
    expect(count, 4);
  });
  for (final data in [
    [
      [1],
      [2, 3, 4],
    ],
    [
      [1],
    ],
    [
      [9, 2, 3, 4],
    ],
  ]) {
    test('忽略 Range 时核对并保留断点 $data', () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final f = File('${dir.path}/a.part');
      await f.writeAsBytes([1, 2]);
      final op = downloadUpdate(
        MockClient.streaming(
          (r, _) async => http.StreamedResponse(Stream.fromIterable(data), 200),
        ),
        Uri.https('example.org', '/a'),
        f,
        4,
        (_) {},
      );
      if (data.length == 2) {
        await op;
        expect(await f.readAsBytes(), [1, 2, 3, 4]);
      } else {
        await expectLater(op, throwsA(isA<Exception>()));
        expect(await f.readAsBytes(), [1, 2]);
      }
    });
  }

  test('传输提前结束后自动从磁盘断点恢复', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final f = File('${dir.path}/retry.part');
    final ranges = <String?>[];
    final client = MockClient.streaming((r, _) async {
      ranges.add(r.headers['range']);
      if (ranges.length == 1)
        return http.StreamedResponse(Stream.value([1, 2]), 200);
      return http.StreamedResponse(
        Stream.value([3, 4]),
        206,
        headers: {'content-range': 'bytes 2-3/4'},
      );
    });
    await retryTransfer(
      () =>
          downloadUpdate(client, Uri.https('example.org', '/a'), f, 4, (_) {}),
      cancelled: () => false,
      onRetry: (_) {},
      delay: Duration.zero,
    );
    expect(ranges, [null, 'bytes=2-']);
    expect(await f.readAsBytes(), [1, 2, 3, 4]);
  });
  test('等待重连时暂停取消后续请求', () async {
    var paused = false;
    var count = 0;
    await retryTransfer(
      () async {
        count++;
        throw http.ClientException('offline');
      },
      cancelled: () => paused,
      onRetry: (_) => paused = true,
      delay: Duration.zero,
    );
    expect(count, 1);
  });
  test('持续断网最多重试四次', () async {
    var count = 0;
    await expectLater(
      retryTransfer(
        () async {
          count++;
          throw http.ClientException('offline');
        },
        cancelled: () => false,
        onRetry: (_) {},
        delay: Duration.zero,
      ),
      throwsA(isA<http.ClientException>()),
    );
    expect(count, 5);
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));
  final manifest = jsonEncode([
    {
      'tag_name': 'v1.0.0',
      'assets': [
        {
          'name': 'shuiyuan-flow-v1.0.0-arm64.apk',
          'size': 4,
          'digest': 'sha256:${'a' * 64}',
        },
      ],
    },
  ]);
  test('官网成功时不访问 API', () async {
    final result = await checkFlowUpdate(
      MockClient((r) async {
        expect(r.url.host, 'determine123.github.io');
        return http.Response(manifest, 200);
      }),
    );
    expect(result.source, '源流官网');
  });
  test('清单无效时切换仓库副本', () async {
    final result = await checkFlowUpdate(
      MockClient(
        (r) async => http.Response(
          r.url.host == 'raw.githubusercontent.com' ? manifest : '[]',
          200,
        ),
      ),
    );
    expect(result.source, '仓库清单');
  });
  test('API 限流时标记缓存并跳过重复请求', () async {
    var hits = 0;
    final client = MockClient((r) async {
      if (r.url.host != 'api.github.com') return http.Response('', 503);
      hits++;
      return hits == 1 ? http.Response(manifest, 200) : http.Response('', 403);
    });
    expect((await checkFlowUpdate(client)).source, 'GitHub API');
    for (var i = 0; i < 2; i++) {
      expect((await checkFlowUpdate(client)).source, '本地缓存');
    }
    expect(hits, 2);
  });
  test('分块写入后暂停并按磁盘长度继续', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final f = File('${dir.path}/a.part');
    var pause = false;
    final url = Uri.https('example.org', '/a');
    final client = MockClient.streaming(
      (r, body) async => http.StreamedResponse(
        Stream.fromIterable([
          [1, 2],
          [3, 4],
        ]),
        200,
      ),
    );
    await downloadUpdate(
      client,
      url,
      f,
      4,
      (n) => pause = true,
      cancelled: () => pause,
    );
    expect(await f.readAsBytes(), [1, 2]);
    await downloadUpdate(
      MockClient((r) async {
        expect(r.headers['range'], 'bytes=2-');
        return http.Response.bytes(
          [3, 4],
          206,
          headers: {'content-range': 'bytes 2-3/4'},
        );
      }),
      url,
      f,
      4,
      (_) {},
    );
    expect(await f.readAsBytes(), [1, 2, 3, 4]);
  });
  test('版本按数字比较，同版本正式版优先且拒绝降级', () {
    expect(newerFlowVersion('v0.3.5', '0.3.5-preview.2'), isTrue);
    expect(newerFlowVersion('v0.3.5-preview.10', '0.3.5-preview.2'), isTrue);
    expect(newerFlowVersion('v0.3.5-preview.1', '0.3.5'), isFalse);
    expect(newerFlowVersion('v0.3.4', '0.3.5-preview.1'), isFalse);
    expect(newerFlowVersion('v1.0.0/other', flowVersion), isFalse);
    expect(newerFlowVersion(flowVersion, flowVersion), isFalse);
  });

  test('分类最新、用户话题与连字符楼层锚点', () {
    expect(parseForumLink('/c/abc/32/l/latest')?.value, '32');
    expect(parseForumLink('/u/demo/activity/topics')?.kind, ForumLinkKind.user);
    expect(parseFloorLink('/t/abc/32#post-6')?.postNumber, 6);
  });
  for (final code in [200, 206, 416]) {
    test('断点下载响应 $code', () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final f = File('${dir.path}/a.part');
      await f.writeAsString('ab');
      final client = MockClient((r) async {
        expect(r.headers['range'], 'bytes=2-');
        return http.Response(
          code == 206 ? 'cd' : 'abcd',
          code,
          headers: {if (code == 206) 'content-range': 'bytes 2-3/4'},
        );
      });
      final op = downloadUpdate(
        client,
        Uri.parse('https://example.org/a'),
        f,
        4,
        (_) {},
      );
      if (code == 416) {
        await expectLater(op, throwsA(isA<HttpException>()));
        expect(await f.readAsString(), 'ab');
      } else {
        await op;
        expect(await f.readAsString(), 'abcd');
      }
    });
  }
  test('请求中暂停不会被服务端的 200 清空旧进度，重新进入后续传', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final f = File('${dir.path}/update.part');
    await f.writeAsString('ab');
    final url = Uri.parse('https://example.org/app');
    var paused = false;
    await downloadUpdate(
      MockClient((request) async {
        paused = true;
        return http.Response('abcd', 200);
      }),
      url,
      f,
      4,
      (_) {},
      cancelled: () => paused,
    );
    expect(await f.readAsString(), 'ab');
    var resumed = false;
    await downloadUpdate(
      MockClient((request) async {
        expect(request.headers['range'], 'bytes=2-');
        return http.Response(
          'cd',
          206,
          headers: {'content-range': 'bytes 2-3/4'},
        );
      }),
      url,
      f,
      4,
      (_) {},
      onResponse: (v) => resumed = v,
    );
    expect(resumed, isTrue);
    expect(await f.readAsString(), 'abcd');
    await downloadUpdate(
      MockClient((_) async => throw StateError('不应重新下载')),
      url,
      f,
      4,
      (_) {},
    );
  });
}
