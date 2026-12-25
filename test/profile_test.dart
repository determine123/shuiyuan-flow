import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuiyuan_flow/app_state.dart';
import 'package:shuiyuan_flow/forum_api.dart';
import 'package:shuiyuan_flow/main.dart';
import 'package:shuiyuan_flow/models.dart';

const _jsonHeaders = {'content-type': 'application/json; charset=utf-8'};

void main() {
  group('模型与格式化', () {
    test('ForumUser 与 UserStats 解析容错', () {
      final u = ForumUser.fromJson({
        'username': 'alice',
        'name': ' 张三 ',
        'trust_level': 3,
        'avatar_template': '/user_avatar/sjtu/alice/{size}.png',
      });
      expect(u.displayName, '张三');
      expect(u.trustLevel, 3);
      expect(const ForumUser(username: 'bob').displayName, 'bob');

      final s = UserStats.fromJson({
        'days_visited': '53',
        'posts_read_count': 20000,
      });
      expect(s.daysVisited, 53);
      expect(s.postsRead, 20000);
      expect(s.likesReceived, 0);
      expect(UserStats.fromJson(const {}).likesGiven, 0);
    });

    test('头像地址与统计数字格式化', () {
      expect(
        avatarUrl('/user_avatar/sjtu/alice/{size}.png'),
        'https://shuiyuan.sjtu.edu.cn/user_avatar/sjtu/alice/120.png',
      );
      expect(
        avatarUrl('/user_avatar/sjtu/alice/{size}.png', size: 60),
        'https://shuiyuan.sjtu.edu.cn/user_avatar/sjtu/alice/60.png',
      );
      expect(
        avatarUrl('https://cdn.example.com/a/{size}.png'),
        'https://cdn.example.com/a/120.png',
      );
      expect(avatarUrl(''), isNull);
      expect(avatarUrl(null), isNull);
      expect(formatStat(0), '0');
      expect(formatStat(9999), '9999');
      expect(formatStat(10000), '1.0w');
      expect(formatStat(20000), '2.0w');
      expect(formatStat(20480), '2.0w');
    });
  });

  group('AppState · 浏览历史', () {
    test('去重置顶、上限 50 条并跨重启保存，可清空', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = AppState(prefs);
      final topics = List.generate(
        55,
        (i) => Topic(id: i + 1, title: '话题 ${i + 1}', categoryId: 1),
      );
      for (final t in topics) {
        await state.recordVisit(t);
      }
      expect(state.history.length, AppState.historyLimit);
      expect(state.history.first.id, 55);
      expect(state.history.last.id, 6);

      await state.recordVisit(topics[10]); // id 11
      expect(state.history.length, 50);
      expect(state.history.first.id, 11);
      expect(state.history.where((t) => t.id == 11).length, 1);

      final restored = AppState(prefs);
      expect(restored.history.length, 50);
      expect(restored.history.first.id, 11);
      expect(restored.history.first.title, '话题 11');

      await restored.clearHistory();
      expect(restored.history, isEmpty);
      final empty = AppState(prefs);
      expect(empty.history, isEmpty);
      empty.dispose();
      restored.dispose();
      state.dispose();
    });

    test('浏览历史同样按账号作用域隔离', () async {
      SharedPreferences.setMockInitialValues({
        'live-alice-history': jsonEncode([
          DemoRepository.demoTopics.first.toJson(),
        ]),
      });
      final state = AppState(await SharedPreferences.getInstance());
      expect(state.history, isEmpty);
      state.dispose();
    });
  });

  group('AppState · 联网个人数据', () {
    test('loadStats 读取 /u/<name>/summary.json，不可用时标记且不重复请求', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var calls = 0;
      var status = 200;
      final repo = DiscourseRepository(
        apiKey: 'k',
        clientId: 'c',
        client: MockClient((request) async {
          calls += 1;
          expect(request.url.path, '/u/alice/summary.json');
          if (status != 200) return http.Response('{}', status, headers: _jsonHeaders);
          return http.Response(
            jsonEncode({
              'user_summary': {
                'days_visited': 53,
                'posts_read_count': 20000,
                'likes_received': 160,
                'likes_given': 158,
              },
            }),
            200,
            headers: _jsonHeaders,
          );
        }),
      );
      final live = AppState(prefs, repository: repo)..username = 'alice';
      await live.loadStats();
      expect(live.stats?.daysVisited, 53);
      expect(live.stats?.postsRead, 20000);
      expect(live.stats?.likesReceived, 160);
      expect(live.stats?.likesGiven, 158);
      expect(live.statsUnavailable, isFalse);
      expect(live.statsLoading, isFalse);
      expect(calls, 1);

      await live.loadStats(); // 已有结果不再请求
      expect(calls, 1);
      live.dispose();

      status = 404;
      var calls2 = 0;
      final repo2 = DiscourseRepository(
        apiKey: 'k',
        clientId: 'c',
        client: MockClient((request) async {
          calls2 += 1;
          if (status != 200) {
            return http.Response('{}', status, headers: _jsonHeaders);
          }
          return http.Response(
            jsonEncode({
              'user_summary': {'days_visited': 7},
            }),
            200,
            headers: _jsonHeaders,
          );
        }),
      );
      final live2 = AppState(prefs, repository: repo2)..username = 'alice';
      await live2.loadStats();
      expect(live2.stats, isNull);
      expect(live2.statsUnavailable, isTrue);
      expect(live2.statsLoading, isFalse);
      await live2.loadStats(); // 未 force 不重试
      expect(calls2, 1);
      status = 200;
      await live2.loadStats(force: true); // force 重试成功
      expect(calls2, 2);
      expect(live2.statsUnavailable, isFalse);
      expect(live2.stats?.daysVisited, 7);
      live2.dispose();
    });

    test('退出账号先撤销密钥；撤销失败时保留本机凭据与登录状态', () async {
      SharedPreferences.setMockInitialValues({'live_mode': true});
      FlutterSecureStorage.setMockInitialValues({
        'shuiyuan_api_key': 'k',
        'shuiyuan_client_id': 'c',
      });
      final prefs = await SharedPreferences.getInstance();
      final requests = <http.Request>[];
      var revokeStatus = 500;
      final repo = DiscourseRepository(
        apiKey: 'k',
        clientId: 'c',
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('{}', revokeStatus, headers: _jsonHeaders);
        }),
      );
      final state = AppState(prefs, repository: repo)..username = 'alice';

      await expectLater(state.disconnect(), throwsA(isA<ForumException>()));
      expect(identical(state.repository, repo), isTrue);
      expect(state.username, 'alice');
      expect(await state.secureStorage.read(key: 'shuiyuan_api_key'), 'k');
      expect(await state.secureStorage.read(key: 'shuiyuan_client_id'), 'c');
      expect(prefs.getBool('live_mode'), true);

      revokeStatus = 200;
      await state.disconnect();
      expect(state.repository.isDemo, isTrue);
      expect(state.username, isNull);
      expect(state.user, isNull);
      expect(await state.secureStorage.read(key: 'shuiyuan_api_key'), isNull);
      expect(await state.secureStorage.read(key: 'shuiyuan_client_id'), isNull);
      expect(prefs.getBool('live_mode'), false);
      expect(requests, hasLength(2));
      expect(requests.every((r) => r.method == 'POST'), isTrue);
      expect(requests.every((r) => r.url.path == '/user-api-key/revoke'), isTrue);
      expect(requests.every((r) => r.headers['User-Api-Key'] == 'k'), isTrue);
      state.dispose();
    });
  });

  group('「我的」页（Widget）', () {
    Future<AppState> startApp(
      WidgetTester tester, {
      Size size = const Size(400, 850),
      AppState? state,
      double textScale = 1.0,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      if (textScale != 1.0) {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      final AppState app;
      if (state == null) {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        app = AppState(await SharedPreferences.getInstance());
      } else {
        app = state;
      }
      await tester.pumpWidget(ShuiyuanApp(state: app));
      await tester.pumpAndSettle();
      return app;
    }

    // 中文界面下返回按钮的 tooltip 是「返回」，tester.pageBack() 只认英文/ Cupertino 返回键。
    Future<void> goBack(WidgetTester tester) async {
      await tester.tap(find.byTooltip('返回').last);
      await tester.pumpAndSettle();
    }

    testWidgets('离线演示：账号、虚构统计、快捷入口与底部提示', (tester) async {
      await startApp(tester);
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();

      expect(find.text('@离线体验'), findsOneWidget);
      expect(find.text('L3'), findsOneWidget);
      expect(find.text('正在做什么？离线体验中，内容只保存在本机'), findsOneWidget);
      for (final label in ['访问天数', '已读帖子', '获赞', '送赞']) {
        expect(find.text(label), findsOneWidget);
      }
      for (final value in ['8', '24', '16', '9']) {
        expect(find.text(value), findsOneWidget);
      }
      expect(find.text('以上为虚构演示数据'), findsOneWidget);
      expect(find.text('离线体验模式 · 未登录社区账号'), findsOneWidget);
      expect(find.byKey(const Key('logout')), findsNothing);
      for (final label in [
        '我的话题',
        '我的书签',
        '我的草稿',
        '浏览历史',
        '应用设置',
        '社区连接',
        '隐私与开源许可',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // 顶栏状态标签 + 头像区昵称 + “社区连接”行尾各一个「离线体验」
      expect(find.text('离线体验'), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });

    for (final size in [
      const Size(360, 640),
      const Size(640, 360),
      const Size(1280, 800),
    ]) {
      testWidgets('「我的」页 ${size.width}x${size.height} 无布局异常', (tester) async {
        await startApp(tester, size: size);
        await tester.tap(find.text('我的'));
        await tester.pumpAndSettle();
        expect(find.text('@离线体验'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (size.width >= 800) {
          expect(find.byType(NavigationRail), findsOneWidget);
        }
      });
    }

    testWidgets('我的话题展示虚构演示话题，打开后记入浏览历史', (tester) async {
      final state = await startApp(tester);
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('我的话题'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, '我的话题'), findsOneWidget);
      expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);
      expect(find.text('分享我的课程笔记整理方法'), findsOneWidget);
      expect(find.text('秋日校园散步，你最喜欢哪条路线？'), findsNothing);
      expect(state.history, isEmpty);

      await tester.tap(find.text('分享我的课程笔记整理方法'));
      await tester.pumpAndSettle();
      expect(find.text('源流体验官'), findsOneWidget);
      expect(state.history.single.id, 3);

      await goBack(tester);
      await goBack(tester);
      expect(find.text('@离线体验'), findsOneWidget);
    });

    testWidgets('我的书签与我的草稿直接切换对应标签页', (tester) async {
      final state = await startApp(tester);
      await state.toggleBookmark(DemoRepository.demoTopics[1]);
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('我的书签'));
      await tester.pumpAndSettle();
      expect(find.text('我的收藏'), findsOneWidget);
      expect(find.text('秋日校园散步，你最喜欢哪条路线？'), findsOneWidget);

      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('我的草稿'));
      await tester.pumpAndSettle();
      expect(find.text('每个想法都值得留下'), findsOneWidget);
      expect(find.text('@离线体验'), findsNothing);
    });

    testWidgets('浏览历史按最近阅读排序，可重新打开并清空', (tester) async {
      final state = await startApp(tester);
      await state.recordVisit(DemoRepository.demoTopics[1]); // id 2
      await state.recordVisit(DemoRepository.demoTopics[3]); // id 4
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('浏览历史'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, '浏览历史'), findsOneWidget);
      expect(find.text('最近阅读 2 条 · 仅保存在本机'), findsOneWidget);
      final firstCardY = tester.getTopLeft(find.text('用 Flutter 构建五端一致的阅读体验')).dy;
      final secondCardY = tester.getTopLeft(find.text('秋日校园散步，你最喜欢哪条路线？')).dy;
      expect(firstCardY, lessThan(secondCardY));

      // 重新打开较早的话题后，它应排到最前
      await tester.tap(find.text('秋日校园散步，你最喜欢哪条路线？'));
      await tester.pumpAndSettle();
      expect(find.text('源流体验官'), findsOneWidget);
      expect(state.history.first.id, 2);
      await goBack(tester);
      expect(find.text('最近阅读 2 条 · 仅保存在本机'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('秋日校园散步，你最喜欢哪条路线？')).dy,
        lessThan(tester.getTopLeft(find.text('用 Flutter 构建五端一致的阅读体验')).dy),
      );

      await tester.tap(find.text('清空'));
      await tester.pumpAndSettle();
      expect(find.text('清空浏览历史？'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '清空'));
      await tester.pumpAndSettle();
      expect(state.history, isEmpty);
      expect(find.text('还没有阅读记录'), findsOneWidget);
      expect(find.text('清空'), findsNothing);
    });

    testWidgets('应用设置作为「我的」子页打开，可切换主题与内容字号', (tester) async {
      final state = await startApp(tester);
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('应用设置'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, '应用设置'), findsOneWidget);
      expect(find.text('让源流更适合你'), findsOneWidget);
      expect(find.text('当前为离线体验，未连接真实社区。'), findsOneWidget);

      await tester.tap(find.text('深色'));
      await tester.pumpAndSettle();
      expect(state.themeMode, ThemeMode.dark);

      // 内容字号：默认「标准」，点选「特大」后立即写入状态与本地偏好。
      const standardKey = ValueKey('content-scale-standard');
      const xlargeKey = ValueKey('content-scale-xlarge');
      await tester.ensureVisible(find.byKey(xlargeKey));
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(find.byKey(standardKey)).selected, isTrue);
      expect(tester.widget<ChoiceChip>(find.byKey(xlargeKey)).selected, isFalse);

      await tester.tap(find.byKey(xlargeKey));
      await tester.pumpAndSettle();
      expect(state.contentScale, 1.3);
      expect(state.prefs.getDouble('content_scale'), 1.3);
      expect(tester.widget<ChoiceChip>(find.byKey(xlargeKey)).selected, isTrue);
      expect(tester.widget<ChoiceChip>(find.byKey(standardKey)).selected, isFalse);

      // 「大」档 1.15 倍；非法档位被忽略。
      await tester.tap(find.byKey(const ValueKey('content-scale-large')));
      await tester.pumpAndSettle();
      expect(state.contentScale, 1.15);
      await state.setContentScale(2.0);
      expect(state.contentScale, 1.15);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320 宽度 200% 字体下「我的」页与子页不溢出', (tester) async {
      final state = await startApp(
        tester,
        size: const Size(320, 720),
        textScale: 2.0,
      );
      await state.recordVisit(DemoRepository.demoTopics[3]);
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final historyTile = find.text('浏览历史');
      await tester.scrollUntilVisible(
        historyTile,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(historyTile);
      await tester.pumpAndSettle();
      expect(find.text('最近阅读 1 条 · 仅保存在本机'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('联网：读取统计、退出先撤销密钥，失败保留凭据，重试成功回到离线体验', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'live_mode': true});
      FlutterSecureStorage.setMockInitialValues({
        'shuiyuan_api_key': 'k',
        'shuiyuan_client_id': 'c',
      });
      final prefs = await SharedPreferences.getInstance();
      final requests = <http.Request>[];
      var revokeStatus = 500;
      final repo = DiscourseRepository(
        apiKey: 'k',
        clientId: 'c',
        client: MockClient((request) async {
          requests.add(request);
          if (request.url.path == '/u/alice/summary.json') {
            return http.Response(
              jsonEncode({
                'user_summary': {
                  'days_visited': 53,
                  'posts_read_count': 20000,
                  'likes_received': 160,
                  'likes_given': 158,
                },
              }),
              200,
              headers: _jsonHeaders,
            );
          }
          if (request.url.path == '/user-api-key/revoke') {
            return http.Response('{}', revokeStatus, headers: _jsonHeaders);
          }
          return http.Response('{}', 404, headers: _jsonHeaders);
        }),
      );
      final state = AppState(prefs, repository: repo)
        ..username = 'alice'
        ..user = const ForumUser(username: 'alice', name: '张三', trustLevel: 3);
      await startApp(tester, state: state);
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();

      expect(find.text('张三'), findsOneWidget);
      expect(find.text('@alice'), findsOneWidget);
      expect(find.text('L3'), findsOneWidget);
      expect(find.text('53'), findsOneWidget);
      expect(find.text('2.0w'), findsOneWidget);
      expect(find.text('160'), findsOneWidget);
      expect(find.text('158'), findsOneWidget);
      expect(find.text('已连接水源社区 · 浏览记录只保存在本机'), findsOneWidget);
      expect(find.text('以上为虚构演示数据'), findsNothing);
      expect(
        requests.where((r) => r.url.path == '/u/alice/summary.json').length,
        1,
      );

      // 第一次退出：撤销返回 500，保留本机凭据并提示
      await tester.tap(find.byKey(const Key('logout')));
      await tester.pumpAndSettle();
      expect(find.text('退出当前账号？'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '退出'));
      await tester.pumpAndSettle();
      expect(find.textContaining('本机凭据已保留'), findsOneWidget);
      expect(identical(state.repository, repo), isTrue);
      expect(await state.secureStorage.read(key: 'shuiyuan_api_key'), 'k');

      // 等提示条自动消失，避免它遮住底部的退出按钮
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.textContaining('本机凭据已保留'), findsNothing);

      // 第二次退出：撤销成功，清除凭据并回到离线体验
      revokeStatus = 200;
      await tester.tap(find.byKey(const Key('logout')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '退出'));
      await tester.pumpAndSettle();
      expect(state.repository.isDemo, isTrue);
      expect(find.text('@离线体验'), findsOneWidget);
      expect(find.text('离线体验模式 · 未登录社区账号'), findsOneWidget);
      final revokes = requests
          .where((r) => r.url.path == '/user-api-key/revoke')
          .toList();
      expect(revokes, hasLength(2));
      expect(revokes.every((r) => r.method == 'POST'), isTrue);
      expect(revokes.every((r) => r.headers['User-Api-Key'] == 'k'), isTrue);
    });

    testWidgets('联网：站点未开放统计时显示占位与重试', (tester) async {
      SharedPreferences.setMockInitialValues({'live_mode': true});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var summaryStatus = 404;
      final repo = DiscourseRepository(
        apiKey: 'k',
        clientId: 'c',
        client: MockClient((request) async {
          if (request.url.path == '/u/alice/summary.json' && summaryStatus == 200) {
            return http.Response(
              jsonEncode({
                'user_summary': {'days_visited': 7},
              }),
              200,
              headers: _jsonHeaders,
            );
          }
          return http.Response('{}', summaryStatus, headers: _jsonHeaders);
        }),
      );
      final state = AppState(prefs, repository: repo)
        ..username = 'alice'
        ..user = const ForumUser(username: 'alice', name: '张三', trustLevel: 3);
      await startApp(tester, state: state);
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();

      expect(find.text('暂未获取到社区统计'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(4));
      expect(find.text('重试'), findsOneWidget);

      summaryStatus = 200;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('暂未获取到社区统计'), findsNothing);
      expect(find.text('7'), findsOneWidget);
    });
  });
}
