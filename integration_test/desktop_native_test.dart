import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuiyuan_flow/app_state.dart';
import 'package:shuiyuan_flow/forum_api.dart';
import 'package:shuiyuan_flow/main.dart';
import 'package:shuiyuan_flow/models.dart';

/// 在真实桌面宿主（Windows / Linux / macOS）上运行的集成测试：
/// 覆盖响应式骨架与宽屏上下文栏、原生键盘快捷键、搜索、分类、阅读、
/// 收藏、草稿、主题、快捷操作说明与外部链接确认。
///
/// 说明：2026-12-25 随界面刷新与桌面体验对齐更新，尚未在真实桌面宿主复跑，
/// 记录见 docs/NATIVE_VALIDATION.md。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// 发送主修饰键（macOS 用 ⌘，其余桌面用 Ctrl）组合键。
  Future<void> pressChord(WidgetTester tester, LogicalKeyboardKey key) async {
    final modifier = Platform.isMacOS
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(modifier);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(modifier);
    await tester.pumpAndSettle();
  }

  testWidgets('原生桌面启动、上下文栏、快捷键、输入、分类、阅读、收藏、草稿、主题与链接确认', (tester) async {
    expect(
      Platform.isWindows || Platform.isLinux || Platform.isMacOS,
      isTrue,
      reason: '必须在实际桌面 Flutter 后端运行，不能在组件尺寸模拟中宣称原生通过',
    );
    final state = AppState(await SharedPreferences.getInstance());
    final previousTheme = state.themeMode;
    final previousHistory = List<Topic>.from(state.history);
    final bookmarkedBefore = state.isBookmarked(
      DemoRepository.demoTopics.first,
    );
    final draftId =
        'native-desktop-qa-${DateTime.now().microsecondsSinceEpoch}';
    // 发现流文本限定在列表内查找，避免与宽屏上下文栏的「最近浏览」重名。
    Finder inFeed(String text) => find.descendant(
      of: find.byKey(const PageStorageKey<String>('shuiyuan-feed-list')),
      matching: find.text(text),
    );
    Finder filterChip(String label) => find.descendant(
      of: find.byKey(const Key('feed-filters')),
      matching: find.text(label),
    );
    try {
      await tester.pumpWidget(ShuiyuanApp(state: state));
      await tester.pumpAndSettle();
      expect(find.text('源流'), findsOneWidget);
      final size = MediaQuery.sizeOf(tester.element(find.byType(HomePage)));
      if (size.width >= 800) {
        expect(find.byType(NavigationRail), findsOneWidget);
      } else {
        expect(find.byType(NavigationBar), findsOneWidget);
      }

      // 宽屏上下文栏仅在 ≥1200px 出现，并与发现流共享分类 / 标签筛选。
      if (size.width >= 1200) {
        expect(find.byKey(const Key('desktop-context-pane')), findsOneWidget);
        expect(find.text('站点概览'), findsOneWidget);
        Future<void> tapPane(String key) async {
          final finder = find.byKey(ValueKey(key));
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        await tapPane('context-category-2');
        expect(inFeed('分享我的课程笔记整理方法'), findsOneWidget);
        expect(inFeed('秋日校园散步，你最喜欢哪条路线？'), findsNothing);
        await tapPane('context-tag-Flutter');
        expect(inFeed('用 Flutter 构建五端一致的阅读体验'), findsOneWidget);
        expect(inFeed('分享我的课程笔记整理方法'), findsNothing);
        await tapPane('context-category-all');
        expect(inFeed('秋日校园散步，你最喜欢哪条路线？'), findsOneWidget);
      } else {
        expect(find.byKey(const Key('desktop-context-pane')), findsNothing);
      }

      // 搜索、Tab 焦点遍历与清空。
      await tester.tap(find.byKey(const Key('search')));
      await tester.enterText(find.byKey(const Key('search')), 'Flutter');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(inFeed('用 Flutter 构建五端一致的阅读体验'), findsOneWidget);
      expect(inFeed('欢迎来到源流 · 让交流自然发生'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('清空搜索'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      // 分类筛选与重置。
      await tester.tap(filterChip('学习交流'));
      await tester.pumpAndSettle();
      expect(inFeed('分享我的课程笔记整理方法'), findsOneWidget);
      expect(inFeed('秋日校园散步，你最喜欢哪条路线？'), findsNothing);
      await tester.tap(filterChip('全部话题'));
      await tester.pumpAndSettle();
      expect(inFeed('欢迎来到源流 · 让交流自然发生'), findsOneWidget);

      // 阅读页：打开话题与收藏；二级页面打开时首页快捷键让位，Esc 返回。
      final firstTopic = inFeed('欢迎来到源流 · 让交流自然发生');
      await tester.ensureVisible(firstTopic);
      await tester.pumpAndSettle();
      await tester.tap(firstTopic);
      await tester.pumpAndSettle();
      expect(find.text('话题详情'), findsOneWidget);
      expect(find.text('源流体验官'), findsWidgets);
      if (!bookmarkedBefore) {
        await tester.tap(find.byTooltip('收藏话题'));
        await tester.pumpAndSettle();
      }
      await pressChord(tester, LogicalKeyboardKey.digit4);
      expect(find.text('话题详情'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('话题详情'), findsNothing);
      expect(find.byKey(const Key('search')), findsOneWidget);

      // 主页面快捷键：Ctrl/⌘ + 2 / 3 切到收藏与草稿，+ K 回到发现并聚焦搜索。
      await pressChord(tester, LogicalKeyboardKey.digit2);
      expect(find.text('我的收藏'), findsOneWidget);
      await state.saveDraft(
        Draft(
          id: draftId,
          title: 'Native desktop verification',
          body: 'Temporary native desktop QA draft.',
          categoryId: 1,
        ),
      );
      await pressChord(tester, LogicalKeyboardKey.digit3);
      expect(find.text('本地草稿'), findsOneWidget);
      expect(find.text('Native desktop verification'), findsOneWidget);
      await pressChord(tester, LogicalKeyboardKey.keyK);
      expect(find.byKey(const Key('feed-filters')), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('search')))
            .focusNode!
            .hasFocus,
        isTrue,
      );

      // 「我的」→ 应用设置：桌面平台展示「快捷操作」卡，主题切换、协议链接确认。
      await pressChord(tester, LogicalKeyboardKey.digit4);
      expect(find.byTooltip('应用设置'), findsOneWidget);
      await tester.tap(find.byTooltip('应用设置'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-help-card')), findsOneWidget);
      expect(find.text('快捷操作'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, '深色'));
      await tester.pumpAndSettle();
      expect(state.themeMode, ThemeMode.dark);
      final link = find.text('查看水源社区协议');
      await tester.scrollUntilVisible(
        link,
        160,
        scrollable: find.descendant(
          of: find.byType(SettingsRoute),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.text('打开外部链接'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      // Esc 从二级页面返回「我的」。
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('shortcut-help-card')), findsNothing);
      expect(find.byTooltip('应用设置'), findsOneWidget);

      final restored = AppState(await SharedPreferences.getInstance());
      expect(restored.drafts.any((d) => d.id == draftId), isTrue);
      expect(restored.themeMode, ThemeMode.dark);
      restored.dispose();
      expect(tester.takeException(), isNull);
    } finally {
      await state.deleteDraft(draftId);
      if (state.isBookmarked(DemoRepository.demoTopics.first) !=
          bookmarkedBefore) {
        await state.toggleBookmark(DemoRepository.demoTopics.first);
      }
      await state.clearHistory();
      for (final topic in previousHistory.reversed) {
        await state.recordVisit(topic);
      }
      await state.setTheme(previousTheme);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      state.dispose();
    }
  });
}
