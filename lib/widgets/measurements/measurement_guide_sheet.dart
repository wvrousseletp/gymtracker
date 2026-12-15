import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../analytics/anatomy_paths.dart';
import 'measurement_guide_data.dart';

/// Silhueta corporal com linha pontilhada indicando o local exato da fita métrica.
class BodyTapeSilhouette extends StatelessWidget {
  final MeasurementGuideItem? activeItem;
  final bool showTorsoComparison;
  final Color accentColor;
  final double height;

  const BodyTapeSilhouette({
    super.key,
    this.activeItem,
    this.showTorsoComparison = false,
    required this.accentColor,
    this.height = 200,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bounds = _BodyTapePainter.getBodyBounds();
    final ratio = bounds.width / bounds.height;
    return SizedBox(
      height: height,
      child: AspectRatio(
        aspectRatio: ratio,
        child: CustomPaint(
          painter: _BodyTapePainter(
            activeItem: activeItem,
            showTorsoComparison: showTorsoComparison,
            accentColor: accentColor,
            isDark: isDark,
          ),
        ),
      ),
    );
  }
}

class _BodyTapePainter extends CustomPainter {
  final MeasurementGuideItem? activeItem;
  final bool showTorsoComparison;
  final Color accentColor;
  final bool isDark;

  static Rect? _cachedBounds;
  static Rect getBodyBounds() {
    if (_cachedBounds != null) return _cachedBounds!;
    Rect? union;
    for (final muscle in AnatomyPaths.front) {
      for (final p in muscle.paths) {
        final b = p.getBounds();
        if (b.isEmpty) continue;
        union = union == null ? b : union.expandToInclude(b);
      }
    }
    _cachedBounds =
        (union ?? const Rect.fromLTWH(40, 90, 620, 1280)).inflate(18);
    return _cachedBounds!;
  }

  _BodyTapePainter({
    required this.activeItem,
    required this.showTorsoComparison,
    required this.accentColor,
    required this.isDark,
  });

  void _drawDashedLine(
    Canvas canvas,
    double y,
    double startX,
    double endX,
    Color color, {
    double strokeWidth = 10,
  }) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    const dashWidth = 22.0;
    const dashSpace = 14.0;
    double x = startX;
    while (x < endX) {
      final nextX = (x + dashWidth).clamp(startX, endX);
      canvas.drawLine(Offset(x, y), Offset(nextX, y), paint);
      x += dashWidth + dashSpace;
    }

    // Pontinhos indicadores nas extremidades
    final dotPaint = Paint()..color = color;
    canvas.drawCircle(Offset(startX, y), strokeWidth * 0.9, dotPaint);
    canvas.drawCircle(Offset(endX, y), strokeWidth * 0.9, dotPaint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = getBodyBounds();
    final scale = (size.width / bounds.width < size.height / bounds.height)
        ? size.width / bounds.width
        : size.height / bounds.height;

    final offsetX = (size.width - bounds.width * scale) / 2;
    final offsetY = (size.height - bounds.height * scale) / 2;

    canvas.save();
    canvas.translate(offsetX, offsetY);
    canvas.scale(scale, scale);
    canvas.translate(-bounds.left, -bounds.top);

    final baseFill =
        isDark ? const Color(0xFF2C2C2E) : const Color(0xFFD8D8DE);
    final strokeColor =
        isDark ? const Color(0xFF141416) : const Color(0xFFF5F5F7);

    final fillPaint = Paint()..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..color = strokeColor
      ..strokeWidth = 3.0;

    final slugs = activeItem?.highlightSlugs ?? const [];

    for (final muscle in AnatomyPaths.front) {
      Color c = baseFill;
      if (showTorsoComparison) {
        if (muscle.slug == 'obliques') {
          c = const Color(0xFF10B981).withOpacity(0.55);
        } else if (muscle.slug == 'abs') {
          c = Colors.orangeAccent.withOpacity(0.65);
        } else if (muscle.slug == 'adductors') {
          c = Colors.purpleAccent.withOpacity(0.45);
        }
      } else if (slugs.contains(muscle.slug)) {
        c = accentColor.withOpacity(0.75);
      }

      fillPaint.color = c;
      for (final path in muscle.paths) {
        canvas.drawPath(path, fillPaint);
        canvas.drawPath(path, strokePaint);
      }
    }

    final centerX = bounds.center.dx;
    if (showTorsoComparison) {
      // 3 linhas coloridas no tronco: Cintura (verde), Abdômen (laranja), Quadril (roxo)
      _drawDashedLine(canvas, bounds.top + bounds.height * 0.345,
          centerX - 135, centerX + 135, const Color(0xFF10B981),
          strokeWidth: 12);
      _drawDashedLine(canvas, bounds.top + bounds.height * 0.395,
          centerX - 140, centerX + 140, Colors.orangeAccent,
          strokeWidth: 12);
      _drawDashedLine(canvas, bounds.top + bounds.height * 0.460,
          centerX - 150, centerX + 150, Colors.purpleAccent,
          strokeWidth: 12);
    } else if (activeItem?.lineYFraction != null) {
      final y = bounds.top + bounds.height * activeItem!.lineYFraction!;
      double startX = centerX - 150;
      double endX = centerX + 150;
      if (activeItem!.key == 'pescoco') {
        startX = centerX - 75;
        endX = centerX + 75;
      } else if (activeItem!.key == 'ombros') {
        startX = centerX - 220;
        endX = centerX + 220;
      } else if (activeItem!.key == 'braco') {
        startX = centerX + 120;
        endX = centerX + 245;
      } else if (activeItem!.key == 'coxa') {
        startX = centerX + 10;
        endX = centerX + 160;
      } else if (activeItem!.key == 'panturrilha') {
        startX = centerX + 20;
        endX = centerX + 150;
      }
      final lineColor =
          activeItem!.isContracted ? Colors.orangeAccent : accentColor;
      _drawDashedLine(canvas, y, startX, endX, lineColor, strokeWidth: 12);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BodyTapePainter oldDelegate) {
    return oldDelegate.activeItem?.key != activeItem?.key ||
        oldDelegate.showTorsoComparison != showTorsoComparison ||
        oldDelegate.isDark != isDark;
  }
}

/// Bottom sheet completo de tutorial de medição (pode abrir focado em 1 região).
class MeasurementGuideSheet extends StatefulWidget {
  final Color accentColor;
  final String? initialKey;

  const MeasurementGuideSheet({
    super.key,
    required this.accentColor,
    this.initialKey,
  });

  static void show(
    BuildContext context, {
    required Color accentColor,
    String? initialKey,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MeasurementGuideSheet(
        accentColor: accentColor,
        initialKey: initialKey,
      ),
    );
  }

  @override
  State<MeasurementGuideSheet> createState() => _MeasurementGuideSheetState();
}

class _MeasurementGuideSheetState extends State<MeasurementGuideSheet> {
  late String _selectedKey;

  @override
  void initState() {
    super.initState();
    _selectedKey = widget.initialKey ?? 'cintura';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF161618) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = isDark ? Colors.white60 : const Color(0xFF6E6E73);
    final subtleBg = (isDark ? Colors.white : Colors.black).withOpacity(0.045);
    final subtleBorder =
        (isDark ? Colors.white : Colors.black).withOpacity(0.08);

    final activeItem = MeasurementGuideData.byKey(_selectedKey);
    final bool isTorsoFocused = _selectedKey == 'cintura' ||
        _selectedKey == 'abdomen' ||
        _selectedKey == 'quadril';

    final Color stateBadgeColor = activeItem.isContracted
        ? Colors.orangeAccent
        : (isDark ? Colors.lightBlueAccent : const Color(0xFF0284C7));

    return DraggableScrollableSheet(
      initialChildSize: 0.86,
      minChildSize: 0.55,
      maxChildSize: 0.94,
      builder: (ctx, scrollCtrl) {
        return Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: subtleBorder)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: (isDark ? Colors.white : Colors.black)
                      .withOpacity(0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                child: Row(
                  children: [
                    Icon(Icons.straighten_rounded,
                        color: widget.accentColor, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "Guia de Medição Corporal",
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: muted),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              // Pílulas de seleção de região
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: MeasurementGuideData.items.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (_, idx) {
                    final item = MeasurementGuideData.items[idx];
                    final selected = item.key == _selectedKey;
                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedKey = item.key);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected
                              ? widget.accentColor.withOpacity(0.18)
                              : subtleBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color:
                                selected ? widget.accentColor : subtleBorder,
                            width: selected ? 1.3 : 1,
                          ),
                        ),
                        child: Text(
                          item.title.split(' ').first,
                          style: TextStyle(
                            color: selected ? widget.accentColor : textPrimary,
                            fontSize: 11.5,
                            fontWeight:
                                selected ? FontWeight.w900 : FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  children: [
                    // Card principal da região selecionada
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: subtleBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: subtleBorder),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (activeItem.lineYFraction != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 8),
                              decoration: BoxDecoration(
                                color: (isDark ? Colors.black : Colors.white)
                                    .withOpacity(0.5),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: BodyTapeSilhouette(
                                activeItem: activeItem,
                                accentColor: widget.accentColor,
                                height: 175,
                              ),
                            ),
                            const SizedBox(width: 14),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        activeItem.title,
                                        style: TextStyle(
                                          color: textPrimary,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: stateBadgeColor.withOpacity(0.16),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                        color:
                                            stateBadgeColor.withOpacity(0.45)),
                                  ),
                                  child: Text(
                                    activeItem.isContracted
                                        ? "💪 Músculo ${activeItem.stateLabel}"
                                        : "🧘 ${activeItem.stateLabel}",
                                    style: TextStyle(
                                      color: stateBadgeColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                _infoBlock(
                                  "ONDE PASSAR A FITA",
                                  activeItem.whereToMeasure,
                                  textPrimary,
                                  muted,
                                ),
                                const SizedBox(height: 8),
                                _infoBlock(
                                  "COMO FAZER",
                                  activeItem.howToMeasure,
                                  textPrimary,
                                  muted,
                                ),
                                const SizedBox(height: 8),
                                _infoBlock(
                                  "EVITE ESSE ERRO",
                                  activeItem.commonMistake,
                                  Colors.orangeAccent,
                                  muted,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Card especial: Cintura vs Abdômen vs Quadril
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isTorsoFocused
                            ? widget.accentColor.withOpacity(0.08)
                            : subtleBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isTorsoFocused
                              ? widget.accentColor.withOpacity(0.35)
                              : subtleBorder,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.help_outline_rounded,
                                  size: 18, color: widget.accentColor),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  "Cintura vs. Abdômen vs. Quadril",
                                  style: TextStyle(
                                    color: textPrimary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "A dúvida mais comum! Veja exatamente onde fica cada linha no tronco:",
                            style: TextStyle(color: muted, fontSize: 11.5),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              BodyTapeSilhouette(
                                showTorsoComparison: true,
                                accentColor: widget.accentColor,
                                height: 165,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _torsoLegendItem(
                                      color: const Color(0xFF10B981),
                                      title: "1. Cintura (Relaxado)",
                                      desc:
                                          "Parte mais estreita do tronco, ~2–3 dedos acima do umbigo.",
                                      textPrimary: textPrimary,
                                      muted: muted,
                                    ),
                                    const SizedBox(height: 10),
                                    _torsoLegendItem(
                                      color: Colors.orangeAccent,
                                      title: "2. Abdômen (Relaxado)",
                                      desc:
                                          "Bem na linha do umbigo, sem encolher a barriga.",
                                      textPrimary: textPrimary,
                                      muted: muted,
                                    ),
                                    const SizedBox(height: 10),
                                    _torsoLegendItem(
                                      color: Colors.purpleAccent,
                                      title: "3. Quadril (Relaxado)",
                                      desc:
                                          "Parte mais larga dos glúteos, com os pés juntos.",
                                      textPrimary: textPrimary,
                                      muted: muted,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Regras de Ouro
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: subtleBg,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: subtleBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "REGRAS DE OURO PARA MEDIR CERTO",
                            style: TextStyle(
                              color: widget.accentColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...MeasurementGuideData.goldenRules.map(
                            (rule) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.check_circle_rounded,
                                      size: 14, color: widget.accentColor),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      rule,
                                      style: TextStyle(
                                        color: textPrimary.withOpacity(0.88),
                                        fontSize: 12,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _infoBlock(
      String label, String text, Color titleColor, Color bodyColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: titleColor.withOpacity(0.85),
            fontSize: 9.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          text,
          style: TextStyle(
            color: bodyColor,
            fontSize: 11.5,
            height: 1.32,
          ),
        ),
      ],
    );
  }

  Widget _torsoLegendItem({
    required Color color,
    required String title,
    required String desc,
    required Color textPrimary,
    required Color muted,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 10,
          height: 10,
          margin: const EdgeInsets.only(top: 3),
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                desc,
                style: TextStyle(color: muted, fontSize: 11, height: 1.25),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
