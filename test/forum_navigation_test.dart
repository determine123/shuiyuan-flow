import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuiyuan_flow/app_state.dart';
import 'package:shuiyuan_flow/main.dart';

void main() {
  testWidgets('跨帖跳楼与分类筛选均留在应用内，返回保留原帖', (t) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(await SharedPreferences.getInstance());
    await t.pumpWidget(ShuiyuanApp(state: state));
    await t.pumpAndSettle();
    await t.tap(find.text('欢迎来到源流 · 让交流自然发生'));
    await t.pumpAndSettle();
    final original = t.state(find.byType(ThreadPage));
    await openForumLink(
      original.context,
      state,
      'https://shuiyuan.sjtu.edu.cn/t/topic/2/2',
    );
    await t.pumpAndSettle();
    expect(state.history.first.id, 2);
    expect(t.widget<ThreadPage>(find.byType(ThreadPage)).initialPostNumber, 2);
    expect(find.text('打开外部链接'), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(t.state(find.byType(ThreadPage)), same(original));
    await openForumLink(original.context, state, '/c/campus/1');
    await t.pumpAndSettle();
    final cards = t.widgetList<TopicCard>(find.byType(TopicCard));
    expect(cards, isNotEmpty);
    expect(cards.every((card) => card.topic.categoryId == 1), isTrue);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(t.state(find.byType(ThreadPage)), same(original));
  });
  testWidgets('发现页粘贴链接不产生搜索记录，跳楼可跨帖', (t) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(await SharedPreferences.getInstance());
    await t.pumpWidget(ShuiyuanApp(state: state));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const Key('search')),
      'https://shuiyuan.sjtu.edu.cn/t/topic/1/2',
    );
    await t.pump(const Duration(milliseconds: 500));
    expect(state.recentSearches, isEmpty);
    await t.tap(find.byTooltip('在源流打开'));
    await t.pumpAndSettle();
    expect(t.widget<ThreadPage>(find.byType(ThreadPage)).topic.id, 1);
    await t.tap(find.byTooltip('跳楼'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('jump-floor')), '/t/2/3');
    await t.tap(find.text('跳转'));
    await t.pumpAndSettle();
    expect(t.widget<ThreadPage>(find.byType(ThreadPage)).topic.id, 2);
  });
}
