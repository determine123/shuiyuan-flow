import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuiyuan_flow/app_state.dart';
import 'package:shuiyuan_flow/categories_page.dart';
import 'package:shuiyuan_flow/forum_api.dart';
import 'package:shuiyuan_flow/main.dart';
import 'package:shuiyuan_flow/markdown_preview.dart';
import 'package:shuiyuan_flow/models.dart';
import 'package:shuiyuan_flow/platform_ui.dart';

http.Response _jsonOk(Object data) => http.Response(
  jsonEncode(data),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<AppState> start(
    WidgetTester tester, {
    Size size = const Size(400, 850),
    ForumRepository? repo,
    Map<String, Object> initialPrefs = const {},
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(initialPrefs);
    final state = AppState(
      await SharedPreferences.getInstance(),
      repository: repo ?? DemoRepository(),
    );
    addTearDown(state.dispose);
    await tester.pumpWidget(ShuiyuanApp(state: state));
    await tester.pumpAndSettle();
    return state;
  }

  group('消息通知模型与接口', () {
    test('ForumNotification 兼容 Map 与字符串 data，清洗摘要 HTML 并映射类型', () {
      final mapItem = ForumNotification.fromJson({
        'id': 11,
        'notification_type': 2,
        'read': false,
        'topic_id': 42,
        'created_at': '2026-12-01T08:30:00Z',
        'data': {
          'topic_title': '测试话题',
          'display_username': '同学甲',
          'excerpt': '<p>你好 <strong>世界</strong></p>',
          'post_number': 3,
        },
      });
      expect(mapItem.id, 11);
      expect(mapItem.kindLabel, '回复了你');
      expect(mapItem.read, isFalse);
      expect(mapItem.topicId, 42);
      expect(mapItem.postNumber, 3);
      expect(mapItem.username, '同学甲');
      expect(mapItem.excerpt, '你好 世界');
      expect(mapItem.createdAt, isNotNull);

      final stringItem = ForumNotification.fromJson({
        'id': 12,
        'notification_type': 5,
        'data': jsonEncode({'topic_title': '字符串负载', 'post_number': 1}),
      });
      expect(stringItem.kindLabel, '赞了你的内容');
      expect(stringItem.title, '字符串负载');
      expect(stringItem.postNumber, 1);

      final brokenItem = ForumNotification.fromJson({
        'id': 13,
        'notification_type': 31,
        'data': '{不是合法json',
      });
      expect(brokenItem.kindLabel, '社区通知');
      expect(brokenItem.title, '');
    });

    test('DiscourseRepository.notifications 请求只读端点与授权头，代理改写路径', () async {
      final requests = <http.Request>[];
      Future<http.Response> handler(http.BaseRequest raw) async {
        final req = raw as http.Request;
        requests.add(req);
        return _jsonOk({
          'notifications': [
            {
              'id': 9,
              'notification_type': 1,
              'read': false,
              'topic_id': 7,
              'data': {'topic_title': '被提及', 'post_number': 2},
            },
          ],
        });
      }

      final direct = DiscourseRepository(
        apiKey: 'test-key',
        clientId: 'test-client',
        client: MockClient(handler),
      );
      final items = await direct.notifications();
      expect(items.single.title, '被提及');
      expect(items.single.postNumber, 2);
      expect(requests.single.method, 'GET');
      expect(requests.single.url.path, '/notifications.json');
      expect(requests.single.url.queryParameters['recent'], 'true');
      expect(requests.single.headers['User-Api-Key'], 'test-key');
      direct.close();

      final proxied = DiscourseRepository(
        apiKey: 'test-key',
        clientId: 'test-client',
        client: MockClient(handler),
        proxy: Uri.parse('https://flow.example.com'),
      );
      await proxied.notifications();
      expect(
        requests.last.url.toString(),
        'https://flow.example.com/api/discourse/notifications.json?recent=true',
      );
      expect(requests.last.headers['X-Shuiyuan-Key'], 'test-key');
      expect(requests.last.headers.containsKey('User-Api-Key'), isFalse);
      proxied.close();
    });

    test('DemoRepository 提供带话题跳转与纯公告两类虚构通知', () async {
      final items = await DemoRepository().notifications();
      expect(items.length, 4);
      expect(items.where((e) => e.topicId != null).length, 3);
      expect(items.last.topicId, isNull);
      expect(items.first.read, isFalse);
    });
  });

  group('实时预览 Markdown 子集安全渲染', () {
    test('标题、引用、列表、粗体与代码块正确转换', () {
      final html = markdownToPreviewHtml(
        '# 标题\n> 引用 **重点**\n- 第一项\n1. 有序项\n`a<b` 代码\n```\n<tag>\n```',
      );
      expect(html, contains('<h2>标题</h2>'));
      expect(html, contains('<blockquote>引用 <strong>重点</strong></blockquote>'));
      expect(html, contains('<ul><li>第一项</li></ul>'));
      expect(html, contains('<ol><li>有序项</li></ol>'));
      expect(html, contains('<code>a&lt;b</code>'));
      expect(html, contains('<pre><code>&lt;tag&gt;\n</code></pre>'));
    });

    test('原始 HTML 被转义，危险协议链接被降级为纯文本，空文本给提示', () {
      final html = markdownToPreviewHtml(
        '<script>alert(1)</script> [坏链接](javascript:alert(1)) [好链接](https://sjtu.edu.cn)',
      );
      expect(html, isNot(contains('<script>')));
      expect(html, contains('&lt;script&gt;'));
      expect(html, isNot(contains('href="javascript')));
      expect(html, contains('坏链接'));
      expect(html, contains('<a href="https://sjtu.edu.cn">好链接</a>'));
      expect(markdownToPreviewHtml('   '), contains('实时查看'));
    });
  });

  group('桌面与移动端自适应交互', () {
    testWidgets('宽屏内嵌阅读保留信息流，可通过关闭按钮与 Esc 退出并恢复上下文栏', (tester) async {
      await start(tester, size: const Size(1280, 800));
      expect(find.byKey(const Key('desktop-context-pane')), findsOneWidget);

      await tester.tap(find.text('秋日校园散步，你最喜欢哪条路线？'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('inline-thread-2')), findsOneWidget);
      expect(find.byTooltip('独立页面打开'), findsOneWidget);
      expect(find.byKey(const Key('desktop-context-pane')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('inline-thread-2')), findsNothing);
      expect(find.byKey(const Key('desktop-context-pane')), findsOneWidget);

      await tester.tap(find.text('用 Flutter 构建五端一致的阅读体验'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('inline-thread-4')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('inline-thread-4')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('板块导览支持分类卡片与热门标签联动发现流筛选', (tester) async {
      await start(tester, size: const Size(1280, 900));
      await tester.tap(find.byTooltip('板块导览'));
      await tester.pumpAndSettle();
      expect(find.byType(CategoriesPage), findsOneWidget);
      expect(find.text('热门标签'), findsOneWidget);

      await tester.tap(find.text('课程经验、选课攻略、自习与学术互助'));
      await tester.pumpAndSettle();
      expect(find.byType(CategoriesPage), findsNothing);
      expect(find.text('分享我的课程笔记整理方法'), findsOneWidget);
      expect(find.text('秋日校园散步，你最喜欢哪条路线？'), findsNothing);

      await tester.tap(find.byTooltip('板块导览'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('category-tag-Flutter')));
      await tester.pumpAndSettle();
      expect(find.text('用 Flutter 构建五端一致的阅读体验'), findsOneWidget);
      expect(find.text('分享我的课程笔记整理方法'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('消息动态支持未读筛选、本地已读标记、话题跳转与系统通知弹窗', (tester) async {
      await start(tester, size: const Size(400, 850));
      await tester.tap(find.byTooltip('消息动态'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('notification-101')), findsOneWidget);
      expect(find.byKey(const ValueKey('notification-103')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('activity-filter-1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('notification-101')), findsOneWidget);
      expect(find.byKey(const ValueKey('notification-103')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('notification-101')));
      await tester.pumpAndSettle();
      expect(find.byType(ThreadPage), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.byType(ThreadPage), findsNothing);

      await tester.tap(find.byKey(const ValueKey('activity-filter-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notification-104')));
      await tester.pumpAndSettle();
      expect(find.byType(ThreadPage), findsNothing);
      expect(find.text('知道了'), findsOneWidget);
      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();
      expect(find.text('知道了'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('紧凑信息流密度持久化到本机，排序菜单按浏览量重排', (tester) async {
      final state = await start(
        tester,
        initialPrefs: const {'compact_feed': true},
      );
      expect(state.compactFeed, isTrue);
      expect(find.byTooltip('切换为舒适密度'), findsOneWidget);

      await tester.tap(find.byTooltip('切换为舒适密度'));
      await tester.pumpAndSettle();
      expect(state.compactFeed, isFalse);
      expect(state.prefs.getBool('compact_feed'), isFalse);

      await tester.tap(find.byTooltip('信息流排序'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<int>, '浏览最多'));
      await tester.pumpAndSettle();

      final cards = tester
          .widgetList<TopicCard>(find.byType(TopicCard))
          .map((card) => card.topic.id)
          .take(2)
          .toList();
      expect(cards, [5, 2]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('窄屏编辑器通过预览与编辑正文按钮切换视图', (tester) async {
      await start(tester, size: const Size(400, 850));
      await tester.tap(find.byKey(const Key('compose')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('composer-preview')), findsNothing);
      await tester.enterText(
        find.byKey(const Key('draft-body')),
        '**预览标题** 测试',
      );
      await tester.tap(find.text('预览'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('composer-preview')), findsOneWidget);
      expect(find.byKey(const Key('draft-body')), findsNothing);
      await tester.tap(find.text('编辑正文'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('draft-body')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('桌面编辑器双栏并排显示正文与实时预览', (tester) async {
      await start(tester, size: const Size(1280, 850));
      await tester.tap(find.byKey(const Key('compose')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('draft-body')), findsOneWidget);
      expect(find.byKey(const Key('composer-preview')), findsOneWidget);
      expect(find.text('预览'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('iOS 平台下保持底部导航、回弹滚动物理与尖括号返回图标', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await start(tester, size: const Size(390, 844));
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(
          const FlowScrollBehavior().getPlatform(
            tester.element(find.byType(Scaffold).first),
          ),
          TargetPlatform.iOS,
        );
        expect(
          const FlowScrollBehavior().getScrollPhysics(
            tester.element(find.byType(Scaffold).first),
          ),
          isA<BouncingScrollPhysics>(),
        );

        await tester.tap(find.text('秋日校园散步，你最喜欢哪条路线？'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
