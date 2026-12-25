import 'package:flutter/material.dart';

import 'christmas.dart';
import 'models.dart';
import 'platform_ui.dart';

/// 源流视觉主题：暖纸色阅读底、墨绿主色与琥珀点缀，深浅色共用同一套圆角与层级。
/// [festive] 为 true 时切换为圣诞节日配色（绯红主色、松绿辅助、暖金点缀、奶油底色）。
ThemeData buildShuiyuanTheme(Brightness brightness, {bool festive = false}) {
  final dark = brightness == Brightness.dark;
  final scheme = festive ? _festiveScheme(brightness) : _scheme(brightness);
  final background = festive
      ? (dark ? const Color(0xFF0B1612) : const Color(0xFFFBF5EE))
      : (dark ? const Color(0xFF0C1413) : const Color(0xFFF5F4EF));
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    extensions: [ShuiyuanSeason(festive: festive)],
  );
  final text = base.textTheme.copyWith(
    headlineSmall: base.textTheme.headlineSmall?.copyWith(
      fontSize: 24,
      fontWeight: FontWeight.w800,
      height: 1.25,
      letterSpacing: -0.2,
      color: scheme.onSurface,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontSize: 20,
      fontWeight: FontWeight.w700,
      height: 1.3,
      color: scheme.onSurface,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      height: 1.3,
      color: scheme.onSurface,
    ),
    titleSmall: base.textTheme.titleSmall?.copyWith(
      fontSize: 14.5,
      fontWeight: FontWeight.w700,
      color: scheme.onSurface,
    ),
    bodyLarge: base.textTheme.bodyLarge?.copyWith(
      fontSize: 15.5,
      height: 1.65,
      color: scheme.onSurface,
    ),
    bodyMedium: base.textTheme.bodyMedium?.copyWith(
      fontSize: 14.5,
      height: 1.5,
      color: scheme.onSurface,
    ),
    bodySmall: base.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      height: 1.45,
      color: scheme.onSurfaceVariant,
    ),
    labelLarge: base.textTheme.labelLarge?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
    ),
    labelMedium: base.textTheme.labelMedium?.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: scheme.onSurfaceVariant,
    ),
    labelSmall: base.textTheme.labelSmall?.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
      color: scheme.onSurfaceVariant,
    ),
  );
  OutlineInputBorder border(Color color, [double width = 1.2]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
  final fieldFill = dark ? scheme.surfaceContainerLow : Colors.white;
  return base.copyWith(
    scaffoldBackgroundColor: background,
    pageTransitionsTheme: pageTransitionsTheme,
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)
            ? scheme.outline.withValues(alpha: 0.65)
            : scheme.outline.withValues(alpha: 0.35),
      ),
      trackVisibility: WidgetStateProperty.all(false),
      thumbVisibility: WidgetStateProperty.all(false),
      thickness: WidgetStateProperty.all(6),
      radius: const Radius.circular(99),
      crossAxisMargin: 4,
      mainAxisMargin: 8,
    ),
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w800,
      ),
      iconTheme: IconThemeData(color: scheme.onSurface, size: 22),
      actionsIconTheme: IconThemeData(color: scheme.onSurface, size: 22),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: dark ? 0.55 : 0.7),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      hintStyle: TextStyle(
        color: scheme.onSurfaceVariant.withValues(alpha: 0.72),
        fontWeight: FontWeight.w400,
      ),
      labelStyle: TextStyle(color: scheme.onSurfaceVariant),
      floatingLabelStyle: TextStyle(
        color: scheme.primary,
        fontWeight: FontWeight.w600,
      ),
      helperStyle: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: 12,
        height: 1.4,
      ),
      border: border(scheme.outlineVariant),
      enabledBorder: border(scheme.outlineVariant),
      focusedBorder: border(scheme.primary, 1.8),
      errorBorder: border(scheme.error, 1.4),
      focusedErrorBorder: border(scheme.error, 1.8),
    ),
    chipTheme: ChipThemeData(
      showCheckmark: false,
      backgroundColor: dark ? scheme.surfaceContainerHigh : Colors.white,
      selectedColor: scheme.primary,
      disabledColor: scheme.surfaceContainerHigh,
      side: BorderSide(color: scheme.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      secondaryLabelStyle: TextStyle(
        color: scheme.onPrimary,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 2,
      highlightElevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      extendedTextStyle: const TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? scheme.surfaceContainerLow : Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: scheme.primaryContainer,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11.5,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 23,
          color: states.contains(WidgetState.selected)
              ? scheme.onPrimaryContainer
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: dark ? scheme.surfaceContainerLow : Colors.white,
      indicatorColor: scheme.primaryContainer,
      selectedIconTheme: IconThemeData(
        color: scheme.onPrimaryContainer,
        size: 23,
      ),
      unselectedIconTheme: IconThemeData(
        color: scheme.onSurfaceVariant,
        size: 23,
      ),
      selectedLabelTextStyle: TextStyle(
        color: scheme.primary,
        fontWeight: FontWeight.w700,
        fontSize: 12.5,
      ),
      unselectedLabelTextStyle: TextStyle(
        color: scheme.onSurfaceVariant,
        fontWeight: FontWeight.w500,
        fontSize: 12.5,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 2,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark ? scheme.surfaceContainerHigh : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: text.titleLarge?.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
      contentTextStyle: text.bodyMedium?.copyWith(
        color: scheme.onSurfaceVariant,
        height: 1.6,
      ),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      textColor: scheme.onSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

ColorScheme _scheme(Brightness brightness) {
  final base = ColorScheme.fromSeed(
    seedColor: const Color(0xFF0E7C7B),
    brightness: brightness,
  );
  if (brightness == Brightness.dark) {
    return base.copyWith(
      primary: const Color(0xFF74D8CE),
      onPrimary: const Color(0xFF003733),
      primaryContainer: const Color(0xFF114B47),
      onPrimaryContainer: const Color(0xFFC6F4EE),
      secondary: const Color(0xFFA9C7C1),
      onSecondary: const Color(0xFF16332F),
      secondaryContainer: const Color(0xFF243B38),
      onSecondaryContainer: const Color(0xFFD5ECE6),
      tertiary: const Color(0xFFF0B65C),
      onTertiary: const Color(0xFF432C00),
      tertiaryContainer: const Color(0xFF5A3E0E),
      onTertiaryContainer: const Color(0xFFFFDFAE),
      surface: const Color(0xFF0F1817),
      onSurface: const Color(0xFFE3EAE7),
      onSurfaceVariant: const Color(0xFF9DB0AB),
      outline: const Color(0xFF6F807C),
      outlineVariant: const Color(0xFF2A3A37),
      surfaceContainerLowest: const Color(0xFF0A1210),
      surfaceContainerLow: const Color(0xFF131D1B),
      surfaceContainer: const Color(0xFF182322),
      surfaceContainerHigh: const Color(0xFF1E2B29),
      surfaceContainerHighest: const Color(0xFF253432),
    );
  }
  return base.copyWith(
    primary: const Color(0xFF0B6E69),
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFD3EFE9),
    onPrimaryContainer: const Color(0xFF04322F),
    secondary: const Color(0xFF4E6B67),
    onSecondary: Colors.white,
    secondaryContainer: const Color(0xFFDCEEE9),
    onSecondaryContainer: const Color(0xFF122421),
    tertiary: const Color(0xFFA16207),
    onTertiary: Colors.white,
    tertiaryContainer: const Color(0xFFFFE9C2),
    onTertiaryContainer: const Color(0xFF3D2600),
    surface: const Color(0xFFFDFDFA),
    onSurface: const Color(0xFF16211F),
    onSurfaceVariant: const Color(0xFF5C6966),
    outline: const Color(0xFF8B9591),
    outlineVariant: const Color(0xFFDFE2DB),
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Colors.white,
    surfaceContainer: const Color(0xFFF0EFE9),
    surfaceContainerHigh: const Color(0xFFEAE9E2),
    surfaceContainerHighest: const Color(0xFFE4E3DB),
  );
}

/// 圣诞节日配色：浅色为奶油纸底 + 绯红主色 + 松绿辅助；深色为松林夜底 + 暖红主色。
ColorScheme _festiveScheme(Brightness brightness) {
  final base = ColorScheme.fromSeed(
    seedColor: ChristmasColors.crimson,
    brightness: brightness,
  );
  if (brightness == Brightness.dark) {
    return base.copyWith(
      primary: const Color(0xFFFFB4A8),
      onPrimary: const Color(0xFF5F0F0A),
      primaryContainer: const Color(0xFF7F1D1D),
      onPrimaryContainer: const Color(0xFFFFDAD4),
      secondary: const Color(0xFF8FD9B0),
      onSecondary: const Color(0xFF0B3824),
      secondaryContainer: const Color(0xFF1B4A32),
      onSecondaryContainer: const Color(0xFFC9F2DC),
      tertiary: const Color(0xFFF4C764),
      onTertiary: const Color(0xFF432C00),
      tertiaryContainer: const Color(0xFF5C4210),
      onTertiaryContainer: const Color(0xFFFFE1A6),
      surface: const Color(0xFF101C17),
      onSurface: const Color(0xFFE6ECE6),
      onSurfaceVariant: const Color(0xFFA4B4A7),
      outline: const Color(0xFF74857A),
      outlineVariant: const Color(0xFF2A3A31),
      surfaceContainerLowest: const Color(0xFF07100C),
      surfaceContainerLow: const Color(0xFF14211B),
      surfaceContainer: const Color(0xFF182720),
      surfaceContainerHigh: const Color(0xFF1F3028),
      surfaceContainerHighest: const Color(0xFF273B31),
    );
  }
  return base.copyWith(
    primary: const Color(0xFFB91C1C),
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFFFE1DC),
    onPrimaryContainer: const Color(0xFF4A0A07),
    secondary: const Color(0xFF1F6B4A),
    onSecondary: Colors.white,
    secondaryContainer: const Color(0xFFD5F0E0),
    onSecondaryContainer: const Color(0xFF08291B),
    tertiary: const Color(0xFFA86E12),
    onTertiary: Colors.white,
    tertiaryContainer: const Color(0xFFFFEFC2),
    onTertiaryContainer: const Color(0xFF3D2600),
    surface: const Color(0xFFFFFDF9),
    onSurface: const Color(0xFF1C1A17),
    onSurfaceVariant: const Color(0xFF6B6259),
    outline: const Color(0xFF968B80),
    outlineVariant: const Color(0xFFE9DFD2),
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: const Color(0xFFFFFDF9),
    surfaceContainer: const Color(0xFFF5EEE2),
    surfaceContainerHigh: const Color(0xFFEFE6D8),
    surfaceContainerHighest: const Color(0xFFE9DFCF),
  );
}

/// 季节主题标记：挂在 [ThemeData.extensions] 上，供组件判断是否渲染节日装饰。
@immutable
class ShuiyuanSeason extends ThemeExtension<ShuiyuanSeason> {
  final bool festive;
  const ShuiyuanSeason({required this.festive});

  @override
  ShuiyuanSeason copyWith({bool? festive}) =>
      ShuiyuanSeason(festive: festive ?? this.festive);

  @override
  ShuiyuanSeason lerp(covariant ShuiyuanSeason? other, double t) {
    if (other == null) return this;
    return t < 0.5 ? this : other;
  }
}

/// 当前主题是否为圣诞节日主题（未注册扩展时按经典主题处理）。
bool isFestiveTheme(BuildContext context) =>
    Theme.of(context).extension<ShuiyuanSeason>()?.festive ?? false;

/// 分类色在深浅色下的可读版本（话题卡片与阅读页分类胶囊共用）。
Color categoryAccent(ForumCategory category, Brightness brightness) {
  final raw = category.color.replaceAll('#', '').trim();
  final parsed = int.tryParse(raw.length == 6 ? 'FF$raw' : raw, radix: 16);
  final base = parsed == null ? const Color(0xFF607D8B) : Color(parsed);
  return brightness == Brightness.dark
      ? Color.lerp(base, Colors.white, 0.42)!
      : Color.lerp(base, Colors.black, 0.10)!;
}

/// 品牌标记：经典主题为青绿渐变底上的流动水纹与琥珀「源头」圆点；
/// 圣诞主题为绯红渐变底上的积雪圣诞树、金色树顶星与飘雪。
class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 34});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final festive = theme.extension<ShuiyuanSeason>()?.festive ?? false;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _BrandMarkPainter(dark: dark, festive: festive),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  final bool dark;
  final bool festive;
  const _BrandMarkPainter({required this.dark, required this.festive});
  @override
  void paint(Canvas canvas, Size size) {
    if (festive) {
      _paintFestive(canvas, size);
      return;
    }
    final r = size.width;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(r * 0.3));
    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: dark
          ? const [Color(0xFF1E948B), Color(0xFF0E6863)]
          : const [Color(0xFF15A196), Color(0xFF0A6763)],
    );
    canvas.drawRRect(rrect, Paint()..shader = gradient.createShader(rect));
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.035
        ..color = Colors.white.withValues(alpha: 0.18),
    );
    for (var i = 0; i < 3; i++) {
      final y = r * (0.38 + i * 0.15);
      final path = Path()
        ..moveTo(r * 0.2, y)
        ..cubicTo(r * 0.34, y - r * 0.13, r * 0.46, y + r * 0.13, r * 0.6, y)
        ..cubicTo(
          r * 0.69,
          y - r * 0.09,
          r * 0.76,
          y + r * 0.07,
          r * 0.84,
          y - r * 0.03,
        );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = r * (0.072 - i * 0.008)
          ..color = Colors.white.withValues(alpha: 0.95 - i * 0.22),
      );
    }
    canvas.drawCircle(
      Offset(r * 0.72, r * 0.26),
      r * 0.055,
      Paint()..color = const Color(0xFFFFD58A),
    );
  }

  void _paintFestive(Canvas canvas, Size size) {
    final r = size.width;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(r * 0.3));
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE23B3B), Color(0xFF8E1B1B)],
        ).createShader(rect),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.045
        ..color = ChristmasColors.lightGold.withValues(alpha: 0.72),
    );
    // 白色积雪树身：三层松枝叠成一体剪影。
    final white = Paint()..color = Colors.white.withValues(alpha: 0.97);
    canvas.drawPath(
      christmasRoundedTriangle(
        Offset(r * 0.5, r * 0.42),
        Offset(r * 0.2, r * 0.8),
        Offset(r * 0.8, r * 0.8),
        r * 0.07,
      ),
      white,
    );
    canvas.drawPath(
      christmasRoundedTriangle(
        Offset(r * 0.5, r * 0.3),
        Offset(r * 0.28, r * 0.64),
        Offset(r * 0.72, r * 0.64),
        r * 0.06,
      ),
      white,
    );
    canvas.drawPath(
      christmasRoundedTriangle(
        Offset(r * 0.5, r * 0.2),
        Offset(r * 0.36, r * 0.46),
        Offset(r * 0.64, r * 0.46),
        r * 0.05,
      ),
      white,
    );
    // 金色树干。
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(r * 0.5, r * 0.845),
          width: r * 0.085,
          height: r * 0.12,
        ),
        Radius.circular(r * 0.02),
      ),
      Paint()..color = ChristmasColors.lightGold,
    );
    // 彩球：绯红与暖金圆点点缀在白色树身上。
    final ornament = Paint()..color = const Color(0xFFD7263D);
    final goldPaint = Paint()..color = ChristmasColors.gold;
    canvas.drawCircle(Offset(r * 0.38, r * 0.7), r * 0.033, ornament);
    canvas.drawCircle(Offset(r * 0.62, r * 0.67), r * 0.03, goldPaint);
    canvas.drawCircle(Offset(r * 0.5, r * 0.54), r * 0.032, ornament);
    canvas.drawCircle(Offset(r * 0.43, r * 0.56), r * 0.024, goldPaint);
    canvas.drawCircle(Offset(r * 0.5, r * 0.39), r * 0.028, goldPaint);
    canvas.drawCircle(Offset(r * 0.44, r * 0.4), r * 0.022, ornament);
    // 树顶金星。
    canvas.drawPath(
      christmasStarPath(Offset(r * 0.5, r * 0.155), r * 0.105),
      Paint()..color = ChristmasColors.lightGold,
    );
    // 四周飘雪。
    final snow = Paint()..color = Colors.white.withValues(alpha: 0.8);
    canvas.drawCircle(Offset(r * 0.2, r * 0.28), r * 0.03, snow);
    canvas.drawCircle(Offset(r * 0.81, r * 0.3), r * 0.024, snow);
    canvas.drawCircle(Offset(r * 0.19, r * 0.56), r * 0.02, snow);
    canvas.drawCircle(Offset(r * 0.84, r * 0.58), r * 0.022, snow);
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) =>
      oldDelegate.dark != dark || oldDelegate.festive != festive;
}
