import 'package:flutter/material.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';

/// Gradient circle that pops in, then a check mark that draws itself.
class SuccessMark extends StatelessWidget {
  const SuccessMark({super.key});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1100),
      builder: (context, t, _) {
        final pop = Curves.elasticOut.transform((t / 0.55).clamp(0.0, 1.0));
        final draw = Curves.easeOutCubic.transform(((t - 0.35) / 0.65).clamp(0.0, 1.0));
        return Transform.scale(
          scale: pop,
          child: Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.brandGradient,
              boxShadow: [
                BoxShadow(
                  color: AppColors.brandBlue.withValues(alpha: 0.4),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: CustomPaint(painter: _CheckPainter(draw)),
          ),
        );
      },
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final s = size.width;
    final path = Path()
      ..moveTo(s * 0.3, s * 0.52)
      ..lineTo(s * 0.45, s * 0.66)
      ..lineTo(s * 0.72, s * 0.38);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.08
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress;
}
