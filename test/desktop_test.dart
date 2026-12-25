import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuiyuan_flow/app_state.dart';
import 'package:shuiyuan_flow/forum_api.dart';
import 'package:shuiyuan_flow/main.dart';
import 'package:shuiyuan_flow/models.dart';
import 'package:shuiyuan_flow/shortcuts.dart';

/// 记录 topics 调用次数，用于断言 Ctrl+R 真的触发了刷新。
class CountingRepository extends DemoRepository {
  int calls = 0;
  @override
  Future<List<Topic>> topics({
    int page = 0,
    int? categoryId,
    String query = '',
    String? tag,
    bool newest = false,
  }) {
    calls++;
    return super.topics(
      page: page,
      categoryId: categoryId,
      query: query,
      tag: tag,
    );
  }
}

void main() {
  Future<AppState> start(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
    ForumRepository? repo,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final state = AppState(
      await SharedPreferences.getInstance(),
      repository: repo ?? DemoRepository(),
    );
    addTearDown(state.dispose);
    await tester.pumpWidget(ShuiyuanApp(state: state));
    await tester.pumpAndSettle();
    return state;
  }

  Future<void> pressChord(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool meta = false,
  }) async {
    final modifier = meta
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(modifier);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(modifier);
    await tester.pumpAndSettle();
  }

  testWidgets('上下文栏仅在宽屏（≥1200）显示，并呈现站点概览与分类', (tester) async {
    await start(tester);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byKey(const Key('desktop-context-pane')), findsOneWidget);
    expect(find.text('站点概览'), findsOneWidget);
    expect(find.text('离线体验模式 · 当前内容均为虚构演示'), findsOneWidget);
    expect(find.text('连接方式：直连水源'), findsOneWidget);
    expect(find.text('不限分类'), findsOneWidget);
    expect(find.byKey(const ValueKey('context-category-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('context-tag-Flutter')), findsOneWidget);
    expect(find.text('打开过的话题会出现在这里，仅保存在本机。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('1100 宽度不显示上下文栏，保留扩展侧栏', (tester) async {
    await start(tester, size: const Size(1100, 800));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byKey(const Key('desktop-context-pane')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('手机宽度不显示上下文栏，保持底部导航', (tester) async {
    await start(tester, size: const Size(400, 850));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const Key('desktop-context-pane')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('上下文栏分类与标签联动发现流，选中态同步', (tester) async {
    final state = await start(tester);
    Finder checkIn(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byIcon(Icons.check_rounded),
    );

    // 分类：只保留「学习交流」下的两个话题。
    await tester.tap(find.byKey(const ValueKey('context-category-2')));
    await tester.pumpAndSettle();
    expect(find.text('分享我的课程笔记整理方法'), findsOneWidget);
    expect(find.text('图书馆自习的专注小技巧'), findsOneWidget);
    expect(find.text('秋日校园散步，你最喜欢哪条路线？'), findsNothing);
    expect(checkIn('context-category-2'), findsOneWidget);
    expect(checkIn('context-category-all'), findsNothing);

    // 标签：清空分类并复用发现页的标签胶囊状态。
    await tester.tap(find.byKey(const ValueKey('context-tag-Flutter')));
    await tester.pumpAndSettle();
    expect(find.text('用 Flutter 构建五端一致的阅读体验'), findsOneWidget);
    expect(find.text('分享我的课程笔记整理方法'), findsNothing);
    expect(checkIn('context-category-2'), findsNothing);
    // 横向筛选条较长，滚动到 Flutter 胶囊后确认与上下文栏共享选中态。
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('tag-chip-Flutter')),
      120,
      scrollable: find.descendant(
        of: find.byKey(const Key('feed-filters')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const ValueKey('tag-chip-Flutter')))
          .selected,
      isTrue,
    );

    // 从其他主页面点选分类：自动切回「发现」并应用筛选。
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.text('@离线体验'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('context-category-3')));
    await tester.pumpAndSettle();
    expect(find.text('@离线体验'), findsNothing);
    expect(find.text('用 Flutter 构建五端一致的阅读体验'), findsOneWidget);
    expect(find.text('秋日校园散步，你最喜欢哪条路线？'), findsNothing);
    expect(checkIn('context-category-3'), findsOneWidget);

    // 不限分类：回到完整演示列表（含顶部横幅）。
    await tester.tap(find.byKey(const ValueKey('context-category-all')));
    await tester.pumpAndSettle();
    expect(find.text('秋日校园散步，你最喜欢哪条路线？'), findsOneWidget);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);
    expect(checkIn('context-category-all'), findsOneWidget);

    // 最近浏览：记录后出现条目，点击可打开阅读页。
    await state.recordVisit(DemoRepository.demoTopics[1]);
    await tester.pumpAndSettle();
    final historyTile = find.byKey(const ValueKey('context-history-2'));
    expect(historyTile, findsOneWidget);
    await tester.ensureVisible(historyTile);
    await tester.pumpAndSettle();
    await tester.tap(historyTile);
    await tester.pumpAndSettle();
    expect(find.text('话题详情'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ctrl 组合键切换主页面、聚焦搜索并刷新发现流', (tester) async {
    final repo = CountingRepository();
    final state = await start(tester, repo: repo);
    expect(repo.calls, 1);
    expect(find.text('全部话题'), findsOneWidget);

    await pressChord(tester, LogicalKeyboardKey.digit2);
    expect(find.text('把值得重读的内容留在这里'), findsOneWidget);
    // 非发现页不触发刷新。
    await pressChord(tester, LogicalKeyboardKey.keyR);
    expect(repo.calls, 1);

    await pressChord(tester, LogicalKeyboardKey.digit3);
    expect(find.text('每个想法都值得留下'), findsOneWidget);

    await pressChord(tester, LogicalKeyboardKey.digit4);
    expect(find.text('@离线体验'), findsOneWidget);

    // 聚焦搜索：从其他主页面切回「发现」，焦点落到搜索框。
    await pressChord(tester, LogicalKeyboardKey.keyK);
    expect(find.text('全部话题'), findsOneWidget);
    final search = tester.widget<TextField>(find.byKey(const Key('search')));
    expect(search.focusNode!.hasFocus, isTrue);

    // 刷新：搜索框聚焦时 Ctrl+R 仍触发发现流刷新。
    await pressChord(tester, LogicalKeyboardKey.keyR);
    expect(repo.calls, 2);

    // Meta（⌘）绑定同样生效。
    await pressChord(tester, LogicalKeyboardKey.digit4);
    expect(find.text('@离线体验'), findsOneWidget);
    await pressChord(tester, LogicalKeyboardKey.keyK, meta: true);
    expect(find.text('全部话题'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('search')))
          .focusNode!
          .hasFocus,
      isTrue,
    );

    // 搜索词可正常输入，不被快捷键拦截。
    await tester.enterText(find.byKey(const Key('search')), 'Flutter');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('用 Flutter 构建五端一致的阅读体验'), findsOneWidget);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsNothing);
    expect(state.repository, same(repo));
    expect(tester.takeException(), isNull);
  });

  testWidgets('首页 Esc：搜索框内先清空搜索词，再取消焦点，其余情况不动作', (tester) async {
    await start(tester, size: const Size(400, 850));
    TextField field() =>
        tester.widget<TextField>(find.byKey(const Key('search')));

    // 停留在「发现」但搜索框未聚焦：Esc 不改变列表。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('全部话题'), findsOneWidget);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);

    // 输入搜索词：Esc 先清空并恢复完整列表，焦点保留在搜索框。
    await tester.tap(find.byKey(const Key('search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('search')), 'Flutter');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('用 Flutter 构建五端一致的阅读体验'), findsOneWidget);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(field().controller!.text, isEmpty);
    expect(field().focusNode!.hasFocus, isTrue);
    expect(find.text('用 Flutter 构建五端一致的阅读体验'), findsNothing);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);
    expect(find.byTooltip('清空搜索'), findsNothing);

    // 搜索词为空时再按 Esc：取消焦点，列表不变；之后 Esc 不再有动作。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(field().focusNode!.hasFocus, isFalse);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('全部话题'), findsOneWidget);

    // 防抖窗口内（搜索尚未触发）按 Esc 也会取消计时并清空。
    await tester.tap(find.byKey(const Key('search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('search')), 'Flutter');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(field().controller!.text, isEmpty);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('二级页面与弹层打开时首页快捷键让位，Esc 逐级返回', (tester) async {
    final state = await start(tester);
    await tester.tap(find.text('欢迎来到源流 · 让交流自然发生'));
    await tester.pumpAndSettle();
    expect(find.text('话题详情'), findsOneWidget);

    // 阅读页打开时 Ctrl+4 不应在背后切换主页面。
    await pressChord(tester, LogicalKeyboardKey.digit4);
    expect(find.text('话题详情'), findsOneWidget);
    expect(find.text('@离线体验'), findsNothing);

    // Esc 返回首页，仍停留在「发现」。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('话题详情'), findsNothing);
    expect(find.text('全部话题'), findsOneWidget);
    expect(find.text('@离线体验'), findsNothing);

    // 弹层：Esc 先关闭对话框，不影响所在主页面；弹层打开时 Ctrl+2 不切页。
    await state.saveDraft(
      const Draft(
        id: 'desktop-dialog-draft',
        title: '弹层守卫',
        body: '临时',
        categoryId: 1,
      ),
    );
    await pressChord(tester, LogicalKeyboardKey.digit3);
    expect(find.text('本地草稿'), findsOneWidget);
    await tester.tap(find.byTooltip('删除草稿'));
    await tester.pumpAndSettle();
    expect(find.text('删除这篇草稿？'), findsOneWidget);
    await pressChord(tester, LogicalKeyboardKey.digit2);
    expect(find.text('删除这篇草稿？'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('删除这篇草稿？'), findsNothing);
    expect(find.text('本地草稿'), findsOneWidget);
    expect(find.text('把值得重读的内容留在这里'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('编辑页 Esc：未修改直接返回，有改动先询问且再按 Esc 取消', (tester) async {
    final state = await start(tester, size: const Size(400, 850));

    // 未修改：Esc 直接返回。
    await tester.tap(find.byKey(const Key('compose')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('draft-title')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('draft-title')), findsNothing);
    expect(find.text('全部话题'), findsOneWidget);

    // 有改动：Esc 触发「保留这次编辑？」，再按 Esc 仅关闭询问。
    await tester.tap(find.byKey(const Key('compose')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('draft-title')), 'Esc 测试');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('保留这次编辑？'), findsOneWidget);
    expect(find.byKey(const Key('draft-title')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('保留这次编辑？'), findsNothing);
    expect(find.byKey(const Key('draft-title')), findsOneWidget);

    // 选择保存草稿后返回，草稿写入本机。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存草稿'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('draft-title')), findsNothing);
    expect(find.text('全部话题'), findsOneWidget);
    expect(state.drafts.single.title, 'Esc 测试');
    expect(tester.takeException(), isNull);
  });

  testWidgets('桌面平台展示搜索快捷键提示与设置页快捷操作，Esc 可返回', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await start(tester, size: const Size(400, 850));

      final hint = find.descendant(
        of: find.byKey(const Key('search')),
        matching: find.byType(KeyHint),
      );
      expect(hint, findsOneWidget);
      expect(
        find.descendant(of: hint, matching: find.text('Ctrl K')),
        findsOneWidget,
      );

      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('应用设置'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-help-card')), findsOneWidget);
      expect(find.text('快捷操作'), findsOneWidget);
      await tester.ensureVisible(find.text('聚焦搜索'));
      expect(find.text('Ctrl K'), findsOneWidget);
      expect(find.text('Ctrl 1–4'), findsOneWidget);
      expect(find.text('Ctrl R'), findsOneWidget);
      expect(find.text('刷新发现流'), findsOneWidget);
      expect(find.text('← / →'), findsOneWidget);
      expect(find.text('关闭弹层、返回上一页或退出搜索'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-help-card')), findsNothing);
      expect(find.text('@离线体验'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('移动端不展示键盘快捷键提示与设置说明', (tester) async {
    await start(tester, size: const Size(400, 850));
    expect(
      find.descendant(
        of: find.byKey(const Key('search')),
        matching: find.byType(KeyHint),
      ),
      findsNothing,
    );
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('应用设置'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shortcut-help-card')), findsNothing);
    expect(find.text('快捷操作'), findsNothing);
  });
}
