import 'package:flutter_test/flutter_test.dart';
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
}
