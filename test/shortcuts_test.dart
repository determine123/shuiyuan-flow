import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuiyuan_flow/shortcuts.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('桌面平台判定与修饰键文案', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(desktopShortcutsPlatform, isTrue);
    expect(primaryModifierLabel, 'Ctrl');
    expect(shortcutKeysLabel('K'), 'Ctrl K');
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(desktopShortcutsPlatform, isTrue);
    expect(shortcutKeysLabel('1–4'), 'Ctrl 1–4');
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(desktopShortcutsPlatform, isTrue);
    expect(shortcutKeysLabel('K'), '⌘K');
    expect(shortcutKeysLabel('1–4'), '⌘1–4');
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(desktopShortcutsPlatform, isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(desktopShortcutsPlatform, isFalse);
  });

  test('外壳快捷键绑定覆盖搜索、刷新、四个主页面与 Esc（Ctrl 与 Meta 双绑）', () {
    final log = <String>[];
    final bindings = appShortcutBindings(
      focusSearch: () => log.add('search'),
      selectTab: (i) => log.add('tab$i'),
      refresh: () => log.add('refresh'),
      dismiss: () => log.add('dismiss'),
    );
    final activators = bindings.keys.cast<SingleActivator>().toList();
    SingleActivator find(
      LogicalKeyboardKey key, {
      bool control = false,
      bool meta = false,
    }) => activators.singleWhere(
      (a) =>
          a.trigger == key &&
          a.control == control &&
          a.meta == meta &&
          !a.shift &&
          !a.alt,
    );

    expect(activators.length, 21);
    bindings[find(LogicalKeyboardKey.escape)]!();
    expect(log, ['dismiss']);
    log.clear();

    for (final key in [LogicalKeyboardKey.keyK, LogicalKeyboardKey.keyR]) {
      for (final control in [true, false]) {
        final activator = find(key, control: control, meta: !control);
        bindings[activator]!();
      }
    }
    expect(log, ['search', 'search', 'refresh', 'refresh']);
    log.clear();

    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ];
    const numpad = [
      LogicalKeyboardKey.numpad1,
      LogicalKeyboardKey.numpad2,
      LogicalKeyboardKey.numpad3,
      LogicalKeyboardKey.numpad4,
    ];
    for (var i = 0; i < 4; i++) {
      bindings[find(digits[i], control: true)]!();
      bindings[find(numpad[i], meta: true)]!();
    }
    expect(log, [
      'tab0',
      'tab0',
      'tab1',
      'tab1',
      'tab2',
      'tab2',
      'tab3',
      'tab3',
    ]);
  });

  test('设置页快捷操作清单与二级页面路由配置', () {
    final entries = shortcutHelpEntries();
    expect(entries.map((e) => e.keys), [
      'Ctrl K',
      'Ctrl 1–4',
      'Ctrl R',
      'Esc',
      '← / →',
    ]);
    expect(entries.map((e) => e.action).toList(), [
      '聚焦搜索',
      '切换 发现 / 收藏 / 草稿 / 我的',
      '刷新发现流',
      '关闭弹层、返回上一页或退出搜索',
      '图片灯箱切换上一张 / 下一张',
    ]);
    final route = appRoute<void>((_) => const SizedBox());
    expect(route.barrierDismissible, isTrue);
  });
}
