import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuiyuan_flow/app_state.dart';
import 'package:shuiyuan_flow/app_theme.dart';
import 'package:shuiyuan_flow/christmas.dart';
import 'package:shuiyuan_flow/forum_api.dart';
import 'package:shuiyuan_flow/main.dart';

void main() {
  group('圣诞主题配色与季节扩展', () {
    test('浅色与深色节日配色覆盖主色、辅色、点缀色与背景', () {
      final light = buildShuiyuanTheme(Brightness.light, festive: true);
      expect(light.colorScheme.primary, const Color(0xFFB91C1C));
      expect(light.colorScheme.secondary, const Color(0xFF1F6B4A));
      expect(light.colorScheme.tertiary, const Color(0xFFA86E12));
      expect(light.scaffoldBackgroundColor, const Color(0xFFFBF5EE));
      expect(light.extension<ShuiyuanSeason>()?.festive, isTrue);

      final dark = buildShuiyuanTheme(Brightness.dark, festive: true);
      expect(dark.colorScheme.primary, const Color(0xFFFFB4A8));
      expect(dark.colorScheme.secondary, const Color(0xFF8FD9B0));
      expect(dark.colorScheme.tertiary, const Color(0xFFF4C764));
      expect(dark.scaffoldBackgroundColor, const Color(0xFF0B1612));
      expect(dark.extension<ShuiyuanSeason>()?.festive, isTrue);
    });

    test('关闭节日主题后回到源流经典墨绿配色', () {
      final light = buildShuiyuanTheme(Brightness.light);
      expect(light.colorScheme.primary, const Color(0xFF0B6E69));
      expect(light.scaffoldBackgroundColor, const Color(0xFFF5F4EF));
      expect(light.extension<ShuiyuanSeason>()?.festive, isFalse);

      final dark = buildShuiyuanTheme(Brightness.dark);
      expect(dark.colorScheme.primary, const Color(0xFF74D8CE));
      expect(dark.scaffoldBackgroundColor, const Color(0xFF0C1413));
      expect(dark.extension<ShuiyuanSeason>()?.festive, isFalse);

      const season = ShuiyuanSeason(festive: true);
      expect(season.copyWith(festive: false).festive, isFalse);
      expect(
        season.lerp(const ShuiyuanSeason(festive: false), 0.2).festive,
        isTrue,
      );
      expect(
        season.lerp(const ShuiyuanSeason(festive: false), 0.8).festive,
        isFalse,
      );
    });
  });

  group('节日主题开关与本地持久化', () {
    test('默认开启，切换后写入本地偏好并只通知一次', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = AppState(prefs, repository: DemoRepository());
      addTearDown(state.dispose);
      expect(state.festiveTheme, isTrue);
      expect(prefs.getBool('festive_theme'), isNull);

      var notified = 0;
      state.addListener(() => notified++);
      await state.setFestiveTheme(false);
      expect(state.festiveTheme, isFalse);
      expect(prefs.getBool('festive_theme'), isFalse);
      expect(notified, 1);

      await state.setFestiveTheme(false);
      expect(notified, 1);

      await state.setFestiveTheme(true);
      expect(state.festiveTheme, isTrue);
      expect(prefs.getBool('festive_theme'), isTrue);
      expect(notified, 2);
    });

    test('重建 AppState 时读取已保存的关闭状态', () async {
      SharedPreferences.setMockInitialValues({'festive_theme': false});
      final prefs = await SharedPreferences.getInstance();
      final state = AppState(prefs, repository: DemoRepository());
      addTearDown(state.dispose);
      expect(state.festiveTheme, isFalse);
    });
  });

  group('圣诞首页与装饰（Widget）', () {
    Future<AppState> start(
      WidgetTester tester, {
      Size size = const Size(1280, 800),
      Map<String, Object> initialPrefs = const {},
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
      SharedPreferences.setMockInitialValues(initialPrefs);
      final state = AppState(
        await SharedPreferences.getInstance(),
        repository: DemoRepository(),
      );
      addTearDown(state.dispose);
      await tester.pumpWidget(ShuiyuanApp(state: state));
      await tester.pumpAndSettle();
      return state;
    }

    testWidgets('宽屏默认圣诞主题：横幅、圣诞树、灯串、站点概览装饰齐全', (tester) async {
      await start(tester);
      final hero = find.byKey(const Key('christmas-hero'));
      expect(hero, findsOneWidget);
      expect(find.byType(ChristmasTree), findsOneWidget);
      expect(find.byType(GarlandLights), findsOneWidget);
      expect(find.byType(SnowfallBackdrop), findsWidgets);
      expect(find.byType(BrandMark), findsOneWidget);
      expect(find.text('MERRY CHRISTMAS · 圣诞快乐'), findsOneWidget);
      expect(find.text('离线演示 · 虚构内容'), findsOneWidget);
      expect(find.text('让交流，自然发生。'), findsOneWidget);
      expect(
        find.text('一处连接校园日常与奇思妙想的空间。\n以下内容为虚构演示，收藏与草稿保存在本机。'),
        findsOneWidget,
      );

      final context = tester.element(hero);
      expect(isFestiveTheme(context), isTrue);
      expect(Theme.of(context).colorScheme.primary, const Color(0xFFB91C1C));
      expect(
        Theme.of(context).scaffoldBackgroundColor,
        const Color(0xFFFBF5EE),
      );
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('desktop-context-pane')),
          matching: find.byIcon(Icons.park_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('desktop-context-pane')),
          matching: find.byType(Snowflake),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    for (final size in [
      const Size(360, 640),
      const Size(640, 360),
      const Size(1280, 800),
    ]) {
      testWidgets('圣诞主题首页 ${size.width}x${size.height} 无布局异常', (tester) async {
        await start(tester, size: size);
        expect(find.byKey(const Key('christmas-hero')), findsOneWidget);
        expect(find.byType(ChristmasTree), findsOneWidget);
        expect(find.text('让交流，自然发生。'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('窄屏使用短祝福语并保留圣诞树', (tester) async {
      await start(tester, size: const Size(400, 850));
      expect(find.text('圣诞快乐'), findsOneWidget);
      expect(find.text('MERRY CHRISTMAS · 圣诞快乐'), findsNothing);
      expect(find.byType(ChristmasTree), findsOneWidget);
      expect(find.text('离线演示 · 虚构内容'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320 宽 200% 字号下圣诞首页与「我的」不溢出，横幅收起圣诞树', (tester) async {
      await start(tester, size: const Size(320, 720), textScale: 2.0);
      expect(find.byKey(const Key('christmas-hero')), findsOneWidget);
      expect(find.byType(ChristmasTree), findsNothing);
      expect(find.text('圣诞快乐'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('深色模式下的圣诞主题使用深色节日配色', (tester) async {
      await start(tester, initialPrefs: const {'theme': 'dark'});
      final hero = find.byKey(const Key('christmas-hero'));
      expect(hero, findsOneWidget);
      final context = tester.element(hero);
      expect(Theme.of(context).brightness, Brightness.dark);
      expect(isFestiveTheme(context), isTrue);
      expect(Theme.of(context).colorScheme.primary, const Color(0xFFFFB4A8));
      expect(
        Theme.of(context).scaffoldBackgroundColor,
        const Color(0xFF0B1612),
      );
      expect(find.byType(ChristmasTree), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('收藏与草稿空状态使用圣诞花环装饰', (tester) async {
      await start(tester, size: const Size(400, 850));
      await tester.tap(find.text('收藏'));
      await tester.pumpAndSettle();
      expect(find.text('把值得重读的内容留在这里'), findsOneWidget);
      expect(find.byKey(const Key('festive-empty-art')), findsOneWidget);
      expect(find.byType(FestiveWreath), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('草稿'));
      await tester.pumpAndSettle();
      expect(find.text('每个想法都值得留下'), findsOneWidget);
      expect(find.byKey(const Key('festive-empty-art')), findsOneWidget);
      expect(find.byType(FestiveWreath), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('设置页关闭圣诞主题后回到经典首页，重启后保持关闭并可重新开启', (tester) async {
      final state = await start(tester, size: const Size(400, 850));

      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('应用设置'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('festive-theme-switch')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Switch>(find.byKey(const Key('festive-theme-switch')))
            .value,
        isTrue,
      );

      await tester.tap(find.byKey(const Key('festive-theme-switch')));
      await tester.pumpAndSettle();
      expect(state.festiveTheme, isFalse);
      expect(state.prefs.getBool('festive_theme'), isFalse);
      expect(
        tester
            .widget<Switch>(find.byKey(const Key('festive-theme-switch')))
            .value,
        isFalse,
      );
      final settingsContext = tester.element(
        find.byKey(const Key('festive-theme-switch')),
      );
      expect(isFestiveTheme(settingsContext), isFalse);
      expect(
        Theme.of(settingsContext).colorScheme.primary,
        const Color(0xFF0B6E69),
      );

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('christmas-hero')), findsNothing);
      expect(find.byType(ChristmasTree), findsNothing);
      expect(find.text('让交流，自然发生。'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 模拟重启：用同一份本地偏好重建状态与应用，经典主题保持生效。
      final restored = AppState(state.prefs, repository: DemoRepository());
      addTearDown(restored.dispose);
      expect(restored.festiveTheme, isFalse);
      await tester.pumpWidget(ShuiyuanApp(state: restored));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('christmas-hero')), findsNothing);
      expect(find.byType(ChristmasTree), findsNothing);

      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('应用设置'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('festive-theme-switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('festive-theme-switch')));
      await tester.pumpAndSettle();
      expect(restored.festiveTheme, isTrue);
      expect(state.prefs.getBool('festive_theme'), isTrue);

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('christmas-hero')), findsOneWidget);
      expect(find.byType(ChristmasTree), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('板块导览与消息动态在节日与经典主题间切换装饰和色板', (tester) async {
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'festive_theme': true});
      final prefs = await SharedPreferences.getInstance();
      final state = AppState(prefs, repository: DemoRepository());
      addTearDown(state.dispose);
      await tester.pumpWidget(ShuiyuanApp(state: state));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('板块导览'));
      await tester.pumpAndSettle();
      final garland = tester.widget<GarlandLights>(find.byType(GarlandLights));
      expect(garland.wireColor, isNotNull);
      expect(garland.bulbColors, isNotEmpty);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('消息动态'));
      await tester.pumpAndSettle();
      expect(find.byType(Snowflake), findsOneWidget);
      final mentionIcon = tester.widget<Icon>(
        find.byIcon(Icons.alternate_email_rounded),
      );
      final festiveScheme = Theme.of(tester.element(find.text('消息动态')))
          .colorScheme;
      expect(mentionIcon.color, festiveScheme.secondary);

      await state.setFestiveTheme(false);
      await tester.pumpAndSettle();
      expect(find.byType(Snowflake), findsNothing);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.alternate_email_rounded)).color,
        const Color(0xFF3B6FE0),
      );

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('板块导览'));
      await tester.pumpAndSettle();
      expect(find.byType(GarlandLights), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
