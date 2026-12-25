import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 是否运行在带物理键盘与指针的桌面平台（Windows / macOS / Linux）。
///
/// 仅用于决定是否展示键盘提示与「快捷操作」说明，不改变布局与数据逻辑。
bool get desktopShortcutsPlatform => switch (defaultTargetPlatform) {
  TargetPlatform.windows ||
  TargetPlatform.macOS ||
  TargetPlatform.linux => true,
  _ => false,
};

/// 主修饰键在提示文案里的写法：macOS 用 ⌘，其余平台写 Ctrl。
String get primaryModifierLabel =>
    defaultTargetPlatform == TargetPlatform.macOS ? '⌘' : 'Ctrl';

/// 组合键提示文案：macOS 连写（⌘K），其余平台以空格分隔（Ctrl K）。
String shortcutKeysLabel(String keyLabel) {
  final modifier = primaryModifierLabel;
  return modifier == '⌘' ? '$modifier$keyLabel' : '$modifier $keyLabel';
}

/// 主修饰键快捷键：同时绑定 Ctrl 与 Meta，兼顾各桌面系统与外接键盘。
///
/// 说明：Flutter 的 [SingleActivator] 不重写 `==`，因此不去重，直接按顺序匹配。
List<SingleActivator> primaryActivators(
  LogicalKeyboardKey key, {
  bool shift = false,
}) => [
  SingleActivator(key, control: true, shift: shift),
  SingleActivator(key, meta: true, shift: shift),
];

/// 应用外壳快捷键：聚焦搜索、切换四个主页面、刷新发现流，以及 Esc 返回 / 关闭弹层 / 退出搜索。
///
/// 挂在 Navigator 之上，因此在文本输入框聚焦时也先于框架默认快捷键收到 Esc；
/// 由 [dismiss] 统一处理：有弹层或二级页面时走 `Navigator.maybePop`（同样尊重编辑页的未保存确认），
/// 已在首页时再交给首页处理搜索框。
Map<ShortcutActivator, VoidCallback> appShortcutBindings({
  required VoidCallback focusSearch,
  required ValueChanged<int> selectTab,
  required VoidCallback refresh,
  required VoidCallback dismiss,
}) {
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
  final bindings = <ShortcutActivator, VoidCallback>{
    const SingleActivator(LogicalKeyboardKey.escape): dismiss,
  };
  for (final activator in primaryActivators(LogicalKeyboardKey.keyK)) {
    bindings[activator] = focusSearch;
  }
  for (final activator in primaryActivators(LogicalKeyboardKey.keyR)) {
    bindings[activator] = refresh;
  }
  for (var i = 0; i < 4; i++) {
    for (final activator in [
      ...primaryActivators(digits[i]),
      ...primaryActivators(numpad[i]),
    ]) {
      bindings[activator] = () => selectTab(i);
    }
  }
  return bindings;
}

/// 设置页「快捷操作」小节的数据：组合键文案 + 动作说明。
List<({String keys, String action})> shortcutHelpEntries() => [
  (keys: shortcutKeysLabel('K'), action: '聚焦搜索'),
  (keys: shortcutKeysLabel('1–4'), action: '切换 发现 / 收藏 / 草稿 / 我的'),
  (keys: shortcutKeysLabel('R'), action: '刷新发现流'),
  (keys: 'Esc', action: '关闭弹层、返回上一页或退出搜索'),
  (keys: '← / →', action: '图片灯箱切换上一张 / 下一张'),
];

/// 推入二级页面时使用：页面本身保持不透明，仅让 Esc 通过框架级 DismissIntent 返回。
MaterialPageRoute<T> appRoute<T>(WidgetBuilder builder) =>
    MaterialPageRoute<T>(builder: builder, barrierDismissible: true);

/// 小号键帽提示：搜索框后缀与设置页「快捷操作」共用。
class KeyHint extends StatelessWidget {
  final String label;
  const KeyHint(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
