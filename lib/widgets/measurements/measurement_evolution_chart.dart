import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/medidas.dart';
import '../glass_card.dart';

class MeasurementEvolutionChart extends StatefulWidget {
  final List<BodyMeasurement> measurements; // newest first
  final Color accentColor;

  const MeasurementEvolutionChart({
    super.key,
    required this.measurements,
    required this.accentColor,
  });

  @override
  State<MeasurementEvolutionChart> createState() =>
      _MeasurementEvolutionChartState();
}

class _MeasurementEvolutionChartState extends State<MeasurementEvolutionChart> {
  String _selectedMetric = 'peso';

  static const _metrics = <({
    String key,
    String label,
    String unit,
    bool lowerIsBetter,
  })>[
    (key: 'peso', label: 'Peso', unit: 'kg', lowerIsBetter: false),
    (key: 'gordura', label: 'Gordura', unit: '%', lowerIsBetter: true),
    (key: 'cintura', label: 'Cintura', unit: 'cm', lowerIsBetter: true),
    (key: 'abdomen', label: 'Abdômen', unit: 'cm', lowerIsBetter: true),
    (key: 'peito', label: 'Peito', unit: 'cm', lowerIsBetter: false),
    (key: 'ombros', label: 'Ombros', unit: 'cm', lowerIsBetter: false),
    (key: 'quadril', label: 'Quadril', unit: 'cm', lowerIsBetter: false),
    (key: 'bracoDir', label: 'Braço Dir', unit: 'cm', lowerIsBetter: false),
    (key: 'coxaDir', label: 'Coxa Dir', unit: 'cm', lowerIsBetter: false),
    (key: 'pantDir', label: 'Pant. Dir', unit: 'cm', lowerIsBetter: false),
  ];

  double _valueFor(BodyMeasurement m, String key) {
    switch (key) {
      case 'peso':
        return m.peso;
      case 'gordura':
        return m.gordura;
      case 'cintura':
        return m.cintura;
      case 'abdomen':
        return m.abdomen;
      case 'peito':
        return m.peito;
      case 'ombros':
        return m.ombros;
      case 'quadril':
        return m.quadril;
      case 'bracoDir':
        return m.bracoDir > 0 ? m.bracoDir : m.bracoEsq;
      case 'coxaDir':
        return m.coxaDir > 0 ? m.coxaDir : m.coxaEsq;
      case 'pantDir':
        return m.panturrilhaDir > 0 ? m.panturrilhaDir : m.panturrilhaEsq;
      default:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = isDark ? Colors.white54 : const Color(0xFF6E6E73);
    final greenColor = isDark ? Colors.greenAccent : const Color(0xFF1E8E3E);

    // Filtra apenas métricas que têm pelo menos 1 registro > 0
    final availableMetrics = _metrics.where((mt) {
      return widget.measurements.any((m) => _valueFor(m, mt.key) > 0);
    }).toList();

    if (availableMetrics.isEmpty) return const SizedBox.shrink();

    final currentMetric = availableMetrics.firstWhere(
      (mt) => mt.key == _selectedMetric,
      orElse: () => availableMetrics.first,
    );

    // Ordena do mais antigo para o mais recente
    final ordered = List<BodyMeasurement>.from(widget.measurements)
      ..sort((a, b) => a.date.compareTo(b.date));

    final points = <({String date, double value})>[];
    for (final m in ordered) {
      final v = _valueFor(m, currentMetric.key);
      if (v > 0) {
        points.add((date: m.date, value: v));
      }
    }

    if (points.length < 2) {
      return const SizedBox.shrink();
    }

    final firstVal = points.first.value;
    final lastVal = points.last.value;
    final diff = lastVal - firstVal;
    final isGood =
        currentMetric.lowerIsBetter ? diff <= 0 : diff >= 0;
    final diffColor = diff.abs() < 0.05
        ? muted
        : (isGood ? greenColor : Colors.orangeAccent);

    final minVal = points.map((p) => p.value).reduce((a, b) => a < b ? a : b);
    final maxVal = points.map((p) => p.value).reduce((a, b) => a > b ? a : b);
    final pad = ((maxVal - minVal) * 0.25).clamp(0.5, 5.0);

    String shortDate(String d) {
      final parts = d.split('-');
      if (parts.length == 3) return "${parts[2]}/${parts[1]}";
      return d;
    }

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      borderColor: widget.accentColor.withOpacity(0.22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.show_chart_rounded,
                  color: widget.accentColor, size: 18),
              const SizedBox(width: 6),
              Text(
                "Evolução",
                style: TextStyle(
                  color: textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              Text(
                "${lastVal.toStringAsFixed(1)} ${currentMetric.unit}",
                style: TextStyle(
                  color: textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: diffColor.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  "${diff > 0 ? '+' : ''}${diff.toStringAsFixed(1)} ${currentMetric.unit}",
                  style: TextStyle(
                    color: diffColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: availableMetrics.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, idx) {
                final mt = availableMetrics[idx];
                final selected = mt.key == currentMetric.key;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedMetric = mt.key);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? widget.accentColor.withOpacity(0.18)
                          : (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.05),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected
                            ? widget.accentColor
                            : (isDark ? Colors.white : Colors.black)
                                .withOpacity(0.07),
                      ),
                    ),
                    child: Text(
                      mt.label,
                      style: TextStyle(
                        color: selected ? widget.accentColor : muted,
                        fontSize: 10.5,
                        fontWeight:
                            selected ? FontWeight.w900 : FontWeight.w600,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 135,
            child: LineChart(
              LineChartData(
                minY: (minVal - pad).clamp(0.0, double.infinity),
                maxY: maxVal + pad,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: ((maxVal - minVal) / 3).clamp(0.5, 20.0),
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: (isDark ? Colors.white : Colors.black)
                        .withOpacity(0.06),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 38,
                      getTitlesWidget: (val, _) => Text(
                        (maxVal - minVal) < 4
                            ? val.toStringAsFixed(1)
                            : val.toStringAsFixed(0),
                        style: TextStyle(color: muted, fontSize: 9.5),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: (points.length / 4).ceilToDouble().clamp(1, 10),
                      getTitlesWidget: (val, _) {
                        if (val != val.roundToDouble()) {
                          return const SizedBox.shrink();
                        }
                        final idx = val.toInt();
                        if (idx < 0 || idx >= points.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            shortDate(points[idx].date),
                            style: TextStyle(color: muted, fontSize: 9.5),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    tooltipBgColor:
                        isDark ? const Color(0xFF2C2C2E) : Colors.black87,
                    getTooltipItems: (spots) => spots.map((spot) {
                      final idx = spot.x.toInt();
                      final d = (idx >= 0 && idx < points.length)
                          ? shortDate(points[idx].date)
                          : '';
                      return LineTooltipItem(
                        "$d\n${spot.y.toStringAsFixed(1)} ${currentMetric.unit}",
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      );
                    }).toList(),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: points
                        .asMap()
                        .entries
                        .map((e) => FlSpot(e.key.toDouble(), e.value.value))
                        .toList(),
                    isCurved: true,
                    color: widget.accentColor,
                    barWidth: 2.6,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
                        radius: 3.5,
                        color: widget.accentColor,
                        strokeWidth: 1.5,
                        strokeColor: isDark ? Colors.black : Colors.white,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          widget.accentColor.withOpacity(0.24),
                          widget.accentColor.withOpacity(0.0),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
