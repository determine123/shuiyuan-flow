import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuiyuan_flow/app_state.dart';
import 'package:shuiyuan_flow/forum_api.dart';
import 'package:shuiyuan_flow/main.dart';
import 'package:shuiyuan_flow/models.dart';

/// 带闸门的演示仓库：设置 [gate] 后 topics() 会挂起，直到测试放行。
class _GatedRepo extends DemoRepository {
  Completer<void>? gate;
  int calls = 0;
  @override
  Future<List<Topic>> topics({
    int page = 0,
    int? categoryId,
    String query = '',
    String? tag,
    bool newest = false,
  }) async {
    calls++;
    final pending = gate;
    if (pending != null) await pending.future;
    return super.topics(
      page: page,
      categoryId: categoryId,
      query: query,
      tag: tag,
    );
  }
}

/// 固定时间戳的话题列表：验证卡片按 last_posted_at / created_at 显示相对时间。
class _AgedRepo extends DemoRepository {
  @override
  Future<List<Topic>> topics({
    int page = 0,
    int? categoryId,
    String query = '',
    String? tag,
    bool newest = false,
  }) async {
    if (page > 0 || categoryId != null || tag != null || query.isNotEmpty) {
      return [];
    }
    return [
      Topic(
        id: 101,
        title: '两小时前更新的话题',
        categoryId: 1,
        lastPostedAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      Topic(
        id: 102,
        title: '三天前发布的话题',
        categoryId: 1,
        createdAt: DateTime.now().subtract(const Duration(days: 3)),
      ),
    ];
  }
}

Future<AppState> start(WidgetTester tester, {ForumRepository? repo}) async {
  tester.view.physicalSize = const Size(400, 850);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final state = AppState(
    await SharedPreferences.getInstance(),
    repository: repo,
  );
  addTearDown(state.dispose);
  await tester.pumpWidget(ShuiyuanApp(state: state));
  await tester.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('初次加载显示骨架占位，加载完成后替换为话题列表', (tester) async {
    final repo = _GatedRepo()..gate = Completer<void>();
    await start(tester, repo: repo);
    expect(find.byKey(const Key('feed-skeleton')), findsOneWidget);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsNothing);
    expect(find.byKey(const Key('feed-refreshing')), findsNothing);

    repo.gate!.complete();
    repo.gate = null;
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feed-skeleton')), findsNothing);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('刷新时保留现有列表，仅在顶部显示细进度条，完成后收起', (tester) async {
    final repo = _GatedRepo();
    await start(tester, repo: repo);
    expect(repo.calls, 1);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);

    repo.gate = Completer<void>();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(repo.calls, 2);
    expect(find.byKey(const Key('feed-skeleton')), findsNothing);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);
    expect(find.byKey(const Key('feed-refreshing')), findsOneWidget);

    repo.gate!.complete();
    repo.gate = null;
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feed-refreshing')), findsNothing);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('话题卡片按最后回复时间或发布时间展示相对时间', (tester) async {
    await start(tester, repo: _AgedRepo());
    expect(find.text('两小时前更新的话题'), findsOneWidget);
    expect(find.text('2 小时前'), findsOneWidget);
    expect(find.text('三天前发布的话题'), findsOneWidget);
    expect(find.text('3 天前'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('最近搜索：记录、去重、点选回填、清除与跨重启保留', (tester) async {
    final state = await start(tester);
    expect(find.byKey(const Key('recent-searches')), findsNothing);

    // 搜索「Flutter」：框内有内容时历史条不出现，防抖结束后关键词写入本机。
    await tester.tap(find.byKey(const Key('search')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('recent-searches')), findsNothing);
    await tester.enterText(find.byKey(const Key('search')), 'Flutter');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('用 Flutter 构建五端一致的阅读体验'), findsOneWidget);
    expect(state.recentSearches, ['Flutter']);
    expect(find.byKey(const Key('recent-searches')), findsNothing);

    // 清空搜索词：搜索框仍聚焦且未筛选，历史条展开并列出关键词。
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('recent-searches')), findsOneWidget);
    expect(find.byKey(const ValueKey('recent-search-Flutter')), findsOneWidget);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);

    // 再搜一个词后回到空搜索：最新的排在最前，并已写入本地偏好。
    await tester.enterText(find.byKey(const Key('search')), '笔记');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('分享我的课程笔记整理方法'), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(state.recentSearches, ['笔记', 'Flutter']);
    final restored = AppState(await SharedPreferences.getInstance());
    expect(restored.recentSearches, ['笔记', 'Flutter']);
    restored.dispose();

    // 点选历史关键词：回填搜索框并立即搜索，历史条收起，关键词移到最前。
    await tester.tap(find.byKey(const ValueKey('recent-search-Flutter')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(const Key('search')));
    expect(field.controller!.text, 'Flutter');
    expect(field.focusNode!.hasFocus, isFalse);
    expect(find.text('用 Flutter 构建五端一致的阅读体验'), findsOneWidget);
    expect(find.byKey(const Key('recent-searches')), findsNothing);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsNothing);
    expect(state.recentSearches, ['Flutter', '笔记']);

    // 清空搜索词后历史条再次展开；清除记录后本地关键词清空、历史条收起。
    await tester.tap(find.byKey(const Key('search')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('recent-searches')), findsOneWidget);
    expect(find.byKey(const ValueKey('recent-search-Flutter')), findsOneWidget);
    await tester.tap(find.byTooltip('清除搜索记录'));
    await tester.pumpAndSettle();
    expect(state.recentSearches, isEmpty);
    expect(find.byKey(const Key('recent-searches')), findsNothing);
    expect(find.byKey(const ValueKey('recent-search-Flutter')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
