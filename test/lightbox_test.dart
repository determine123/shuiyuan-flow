import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuiyuan_flow/lightbox.dart';

/// 打开灯箱：先渲染一个带按钮的宿主页面，点击按钮后推入灯箱路由。
Future<void> openLightbox(
  WidgetTester tester,
  List<LightboxImage> images, {
  int initialIndex = 0,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => openImageLightbox(
                context,
                images,
                initialIndex: initialIndex,
              ),
              child: const Text('打开灯箱'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开灯箱'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('多图灯箱显示页码与说明文字，图片加载失败给出占位并可关闭', (tester) async {
    await openLightbox(tester, const [
      LightboxImage('https://example.com/a.png', alt: '示意图一'),
      LightboxImage('https://example.com/b.png', alt: '示意图二'),
    ]);

    expect(find.byKey(const Key('image-lightbox')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('lightbox-counter'))).data,
      '1 / 2',
    );
    expect(find.text('示意图一'), findsOneWidget);
    // 测试环境网络图片必然失败，应展示占位文案而不是抛异常。
    expect(find.text('图片加载失败'), findsOneWidget);
    expect(find.byKey(const Key('lightbox-retry')), findsOneWidget);
    expect(find.byKey(const Key('lightbox-prev')), findsOneWidget);
    expect(find.byKey(const Key('lightbox-next')), findsOneWidget);

    await tester.tap(find.byKey(const Key('lightbox-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('image-lightbox')), findsNothing);
    expect(find.text('打开灯箱'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('下一张 / 上一张循环切换，initialIndex 定位到指定图片', (tester) async {
    await openLightbox(tester, const [
      LightboxImage('https://example.com/a.png', alt: '示意图一'),
      LightboxImage('https://example.com/b.png', alt: '示意图二'),
      LightboxImage('https://example.com/c.png', alt: '示意图三'),
    ], initialIndex: 1);
    String counter() =>
        tester.widget<Text>(find.byKey(const Key('lightbox-counter'))).data!;

    expect(counter(), '2 / 3');
    expect(find.text('示意图二'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lightbox-next')));
    await tester.pumpAndSettle();
    expect(counter(), '3 / 3');
    expect(find.text('示意图三'), findsOneWidget);

    // 末张再点下一张回到第一张。
    await tester.tap(find.byKey(const Key('lightbox-next')));
    await tester.pumpAndSettle();
    expect(counter(), '1 / 3');
    expect(find.text('示意图一'), findsOneWidget);

    // 第一张点上一张跳到末张。
    await tester.tap(find.byKey(const Key('lightbox-prev')));
    await tester.pumpAndSettle();
    expect(counter(), '3 / 3');

    // 左右滑动同样切换（超半屏才会翻页）。
    await tester.drag(find.byType(PageView), const Offset(520, 0));
    await tester.pumpAndSettle();
    expect(counter(), '2 / 3');
    expect(tester.takeException(), isNull);
  });

  testWidgets('单图不显示切换按钮；越界的 initialIndex 被收敛到合法范围', (tester) async {
    await openLightbox(tester, const [
      LightboxImage('https://example.com/only.png'),
    ]);
    expect(
      tester.widget<Text>(find.byKey(const Key('lightbox-counter'))).data,
      '1 / 1',
    );
    expect(find.byKey(const Key('lightbox-prev')), findsNothing);
    expect(find.byKey(const Key('lightbox-next')), findsNothing);

    // 重新打开，测试越界下标。
    await tester.tap(find.byKey(const Key('lightbox-close')));
    await tester.pumpAndSettle();
    await openLightbox(tester, const [
      LightboxImage('https://example.com/a.png'),
      LightboxImage('https://example.com/b.png'),
    ], initialIndex: 99);
    expect(
      tester.widget<Text>(find.byKey(const Key('lightbox-counter'))).data,
      '2 / 2',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('空列表不打开灯箱', (tester) async {
    await openLightbox(tester, const []);
    expect(find.byKey(const Key('image-lightbox')), findsNothing);
    expect(find.text('打开灯箱'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('双击图片在原始比例与放大间切换，放大后才允许拖动', (tester) async {
    await openLightbox(tester, const [
      LightboxImage('https://example.com/a.png', alt: '示意图'),
    ]);
    final viewer = find.byType(InteractiveViewer).first;
    expect(tester.widget<InteractiveViewer>(viewer).panEnabled, isFalse);

    final center = tester.getCenter(find.byType(PageView));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(tester.widget<InteractiveViewer>(viewer).panEnabled, isTrue);
    final zoomed = tester.widget<InteractiveViewer>(viewer);
    expect(zoomed.transformationController!.value.getMaxScaleOnAxis(),
        greaterThan(2));

    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(tester.widget<InteractiveViewer>(viewer).panEnabled, isFalse);
    expect(
      tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!
          .value
          .getMaxScaleOnAxis(),
      closeTo(1, 0.01),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('键盘左右键循环切换灯箱图片，Esc 关闭灯箱', (tester) async {
    await openLightbox(tester, const [
      LightboxImage('https://example.com/a.png', alt: '示意图一'),
      LightboxImage('https://example.com/b.png', alt: '示意图二'),
    ]);
    String counter() => tester
        .widget<Text>(find.byKey(const Key('lightbox-counter')))
        .data!;
    expect(counter(), '1 / 2');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(counter(), '2 / 2');
    expect(find.text('示意图二'), findsOneWidget);

    // 末张继续向右回到第一张。
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(counter(), '1 / 2');

    // 第一张向左跳到末张。
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(counter(), '2 / 2');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('image-lightbox')), findsNothing);
    expect(find.text('打开灯箱'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
