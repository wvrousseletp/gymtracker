import 'package:flutter/material.dart';
import 'anatomy_paths.dart';

class HumanBodyHeatmap extends StatelessWidget {
  final Map<String, double> muscleIntensity;
  final Color accentColor;

  const HumanBodyHeatmap({
    super.key,
    required this.muscleIntensity,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bounds = _BodyPainter.getBodyBounds();
    final ratio = bounds.width / bounds.height;
    return Center(
      child: SizedBox(
        height: 220,
        width: 170,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // FRONT
            Expanded(
              child: AspectRatio(
                aspectRatio: ratio,
                child: CustomPaint(
                  painter: _BodyPainter(
                    muscleIntensity: muscleIntensity,
                    accentColor: accentColor,
                    paths: AnatomyPaths.front,
                    bounds: bounds,
                    isDark: isDark,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // BACK
            Expanded(
              child: AspectRatio(
                aspectRatio: ratio,
                child: CustomPaint(
                  painter: _BodyPainter(
                    muscleIntensity: muscleIntensity,
                    accentColor: accentColor,
                    paths: AnatomyPaths.back,
                    bounds: bounds,
                    isDark: isDark,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BodyPainter extends CustomPainter {
  final Map<String, double> muscleIntensity;
  final Color accentColor;
  final List<MusclePathData> paths;
  final Rect bounds;
  final bool isDark;

  static Rect? _cachedBounds;
  static Rect getBodyBounds() {
    if (_cachedBounds != null) return _cachedBounds!;
    Rect? union;
    for (final list in [AnatomyPaths.front, AnatomyPaths.back]) {
      for (final muscle in list) {
        for (final p in muscle.paths) {
          final b = p.getBounds();
          if (b.isEmpty) continue;
          union = union == null ? b : union.expandToInclude(b);
        }
      }
    }
    _cachedBounds =
        (union ?? const Rect.fromLTWH(40, 90, 620, 1280)).inflate(18);
    return _cachedBounds!;
  }

  _BodyPainter({
    required this.muscleIntensity,
    required this.accentColor,
    required this.paths,
    required this.bounds,
    required this.isDark,
  });

  Color _getColorForMuscle(String slug) {
    double intensity = 0.0;
    for (var entry in muscleIntensity.entries) {
      final appMuscle = entry.key.toLowerCase();
      if (slug == 'chest' && appMuscle.contains('peito')) {
        intensity += entry.value;
      } else if (slug == 'abs' && appMuscle.contains('abd')) {
        intensity += entry.value;
      } else if (slug == 'biceps' && appMuscle.contains('bícep')) {
        intensity += entry.value;
      } else if (slug == 'triceps' && appMuscle.contains('trícep')) {
        intensity += entry.value;
      } else if (slug == 'forearm' && appMuscle.contains('ante')) {
        intensity += entry.value;
      } else if ((slug == 'deltoids' ||
              slug == 'front-deltoids' ||
              slug == 'back-deltoids') &&
          appMuscle.contains('ombro')) {
        intensity += entry.value;
      } else if (slug == 'trapezius' && appMuscle.contains('trapézio')) {
        intensity += entry.value;
      } else if ((slug == 'upper-back' || slug == 'lats') &&
          appMuscle.contains('costa')) {
        intensity += entry.value;
      } else if (slug == 'lower-back' && appMuscle.contains('lombar')) {
        intensity += entry.value;
      } else if (slug == 'quadriceps' &&
          (appMuscle.contains('quadrí') || appMuscle.contains('perna'))) {
        intensity += entry.value;
      } else if (slug == 'hamstring' &&
          (appMuscle.contains('post') || appMuscle.contains('perna'))) {
        intensity += entry.value;
      } else if (slug == 'calves' &&
          (appMuscle.contains('panturrilha') || appMuscle.contains('perna'))) {
        intensity += entry.value;
      } else if (slug == 'gluteal' &&
          (appMuscle.contains('glút') || appMuscle.contains('perna'))) {
        intensity += entry.value;
      } else if (slug == 'adductors' && appMuscle.contains('perna')) {
        intensity += entry.value;
      } else if (slug == 'obliques' && appMuscle.contains('oblíq')) {
        intensity += entry.value;
      }
    }

    final baseColor =
        isDark ? const Color(0xff2c2c2e) : const Color(0xffd8d8de);
    if (intensity <= 0) return baseColor;
    return Color.lerp(baseColor, accentColor, intensity.clamp(0.0, 1.0))!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / bounds.width < size.height / bounds.height)
        ? size.width / bounds.width
        : size.height / bounds.height;
    final offsetX = (size.width - bounds.width * scale) / 2;
    final offsetY = (size.height - bounds.height * scale) / 2;

    canvas.save();
    canvas.translate(offsetX, offsetY);
    canvas.scale(scale, scale);
    canvas.translate(-bounds.left, -bounds.top);

    final Paint fillPaint = Paint()..style = PaintingStyle.fill;
    final Paint strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..color = isDark ? const Color(0xff121212) : const Color(0xfff5f5f7)
      ..strokeWidth = 2.0;

    for (var muscle in paths) {
      fillPaint.color = _getColorForMuscle(muscle.slug);
      for (var path in muscle.paths) {
        canvas.drawPath(path, fillPaint);
        canvas.drawPath(path, strokePaint);
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BodyPainter oldDelegate) {
    return true;
  }
}
