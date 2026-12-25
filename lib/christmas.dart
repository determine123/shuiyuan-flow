import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

/// 圣诞节日主题的固定配色：绯红、松绿、暖金与奶油白，深浅色共用。
abstract final class ChristmasColors {
  static const Color crimson = Color(0xFFC62828);
  static const Color deepCrimson = Color(0xFF8E1B1B);
  static const Color holly = Color(0xFFD7263D);
  static const Color pine = Color(0xFF1B7A4B);
  static const Color deepPine = Color(0xFF0E4A34);
  static const Color freshPine = Color(0xFF2E9E6B);
  static const Color gold = Color(0xFFE6B04A);
  static const Color lightGold = Color(0xFFF7D27A);
  static const Color cream = Color(0xFFFFF4DC);
  static const Color snow = Color(0xFFFFFFFF);
  static const Color trunk = Color(0xFF7A4A21);
}

/// 五角星路径：品牌标记与圣诞树顶共用。
Path christmasStarPath(
  Offset center,
  double outerRadius, {
  double? innerRadius,
}) {
  final inner = innerRadius ?? outerRadius * 0.44;
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final radius = i.isEven ? outerRadius : inner;
    final angle = -math.pi / 2 + i * math.pi / 5;
    final point = Offset(
      center.dx + math.cos(angle) * radius,
      center.dy + math.sin(angle) * radius,
    );
    if (i == 0) {
      path.moveTo(point.dx, point.dy);
    } else {
      path.lineTo(point.dx, point.dy);
    }
  }
  return path..close();
}

/// 圆角三角形：圣诞树松枝与节日品牌标记共用，避免尖角过于锐利。
Path christmasRoundedTriangle(
  Offset apex,
  Offset left,
  Offset right,
  double radius,
) => _roundedPolygon([apex, right, left], radius);

Path _roundedPolygon(List<Offset> points, double radius) {
  final path = Path();
  final count = points.length;
  for (var i = 0; i < count; i++) {
    final prev = points[(i - 1 + count) % count];
    final cur = points[i];
    final next = points[(i + 1) % count];
    final toPrev = prev - cur;
    final toNext = next - cur;
    final r1 = math.min(radius, toPrev.distance / 2);
    final r2 = math.min(radius, toNext.distance / 2);
    final start = cur + toPrev / toPrev.distance * r1;
    final end = cur + toNext / toNext.distance * r2;
    if (i == 0) {
      path.moveTo(start.dx, start.dy);
    } else {
      path.lineTo(start.dx, start.dy);
    }
    path.quadraticBezierTo(cur.dx, cur.dy, end.dx, end.dy);
  }
  return path..close();
}

void _drawSnowflake(Canvas canvas, Offset center, double radius, Paint paint) {
  for (var i = 0; i < 6; i++) {
    final angle = i * math.pi / 3;
    final dir = Offset(math.cos(angle), math.sin(angle));
    canvas.drawLine(center, center + dir * radius, paint);
    for (final (ratio, length) in const [(0.55, 0.34), (0.8, 0.24)]) {
      final base = center + dir * radius * ratio;
      for (final sign in const [-1.0, 1.0]) {
        final branchAngle = angle + sign * 0.7;
        final branch = Offset(math.cos(branchAngle), math.sin(branchAngle));
        canvas.drawLine(base, base + branch * radius * length, paint);
      }
    }
  }
}

/// 扁平插画风格的圣诞树：三层松枝、积雪、金色树顶星与彩球装饰。
class ChristmasTree extends StatelessWidget {
  final double width;
  final double height;
  final bool snow;

  const ChristmasTree({
    super.key,
    this.width = 110,
    this.height = 140,
    this.snow = true,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _ChristmasTreePainter(dark: dark, snow: snow),
        ),
      ),
    );
  }
}

class _ChristmasTreePainter extends CustomPainter {
  final bool dark;
  final bool snow;
  const _ChristmasTreePainter({required this.dark, required this.snow});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    // 树底投影与雪堆。
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.958),
        width: w * 0.6,
        height: h * 0.06,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.16),
    );
    if (snow) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, h * 0.94),
          width: w * 0.8,
          height: h * 0.085,
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.24),
      );
    }

    // 树干。
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, h * 0.875),
          width: w * 0.13,
          height: h * 0.13,
        ),
        Radius.circular(w * 0.025),
      ),
      Paint()..color = ChristmasColors.trunk,
    );

    final tierTop = dark ? const Color(0xFF46B680) : const Color(0xFF3AAE78);
    final tierBottom = dark ? const Color(0xFF1D8A5B) : const Color(0xFF15724A);
    // 从下往上绘制三层松枝：(顶 y, 底 y, 半宽占比)。
    for (final (apexY, baseY, halfWidth) in const [
      (0.4, 0.84, 0.46),
      (0.26, 0.63, 0.36),
      (0.13, 0.42, 0.26),
    ]) {
      _paintTier(
        canvas,
        cx: cx,
        w: w,
        h: h,
        apexY: apexY,
        baseY: baseY,
        halfWidth: halfWidth,
        top: tierTop,
        bottom: tierBottom,
        snow: snow,
      );
    }

    // 彩球装饰：暖金、亮红与雪白交替。
    const lightRed = Color(0xFFFF7B6B);
    const lightGold = Color(0xFFFFD76A);
    for (final (dx, dy, radius, color) in const [
      (-0.24, 0.77, 0.036, ChristmasColors.gold),
      (0.14, 0.79, 0.032, lightRed),
      (0.32, 0.74, 0.022, Colors.white),
      (-0.04, 0.71, 0.026, lightGold),
      (-0.16, 0.585, 0.03, lightRed),
      (0.17, 0.575, 0.028, lightGold),
      (0.02, 0.5, 0.02, Colors.white),
      (-0.07, 0.345, 0.026, lightGold),
      (0.1, 0.33, 0.022, lightRed),
    ]) {
      _paintOrnament(canvas, Offset(cx + w * dx, h * dy), w * radius, color);
    }

    // 树顶星：暖金光晕 + 五角星。
    final starCenter = Offset(cx, h * 0.1);
    final starRadius = math.min(w, h) * 0.105;
    canvas.drawCircle(
      starCenter,
      starRadius * 2,
      Paint()..color = lightGold.withValues(alpha: 0.2),
    );
    canvas.drawPath(
      christmasStarPath(starCenter, starRadius),
      Paint()..color = lightGold,
    );
    canvas.drawPath(
      christmasStarPath(starCenter, starRadius),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = starRadius * 0.14
        ..strokeJoin = StrokeJoin.round
        ..color = ChristmasColors.gold,
    );

    // 树周飘雪。
    if (snow) {
      final snowPaint = Paint()..color = Colors.white.withValues(alpha: 0.78);
      for (final (dx, dy, radius) in const [
        (0.06, 0.16, 0.02),
        (0.93, 0.24, 0.024),
        (0.1, 0.46, 0.015),
        (0.9, 0.56, 0.018),
        (0.03, 0.72, 0.022),
        (0.97, 0.8, 0.016),
        (0.2, 0.06, 0.014),
        (0.82, 0.05, 0.018),
      ]) {
        canvas.drawCircle(Offset(w * dx, h * dy), w * radius, snowPaint);
      }
    }
  }

  void _paintTier(
    Canvas canvas, {
    required double cx,
    required double w,
    required double h,
    required double apexY,
    required double baseY,
    required double halfWidth,
    required Color top,
    required Color bottom,
    required bool snow,
  }) {
    final apex = Offset(cx, h * apexY);
    final left = Offset(cx - w * halfWidth, h * baseY);
    final right = Offset(cx + w * halfWidth, h * baseY);
    final path = christmasRoundedTriangle(
      apex,
      left,
      right,
      w * halfWidth * 0.16,
    );
    final rect = Rect.fromLTRB(left.dx, apex.dy, right.dx, right.dy);
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipPath(path);
    // 右侧轻微暗面，形成扁平插画的折面感。
    canvas.drawRect(
      Rect.fromLTRB(cx, apex.dy, right.dx + 4, right.dy + 4),
      Paint()..color = Colors.black.withValues(alpha: 0.07),
    );
    // 枝头积雪：沿底边只露出上半边的雪球。
    if (snow) {
      final snowPaint = Paint()..color = Colors.white.withValues(alpha: 0.9);
      final dr = w * halfWidth * 0.24;
      for (final (dx, scale) in const [
        (-0.62, 0.85),
        (-0.18, 1.15),
        (0.3, 0.95),
        (0.68, 0.7),
      ]) {
        canvas.drawCircle(
          Offset(cx + w * halfWidth * dx, h * baseY),
          dr * scale,
          snowPaint,
        );
      }
    }
    canvas.restore();
  }

  void _paintOrnament(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
  ) {
    canvas.drawCircle(center, radius, Paint()..color = color);
    canvas.drawCircle(
      center + Offset(-radius * 0.3, -radius * 0.32),
      radius * 0.32,
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(covariant _ChristmasTreePainter oldDelegate) =>
      oldDelegate.dark != dark || oldDelegate.snow != snow;
}

/// 六角雪花图标：页面角落的小装饰，可指定颜色与尺寸。
class Snowflake extends StatelessWidget {
  final double size;
  final Color? color;

  const Snowflake({super.key, this.size = 18, this.color});

  @override
  Widget build(BuildContext context) {
    final resolved =
        color ??
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.35);
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _SnowflakePainter(color: resolved)),
      ),
    );
  }
}

class _SnowflakePainter extends CustomPainter {
  final Color color;
  const _SnowflakePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = math.max(1, size.shortestSide * 0.085)
      ..strokeCap = StrokeCap.round;
    _drawSnowflake(
      canvas,
      Offset(size.width / 2, size.height / 2),
      size.shortestSide * 0.42,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SnowflakePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 静态飘雪背景：由固定种子生成散点与少量雪花，不做循环动画，低端设备与测试环境都稳定。
class SnowfallBackdrop extends StatelessWidget {
  final int count;
  final Color color;
  final int seed;
  final bool flakes;

  const SnowfallBackdrop({
    super.key,
    this.count = 24,
    this.color = Colors.white,
    this.seed = 7,
    this.flakes = true,
  });

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      painter: _SnowfallPainter(
        count: count,
        color: color,
        seed: seed,
        flakes: flakes,
      ),
    ),
  );
}

class _SnowfallPainter extends CustomPainter {
  final int count;
  final Color color;
  final int seed;
  final bool flakes;

  const _SnowfallPainter({
    required this.count,
    required this.color,
    required this.seed,
    required this.flakes,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rng = math.Random(seed);
    final maxDot = (size.shortestSide * 0.016).clamp(1.0, 2.8).toDouble();
    for (var i = 0; i < count; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      final radius = maxDot * (0.45 + rng.nextDouble() * 0.65);
      final alpha = 0.14 + rng.nextDouble() * 0.32;
      canvas.drawCircle(
        Offset(x, y),
        radius,
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
    if (!flakes || size.width < 160) return;
    final flakeRadius = (size.shortestSide * 0.055).clamp(7.0, 15.0).toDouble();
    final flakePaint = Paint()
      ..color = color.withValues(alpha: 0.22)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final flakeCount = math.min(3, count);
    for (var i = 0; i < flakeCount; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      _drawSnowflake(canvas, Offset(x, y), flakeRadius, flakePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowfallPainter oldDelegate) =>
      oldDelegate.count != count ||
      oldDelegate.color != color ||
      oldDelegate.seed != seed ||
      oldDelegate.flakes != flakes;
}

/// 圣诞灯串：沿顶部垂挂的多段灯线，带暖金、绯红、松绿与雪白灯泡。
class GarlandLights extends StatelessWidget {
  final double height;
  final int swags;

  /// 可选灯线颜色：默认半透明白色适合深红横幅，浅色卡片可传入松绿细线。
  final Color? wireColor;

  /// 可选灯泡色板：默认浅金、珊瑚、薄荷与白色。
  final List<Color>? bulbColors;

  const GarlandLights({
    super.key,
    this.height = 22,
    this.swags = 2,
    this.wireColor,
    this.bulbColors,
  });

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: SizedBox(
      width: double.infinity,
      height: height,
      child: CustomPaint(
        painter: _GarlandLightsPainter(
          swags: swags,
          height: height,
          wireColor: wireColor,
          bulbColors: bulbColors,
        ),
      ),
    ),
  );
}

class _GarlandLightsPainter extends CustomPainter {
  final int swags;
  final double height;
  final Color? wireColor;
  final List<Color>? bulbColors;
  const _GarlandLightsPainter({
    required this.swags,
    required this.height,
    this.wireColor,
    this.bulbColors,
  });

  static const defaultBulbs = [
    Color(0xFFFFD76A),
    Color(0xFFFF7B6B),
    Color(0xFF7BE3B0),
    Color(0xFFFFFFFF),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final w = size.width;
    final h = size.height;
    final wire = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..color = wireColor ?? Colors.white.withValues(alpha: 0.32);
    final palette = bulbColors ?? defaultBulbs;
    var bulbIndex = 0;
    for (var s = 0; s < swags; s++) {
      final x0 = w * s / swags;
      final x1 = w * (s + 1) / swags;
      final control = Offset((x0 + x1) / 2, h * 1.16);
      final wirePath = Path()
        ..moveTo(x0, 0)
        ..quadraticBezierTo(control.dx, control.dy, x1, 0);
      canvas.drawPath(wirePath, wire);
      for (final t in const [0.14, 0.3, 0.44, 0.56, 0.7, 0.86]) {
        final p = _quadPoint(Offset(x0, 0), control, Offset(x1, 0), t);
        final color = palette[bulbIndex++ % palette.length];
        final r = h * 0.115;
        final center = p + Offset(0, r * 1.15);
        canvas.drawCircle(
          center,
          r * 2.1,
          Paint()..color = color.withValues(alpha: 0.22),
        );
        canvas.drawCircle(center, r, Paint()..color = color);
      }
    }
  }

  Offset _quadPoint(Offset p0, Offset p1, Offset p2, double t) {
    final u = 1 - t;
    return p0 * (u * u) + p1 * (2 * u * t) + p2 * (t * t);
  }

  @override
  bool shouldRepaint(covariant _GarlandLightsPainter oldDelegate) =>
      oldDelegate.swags != swags ||
      oldDelegate.height != height ||
      oldDelegate.wireColor != wireColor ||
      !listEquals(oldDelegate.bulbColors, bulbColors);
}

/// 圣诞花环徽章：把图标嵌进松枝、彩球与蝴蝶结组成的花环里，用作空状态插画。
class FestiveWreath extends StatelessWidget {
  final Widget child;
  final double size;

  const FestiveWreath({super.key, required this.child, this.size = 92});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _WreathPainter(dark: dark)),
          ),
          child,
        ],
      ),
    );
  }
}

class _WreathPainter extends CustomPainter {
  final bool dark;
  const _WreathPainter({required this.dark});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = Offset(size.width / 2, size.height / 2);

    // 内圈底托：奶油白 / 深松绿，衬托中间图标。
    canvas.drawCircle(
      c,
      s * 0.315,
      Paint()..color = dark ? const Color(0xFF1A3126) : const Color(0xFFFFF7EA),
    );
    canvas.drawCircle(
      c,
      s * 0.315,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = ChristmasColors.gold.withValues(alpha: 0.45),
    );

    // 松枝环。
    final ringRadius = s * 0.4;
    canvas.drawCircle(
      c,
      ringRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.095
        ..color = dark ? const Color(0xFF237A52) : const Color(0xFF1B6E45),
    );
    final leafLight = Paint()
      ..color = dark ? const Color(0xFF3FA873) : const Color(0xFF2E9E6B);
    final leafDeep = Paint()
      ..color = dark ? const Color(0xFF2A8B5E) : const Color(0xFF1F8454);
    for (var i = 0; i < 14; i++) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(i * math.pi / 7 + 0.22);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(ringRadius, 0),
          width: s * 0.135,
          height: s * 0.072,
        ),
        i.isEven ? leafLight : leafDeep,
      );
      canvas.restore();
    }

    // 彩球浆果：暖金与绯红交替。
    const berryAngles = [-2.55, -2.1, -1.0, -0.55, 0.4, 1.05, 1.7, 2.55];
    for (var i = 0; i < berryAngles.length; i++) {
      final angle = berryAngles[i];
      final pos = c + Offset(math.cos(angle), math.sin(angle)) * ringRadius;
      canvas.drawCircle(
        pos,
        s * 0.026,
        Paint()
          ..color = i.isEven ? ChristmasColors.gold : const Color(0xFFE23B3B),
      );
      canvas.drawCircle(
        pos + Offset(-s * 0.008, -s * 0.008),
        s * 0.009,
        Paint()..color = Colors.white.withValues(alpha: 0.6),
      );
    }

    // 顶部红色蝴蝶结。
    final bowCenter = c + Offset(0, -ringRadius);
    final bow = Paint()..color = ChristmasColors.holly;
    canvas.save();
    canvas.translate(bowCenter.dx, bowCenter.dy);
    canvas.rotate(-0.5);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(-s * 0.062, -s * 0.012),
        width: s * 0.105,
        height: s * 0.062,
      ),
      bow,
    );
    canvas.restore();
    canvas.save();
    canvas.translate(bowCenter.dx, bowCenter.dy);
    canvas.rotate(0.5);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s * 0.062, -s * 0.012),
        width: s * 0.105,
        height: s * 0.062,
      ),
      bow,
    );
    canvas.restore();
    canvas.drawCircle(
      bowCenter,
      s * 0.03,
      Paint()..color = ChristmasColors.crimson,
    );

    // 零星雪点。
    final snow = Paint()..color = Colors.white.withValues(alpha: 0.85);
    for (final angle in const [-1.75, -0.2, 0.95, 2.1]) {
      final pos = c + Offset(math.cos(angle), math.sin(angle)) * ringRadius;
      canvas.drawCircle(pos, s * 0.014, snow);
    }
  }

  @override
  bool shouldRepaint(covariant _WreathPainter oldDelegate) =>
      oldDelegate.dark != dark;
}
