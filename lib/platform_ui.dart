import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 自适应断点：手机紧凑布局、宽屏桌面侧栏、扩展侧栏、右侧上下文栏、内嵌阅读栏。
class AppBreakpoints {
  const AppBreakpoints._();

  static const double wideShell = 800;
  static const double extendedRail = 1100;
  static const double contextPane = 1200;
  static const double splitReader = 1180;
  static const double editorPreview = 1020;
}

bool get isCupertinoTouch => defaultTargetPlatform == TargetPlatform.iOS;

bool get isDesktopOS => switch (defaultTargetPlatform) {
  TargetPlatform.windows ||
  TargetPlatform.macOS ||
  TargetPlatform.linux => true,
  _ => false,
};

/// 平台一致的页面过渡：iOS 保留边缘侧滑返回，Android 使用预测式返回过渡，
/// 桌面端使用轻量缩放淡入，避免窗口内跨度过大的位移。
const pageTransitionsTheme = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
    TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
    TargetPlatform.windows: ZoomPageTransitionsBuilder(),
    TargetPlatform.linux: ZoomPageTransitionsBuilder(),
  },
);

/// 触摸平台遵循系统滚动手感：iOS 回弹，Android 与桌面端阻尼夹紧。
class FlowScrollBehavior extends MaterialScrollBehavior {
  const FlowScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      defaultTargetPlatform == TargetPlatform.iOS
      ? const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
      : const ClampingScrollPhysics();

  @override
  TargetPlatform getPlatform(BuildContext context) => defaultTargetPlatform;
}

/// 返回图标按平台习惯区分：iOS 使用 Material 自带的 iOS 尖括号返回图标（无需额外字体包），
/// 其余平台使用标准返回箭头。
IconData adaptiveBackIcon() => isCupertinoTouch
    ? Icons.arrow_back_ios_new_rounded
    : Icons.arrow_back_rounded;

/// 平台相关的次级页面容器色：iOS 采用分组列表底色，其余端沿用主题背景。
Color groupedSurface(ThemeData theme) => isCupertinoTouch
    ? theme.colorScheme.surfaceContainer
    : theme.scaffoldBackgroundColor;
