import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shuiyuan_flow/forum_html.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuiyuan_flow/update_page.dart';

void main() {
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
        expect(await f.exists(), isFalse);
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
