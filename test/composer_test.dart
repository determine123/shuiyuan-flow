import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuiyuan_flow/app_state.dart';
import 'package:shuiyuan_flow/forum_api.dart';
import 'package:shuiyuan_flow/main.dart';

void main() {
  Future<AppState> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final state = AppState(
      await SharedPreferences.getInstance(),
      repository: DemoRepository(),
    );
    addTearDown(state.dispose);
    await tester.pumpWidget(ShuiyuanApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('compose')));
    await tester.pumpAndSettle();
    return state;
  }

  TextEditingController bodyController(WidgetTester tester) =>
      tester.widget<TextField>(find.byKey(const Key('draft-body'))).controller!;

  testWidgets('编辑页 Markdown 工具栏：包裹选区、插入占位、逐行前缀与字数统计', (tester) async {
    await start(tester);
    expect(find.byKey(const Key('md-toolbar')), findsOneWidget);
    expect(find.text('0 字'), findsOneWidget);

    // 无选中时点击「粗体」插入占位文字并选中它，便于直接改写。
    await tester.tap(find.byKey(const Key('md-bold')));
    await tester.pumpAndSettle();
    expect(bodyController(tester).text, '**粗体文字**');
    expect(
      bodyController(tester).selection.textInside(bodyController(tester).text),
      '粗体文字',
    );
    expect(find.text('8 字'), findsOneWidget);

    // 选中已有文本后依次应用粗体、链接与引用。
    await tester.enterText(find.byKey(const Key('draft-body')), 'hello');
    await tester.pump();
    expect(find.text('5 字'), findsOneWidget);
    bodyController(tester).selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 5,
    );
    await tester.tap(find.byKey(const Key('md-bold')));
    await tester.pumpAndSettle();
    expect(bodyController(tester).text, '**hello**');
    expect(bodyController(tester).selection.baseOffset, 2);
    expect(bodyController(tester).selection.extentOffset, 7);
    expect(find.text('9 字'), findsOneWidget);

    await tester.tap(find.byKey(const Key('md-link')));
    await tester.pumpAndSettle();
    expect(bodyController(tester).text, '**[hello](https://)**');

    await tester.tap(find.byKey(const Key('md-quote')));
    await tester.pumpAndSettle();
    expect(bodyController(tester).text, '> **[hello](https://)**');
    expect(find.text('23 字'), findsOneWidget);

    // 多行文本：仅给光标所在行加列表前缀，其余行保持不变。
    await tester.enterText(find.byKey(const Key('draft-body')), '第一行\n第二行');
    await tester.pump();
    await tester.tap(find.byKey(const Key('md-list')));
    await tester.pumpAndSettle();
    expect(bodyController(tester).text, '第一行\n- 第二行');
    expect(find.text('9 字'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
