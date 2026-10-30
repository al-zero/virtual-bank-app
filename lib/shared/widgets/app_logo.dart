import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';

/// The Virtual Bank mark: a gradient tile holding a "V" folded from two layered strokes,
/// a solid white one over a translucent one.
///
/// Drawn in code so it stays sharp at any size. The app icon and native launch screen use
/// PNGs rendered from the same painter (see `tool/render_brand_assets_test.dart`).
/// [strokeProgress] (0–1) draws the left stroke down then the right stroke up, and
/// [shine] (0–1) sweeps a band of light across the tile. Leave both at their defaults for a static logo.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 64, this.strokeProgress = 1, this.shine = 0});

  final double size;
  final double strokeProgress;
  final double shine;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Virtual Bank logo',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: AppLogoPainter(strokeProgress: strokeProgress, shine: shine),
        ),
      ),
    );
  }
}

/// The mark followed by the "Virtual Bank" name.
class AppWordmark extends StatelessWidget {
  const AppWordmark({super.key, this.logoSize = 40});

  final double logoSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppLogo(size: logoSize),
        SizedBox(width: logoSize * 0.28),
        AppName(fontSize: logoSize * 0.5),
      ],
    );
  }
}

/// "VirtualBank" in the brand's two weights. [onBrand] is for the navy splash background.
class AppName extends StatelessWidget {
  const AppName({super.key, this.fontSize = 22, this.onBrand = false});

  final double fontSize;
  final bool onBrand;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleLarge?.copyWith(
      fontSize: fontSize,
      letterSpacing: -0.6,
      height: 1,
      color: onBrand ? Colors.white : null,
    );
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(
            text: 'Virtual',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          TextSpan(
            text: 'Bank',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: onBrand ? AppColors.brandCyan : Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
      style: style,
    );
  }
}

class AppLogoPainter extends CustomPainter {
  AppLogoPainter({
    this.strokeProgress = 1,
    this.shine = 0,
    this.cornerRadius = 0.28,
    this.showTile = true,
    this.markScale = 1,
  });

  final double strokeProgress;
  final double shine;

  /// Corner radius as a fraction of the width. 0 gives a full-bleed square (app icons).
  final double cornerRadius;

  /// False paints only the "V" on transparent (Android adaptive icon foreground).
  final bool showTile;

  /// Shrinks the "V" around the centre, e.g. to fit an icon mask's safe zone.
  final double markScale;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final rect = Offset.zero & size;
    final tile = RRect.fromRectAndRadius(rect, Radius.circular(s * cornerRadius));

    if (showTile) paintTile(canvas, size, cornerRadius: cornerRadius);

    canvas.save();
    canvas.clipRRect(tile);

    // Map mark coordinates (fractions of the tile) through markScale around the centre.
    Offset p(double x, double y) => Offset(s * (0.5 + (x - 0.5) * markScale), s * (0.5 + (y - 0.5) * markScale));

    final t = strokeProgress.clamp(0.0, 1.0);
    final left = (t * 2).clamp(0.0, 1.0);
    final right = (t * 2 - 1).clamp(0.0, 1.0);
    final bottom = p(0.5, 0.71);
    final width = s * 0.16 * markScale;

    // Right stroke first so the solid left stroke sits on top of it at the fold.
    if (right > 0) {
      canvas.drawLine(
        bottom,
        Offset.lerp(bottom, p(0.71, 0.29), right)!,
        _stroke(width, Colors.white.withValues(alpha: 0.55)),
      );
    }
    if (left > 0) {
      final from = p(0.29, 0.29);
      canvas.drawLine(from, Offset.lerp(from, bottom, left)!, _stroke(width, Colors.white));
    }

    if (shine > 0 && shine < 1) {
      final x = -s * 0.6 + s * 2.2 * shine;
      final band = Rect.fromLTWH(x - s * 0.3, 0, s * 0.6, s);
      canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.35),
              Colors.white.withValues(alpha: 0),
            ],
            transform: const GradientRotation(math.pi / 10),
          ).createShader(band),
      );
    }

    canvas.restore();

    // Hairline rim, like light catching the edge of a glass tile.
    if (showTile && cornerRadius > 0) {
      canvas.drawRRect(
        tile.deflate(s * 0.006),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.012
          ..color = Colors.white.withValues(alpha: 0.18),
      );
    }
  }

  /// The gradient tile with its corner glow, without the "V".
  static void paintTile(Canvas canvas, Size size, {double cornerRadius = 0.28}) {
    final s = size.width;
    final rect = Offset.zero & size;
    final tile = RRect.fromRectAndRadius(rect, Radius.circular(s * cornerRadius));
    canvas.drawRRect(tile, Paint()..shader = AppColors.brandGradient.createShader(rect));

    canvas.save();
    canvas.clipRRect(tile);
    final glowCentre = Offset(s * 0.15, s * 0.05);
    canvas.drawCircle(
      glowCentre,
      s * 0.6,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white.withValues(alpha: 0.3), Colors.white.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: glowCentre, radius: s * 0.6)),
    );
    canvas.restore();
  }

  static Paint _stroke(double width, Color color) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round;

  @override
  bool shouldRepaint(AppLogoPainter old) =>
      old.strokeProgress != strokeProgress ||
      old.shine != shine ||
      old.cornerRadius != cornerRadius ||
      old.showTile != showTile ||
      old.markScale != markScale;
}
