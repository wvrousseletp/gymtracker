import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/diet.dart';
import '../models/planner_state.dart';
import '../models/workout_log.dart';
import 'glass_card.dart';

class WeeklyReportSection extends StatefulWidget {
  final PlannerState state;
  final Color accentColor;

  const WeeklyReportSection({
    super.key,
    required this.state,
    required this.accentColor,
  });

  @override
  State<WeeklyReportSection> createState() => _WeeklyReportSectionState();
}

class _WeeklyReportSectionState extends State<WeeklyReportSection> {
  int _weekOffset = 0; // 0 = semana atual, -1 = semana passada, etc.
  int? _expandedWeekday;

  static const List<String> _monthShort = [
    'jan',
    'fev',
    'mar',
    'abr',
    'mai',
    'jun',
    'jul',
    'ago',
    'set',
    'out',
    'nov',
    'dez',
  ];

  static const List<String> _dayShort = [
    'Seg',
    'Ter',
    'Qua',
    'Qui',
    'Sex',
    'Sáb',
    'Dom',
  ];

  static const List<String> _dayInitial = [
    'S',
    'T',
    'Q',
    'Q',
    'S',
    'S',
    'D',
  ];

  DateTime _mondayOfOffset(int offset) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    return thisMonday.add(Duration(days: offset * 7));
  }

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  DateTime? _parseLocalDay(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return null;
    final l = dt.toLocal();
    return DateTime(l.year, l.month, l.day);
  }

  List<WorkoutLog> _logsInRange(DateTime start, DateTime endExclusive) {
    return widget.state.history.where((log) {
      if (log.isRestDayLog) return false;
      final d = _parseLocalDay(log.date);
      if (d == null) return false;
      return !d.isBefore(start) && d.isBefore(endExclusive);
    }).toList();
  }

  String _normalizeMuscle(String raw) {
    final m = raw.trim();
    if (m.isEmpty || m.toLowerCase() == 'geral') return '';
    return m;
  }

  bool _isMajorGroupTrained(Map<String, int> muscleSets, String keyword) {
    final k = keyword.toLowerCase();
    for (final entry in muscleSets.entries) {
      final name = entry.key.toLowerCase();
      if (k == 'pernas' &&
          (name.contains('perna') ||
              name.contains('quad') ||
              name.contains('posterior') ||
              name.contains('coxa') ||
              name.contains('glút') ||
              name.contains('glut') ||
              name.contains('panturr'))) {
        return true;
      }
      if (k == 'costas' &&
          (name.contains('costa') ||
              name.contains('dorsal') ||
              name.contains('lombar') ||
              name.contains('trap'))) {
        return true;
      }
      if (k == 'peito' && (name.contains('peit') || name.contains('peitor'))) {
        return true;
      }
      if (k == 'ombro' && (name.contains('ombro') || name.contains('delto'))) {
        return true;
      }
    }
    return false;
  }

  String _formatVolume(double kg) {
    if (kg >= 1000) {
      return '${(kg / 1000).toStringAsFixed(1).replaceAll('.', ',')} t';
    }
    return '${kg.toStringAsFixed(0)} kg';
  }

  String _formatDuration(int seconds) {
    final mins = (seconds / 60).round();
    if (mins < 60) return '$mins min';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}min';
  }

  String _formatRange(DateTime monday) {
    final sunday = monday.add(const Duration(days: 6));
    if (monday.month == sunday.month) {
      return '${monday.day}–${sunday.day} ${_monthShort[sunday.month - 1]}';
    }
    return '${monday.day} ${_monthShort[monday.month - 1]}–${sunday.day} ${_monthShort[sunday.month - 1]}';
  }

  String _weekLabel(int offset) {
    if (offset == 0) return 'Esta semana';
    if (offset == -1) return 'Semana passada';
    return 'Há ${offset.abs()} sem.';
  }

  String? _deltaLabel(double current, double previous, {bool isDays = false}) {
    if (isDays) {
      final diff = (current - previous).round();
      if (diff == 0) return 'igual à ant.';
      return diff > 0 ? '+$diff dia${diff > 1 ? 's' : ''}' : '$diff dia${diff < -1 ? 's' : ''}';
    }
    if (previous <= 0) return null;
    final pct = (((current - previous) / previous) * 100).round();
    if (pct == 0) return '0%';
    return pct > 0 ? '+$pct%' : '$pct%';
  }

  _WeeklyWaterSummary _computeWaterSummary(DateTime monday) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayKey = _dateKey(today);
    final history = widget.state.dietHistory;
    int sum = 0;
    int daysWithData = 0;
    int target = widget.state.diet.waterGoalMl > 0
        ? widget.state.diet.waterGoalMl
        : 2000;

    for (int i = 0; i < 7; i++) {
      final d = monday.add(Duration(days: i));
      if (d.isAfter(today)) break;
      final key = _dateKey(d);
      if (key == todayKey) {
        if (widget.state.diet.waterIntakeMl > 0) {
          sum += widget.state.diet.waterIntakeMl;
          daysWithData++;
        }
      } else {
        final DietHistoryDay? day = history[key];
        if (day != null && day.waterIntakeMl > 0) {
          sum += day.waterIntakeMl;
          daysWithData++;
          if (day.waterGoalMl > 0) target = day.waterGoalMl;
        }
      }
    }

    return _WeeklyWaterSummary(
      avgMl: daysWithData > 0 ? (sum / daysWithData).round() : 0,
      goalMl: target,
      daysTracked: daysWithData,
    );
  }

  void _copyWeeklySummary({
    required DateTime monday,
    required int trainedDaysCount,
    required int weeklyGoal,
    required double totalVolume,
    required int totalDurationSec,
    required int totalSets,
    required int weekPrCount,
    required Map<int, List<WorkoutLog>> byWeekday,
    required List<MapEntry<String, int>> sortedMuscles,
  }) {
    final buf = StringBuffer();
    buf.writeln(
        '📊 Relatório Semanal (${_formatRange(monday)} • ${_weekLabel(_weekOffset)})');
    buf.writeln('• Dias treinados: $trainedDaysCount/$weeklyGoal');
    buf.writeln('• Volume total: ${_formatVolume(totalVolume)}');
    buf.writeln('• Tempo total: ${_formatDuration(totalDurationSec)}');
    buf.writeln('• Séries concluídas: $totalSets');
    if (weekPrCount > 0) {
      buf.writeln('• Novos PRs: $weekPrCount');
    }
    buf.writeln();
    buf.writeln('🗓️ Dia a dia:');
    for (int wd = 1; wd <= 7; wd++) {
      final logs = byWeekday[wd] ?? const [];
      if (logs.isEmpty) {
        buf.writeln('• ${_dayShort[wd - 1]}: Descanso');
      } else {
        final names = logs.map((l) => l.name.trim()).where((n) => n.isNotEmpty).toSet().join(' • ');
        final muscles = <String>{};
        for (final l in logs) {
          for (final ex in l.exercises) {
            if (ex.completedSets <= 0) continue;
            final m = _normalizeMuscle(ex.muscle);
            if (m.isNotEmpty) muscles.add(m);
          }
        }
        final dur = logs.fold<int>(0, (s, l) => s + l.duration);
        final muscleStr = muscles.isNotEmpty ? ' [${muscles.join(', ')}]' : '';
        buf.writeln(
            '• ${_dayShort[wd - 1]}: $names (${_formatDuration(dur)})$muscleStr');
      }
    }
    if (sortedMuscles.isNotEmpty) {
      buf.writeln();
      buf.writeln('💪 Séries por músculo:');
      for (final entry in sortedMuscles) {
        buf.writeln('• ${entry.key}: ${entry.value} séries');
      }
    }

    Clipboard.setData(ClipboardData(text: buf.toString().trim()));
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Resumo da semana copiado!'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final textMuted = isDark ? Colors.white60 : const Color(0xFF6E6E73);
    final greenColor = isDark ? Colors.greenAccent : const Color(0xFF1E8E3E);
    final redColor = isDark ? Colors.redAccent : const Color(0xFFD93025);
    final subtleBg =
        (isDark ? Colors.white : Colors.black).withOpacity(isDark ? 0.05 : 0.04);
    final subtleBorder =
        (isDark ? Colors.white : Colors.black).withOpacity(0.07);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = _mondayOfOffset(_weekOffset);
    final nextMonday = monday.add(const Duration(days: 7));
    final prevMonday = monday.subtract(const Duration(days: 7));

    final weekLogs = _logsInRange(monday, nextMonday);
    final prevLogs = _logsInRange(prevMonday, monday);

    final Map<int, List<WorkoutLog>> byWeekday = {};
    final Set<String> trainedDayKeys = {};
    final Map<String, int> muscleSets = {};
    double totalVolume = 0;
    int totalDurationSec = 0;
    int totalSets = 0;
    WorkoutLog? biggestWorkout;

    for (final log in weekLogs) {
      final d = _parseLocalDay(log.date);
      if (d != null) {
        trainedDayKeys.add(_dateKey(d));
        byWeekday.putIfAbsent(d.weekday, () => []).add(log);
      }
      totalVolume += log.totalWeight;
      totalDurationSec += log.duration;
      totalSets += log.completedSets;
      if (biggestWorkout == null ||
          log.totalWeight > biggestWorkout.totalWeight ||
          (biggestWorkout.totalWeight == 0 &&
              log.duration > biggestWorkout.duration)) {
        biggestWorkout = log;
      }
      for (final ex in log.exercises) {
        if (ex.completedSets <= 0) continue;
        final m = _normalizeMuscle(ex.muscle);
        if (m.isNotEmpty) {
          muscleSets[m] = (muscleSets[m] ?? 0) + ex.completedSets;
        }
      }
    }

    final Set<String> prevTrainedDays = {};
    double prevVolume = 0;
    int prevDurationSec = 0;
    int prevSets = 0;
    for (final log in prevLogs) {
      final d = _parseLocalDay(log.date);
      if (d != null) prevTrainedDays.add(_dateKey(d));
      prevVolume += log.totalWeight;
      prevDurationSec += log.duration;
      prevSets += log.completedSets;
    }

    // PRs batidos na semana selecionada
    final weekPrExercises = <String>[];
    widget.state.prs.forEach((exerciseName, pr) {
      final d = _parseLocalDay(pr.date);
      if (d != null && !d.isBefore(monday) && d.isBefore(nextMonday)) {
        weekPrExercises.add(exerciseName);
      }
    });

    final sortedMuscles = muscleSets.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxMuscleSets =
        sortedMuscles.isNotEmpty ? sortedMuscles.first.value : 1;

    final majorGroups = ['Peito', 'Costas', 'Pernas', 'Ombro'];
    final missingGroups = majorGroups
        .where((g) => !_isMajorGroupTrained(muscleSets, g))
        .toList();

    final weeklyGoal =
        widget.state.streak.weeklyGoal > 0 ? widget.state.streak.weeklyGoal : 4;
    final trainedDaysCount = trainedDayKeys.length;
    final goalReached = trainedDaysCount >= weeklyGoal;

    final water = _computeWaterSummary(monday);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Cabeçalho com navegação de semana + botão copiar
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Relatório Semanal',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_formatRange(monday)} • ${_weekLabel(_weekOffset)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: textMuted,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () {
                HapticFeedback.selectionClick();
                _copyWeeklySummary(
                  monday: monday,
                  trainedDaysCount: trainedDaysCount,
                  weeklyGoal: weeklyGoal,
                  totalVolume: totalVolume,
                  totalDurationSec: totalDurationSec,
                  totalSets: totalSets,
                  weekPrCount: weekPrExercises.length,
                  byWeekday: byWeekday,
                  sortedMuscles: sortedMuscles,
                );
              },
              tooltip: 'Copiar resumo da semana',
              icon: Icon(Icons.copy_rounded, size: 19, color: textMuted),
              style: IconButton.styleFrom(
                backgroundColor: subtleBg,
                padding: const EdgeInsets.all(8),
                minimumSize: Size.zero,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              decoration: BoxDecoration(
                color: subtleBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: subtleBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _weekOffset--;
                        _expandedWeekday = null;
                      });
                    },
                    icon: Icon(Icons.chevron_left_rounded,
                        size: 20, color: textPrimary),
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(),
                  ),
                  IconButton(
                    onPressed: _weekOffset < 0
                        ? () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _weekOffset++;
                              _expandedWeekday = null;
                            });
                          }
                        : null,
                    icon: Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: _weekOffset < 0
                          ? textPrimary
                          : textMuted.withOpacity(0.35),
                    ),
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // KPIs 2x2
        Row(
          children: [
            Expanded(
              child: _KpiTile(
                icon: Icons.calendar_today_rounded,
                label: 'Dias treinados',
                value: '$trainedDaysCount/$weeklyGoal',
                delta: goalReached
                    ? 'Meta batida!'
                    : _deltaLabel(
                        trainedDaysCount.toDouble(),
                        prevTrainedDays.length.toDouble(),
                        isDays: true,
                      ),
                deltaPositive: goalReached ||
                    trainedDaysCount >= prevTrainedDays.length,
                accentColor: goalReached ? greenColor : widget.accentColor,
                isDark: isDark,
                textPrimary: textPrimary,
                textMuted: textMuted,
                greenColor: greenColor,
                redColor: redColor,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _KpiTile(
                icon: Icons.fitness_center_rounded,
                label: 'Volume total',
                value: _formatVolume(totalVolume),
                delta: _deltaLabel(totalVolume, prevVolume),
                deltaPositive: totalVolume >= prevVolume,
                accentColor: widget.accentColor,
                isDark: isDark,
                textPrimary: textPrimary,
                textMuted: textMuted,
                greenColor: greenColor,
                redColor: redColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _KpiTile(
                icon: Icons.timer_outlined,
                label: 'Tempo total',
                value: _formatDuration(totalDurationSec),
                delta: _deltaLabel(
                    totalDurationSec.toDouble(), prevDurationSec.toDouble()),
                deltaPositive: totalDurationSec >= prevDurationSec,
                accentColor: widget.accentColor,
                isDark: isDark,
                textPrimary: textPrimary,
                textMuted: textMuted,
                greenColor: greenColor,
                redColor: redColor,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _KpiTile(
                icon: Icons.layers_outlined,
                label: 'Séries concluídas',
                value: '$totalSets',
                delta: weekPrExercises.isNotEmpty
                    ? '${weekPrExercises.length} PR${weekPrExercises.length > 1 ? 's' : ''} 🏆'
                    : _deltaLabel(totalSets.toDouble(), prevSets.toDouble()),
                deltaPositive:
                    weekPrExercises.isNotEmpty || totalSets >= prevSets,
                accentColor: weekPrExercises.isNotEmpty
                    ? Colors.amber
                    : widget.accentColor,
                isDark: isDark,
                textPrimary: textPrimary,
                textMuted: textMuted,
                greenColor: greenColor,
                redColor: redColor,
              ),
            ),
          ],
        ),

        // Destaques rápidos + hidratação média
        if (biggestWorkout != null ||
            sortedMuscles.isNotEmpty ||
            water.daysTracked > 0) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (biggestWorkout != null)
                _HighlightChip(
                  icon: Icons.local_fire_department_rounded,
                  color: widget.accentColor,
                  label: 'Maior treino: ${biggestWorkout.name}',
                  isDark: isDark,
                  textPrimary: textPrimary,
                ),
              if (sortedMuscles.isNotEmpty)
                _HighlightChip(
                  icon: Icons.star_rounded,
                  color: Colors.amber,
                  label: 'Foco: ${sortedMuscles.first.key}',
                  isDark: isDark,
                  textPrimary: textPrimary,
                ),
              if (water.daysTracked > 0)
                _HighlightChip(
                  icon: Icons.water_drop_rounded,
                  color: Colors.cyan,
                  label:
                      'Água: ${water.avgMl}/${water.goalMl} ml/dia',
                  isDark: isDark,
                  textPrimary: textPrimary,
                ),
            ],
          ),
        ],

        const SizedBox(height: 14),

        // Linha do tempo Seg → Dom
        GlassCard(
          useBlur: false,
          borderRadius: 20,
          borderColor: subtleBorder,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.view_week_rounded,
                      size: 16, color: widget.accentColor),
                  const SizedBox(width: 6),
                  Text(
                    'Dia a dia (Seg–Dom)',
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...List.generate(7, (idx) {
                final wd = idx + 1;
                final date = monday.add(Duration(days: idx));
                final isToday = _dateKey(date) == _dateKey(today);
                final isFuture = date.isAfter(today);
                final logs = byWeekday[wd] ?? const [];
                final hasWorkout = logs.isNotEmpty;
                final isExpanded = _expandedWeekday == wd;

                final muscles = <String>{};
                int dayDur = 0;
                double dayVol = 0;
                for (final l in logs) {
                  dayDur += l.duration;
                  dayVol += l.totalWeight;
                  for (final ex in l.exercises) {
                    if (ex.completedSets <= 0) continue;
                    final m = _normalizeMuscle(ex.muscle);
                    if (m.isNotEmpty) muscles.add(m);
                  }
                }
                final workoutTitle = logs
                    .map((l) => l.name.trim())
                    .where((n) => n.isNotEmpty)
                    .toSet()
                    .join(' • ');

                return Container(
                  margin: EdgeInsets.only(bottom: idx < 6 ? 7 : 0),
                  decoration: BoxDecoration(
                    color: isToday
                        ? widget.accentColor.withOpacity(isDark ? 0.12 : 0.09)
                        : (hasWorkout ? subtleBg : Colors.transparent),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: isToday
                          ? widget.accentColor.withOpacity(0.45)
                          : (hasWorkout ? subtleBorder : Colors.transparent),
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: hasWorkout
                        ? () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _expandedWeekday = isExpanded ? null : wd;
                            });
                          }
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: hasWorkout
                                      ? widget.accentColor
                                          .withOpacity(isDark ? 0.22 : 0.16)
                                      : subtleBg,
                                  border: Border.all(
                                    color: hasWorkout
                                        ? widget.accentColor.withOpacity(0.55)
                                        : (isToday
                                            ? widget.accentColor
                                            : subtleBorder),
                                  ),
                                ),
                                child: Text(
                                  _dayInitial[idx],
                                  style: TextStyle(
                                    color: hasWorkout || isToday
                                        ? (hasWorkout
                                            ? widget.accentColor
                                            : textPrimary)
                                        : textMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          '${_dayShort[idx]} ${date.day}',
                                          style: TextStyle(
                                            color: textMuted,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (isToday) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 5, vertical: 1),
                                            decoration: BoxDecoration(
                                              color: widget.accentColor
                                                  .withOpacity(0.18),
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: Text(
                                              'HOJE',
                                              style: TextStyle(
                                                color: widget.accentColor,
                                                fontSize: 8.5,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      hasWorkout
                                          ? workoutTitle
                                          : (isFuture ? '—' : 'Descanso'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: hasWorkout
                                            ? textPrimary
                                            : textMuted.withOpacity(0.75),
                                        fontSize: 13,
                                        fontWeight: hasWorkout
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                      ),
                                    ),
                                    if (muscles.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 4,
                                        runSpacing: 4,
                                        children: muscles
                                            .take(4)
                                            .map(
                                              (m) => Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: widget.accentColor
                                                      .withOpacity(0.12),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  m,
                                                  style: TextStyle(
                                                    color: widget.accentColor,
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (hasWorkout) ...[
                                const SizedBox(width: 6),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      _formatDuration(dayDur),
                                      style: TextStyle(
                                        color: textPrimary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (dayVol > 0)
                                      Text(
                                        _formatVolume(dayVol),
                                        style: TextStyle(
                                          color: textMuted,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  isExpanded
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                  size: 18,
                                  color: textMuted,
                                ),
                              ],
                            ],
                          ),
                          if (isExpanded && hasWorkout) ...[
                            const SizedBox(height: 8),
                            Divider(height: 1, color: subtleBorder),
                            const SizedBox(height: 6),
                            ...logs.expand((log) => log.exercises
                                .where((e) => e.completedSets > 0)
                                .map((ex) {
                              final wStr = ex.weight > 0
                                  ? '${ex.weight.toStringAsFixed(1).replaceAll('.0', '')} kg'
                                  : '';
                              final detail = wStr.isNotEmpty
                                  ? '${ex.completedSets} séries • $wStr × ${ex.reps}'
                                  : '${ex.completedSets} séries • ${ex.reps} reps';
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        ex.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: textPrimary.withOpacity(0.9),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      detail,
                                      style: TextStyle(
                                        color: textMuted,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            })),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),

        // Distribuição muscular da semana
        if (sortedMuscles.isNotEmpty) ...[
          const SizedBox(height: 12),
          GlassCard(
            useBlur: false,
            borderRadius: 20,
            borderColor: subtleBorder,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.bar_chart_rounded,
                        size: 16, color: widget.accentColor),
                    const SizedBox(width: 6),
                    Text(
                      'Músculos treinados na semana',
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...sortedMuscles.take(7).map((entry) {
                  final frac = (entry.value / maxMuscleSets).clamp(0.0, 1.0);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              entry.key,
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${entry.value} série${entry.value > 1 ? 's' : ''}',
                              style: TextStyle(
                                color: textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: LinearProgressIndicator(
                            value: frac,
                            minHeight: 6,
                            backgroundColor: subtleBg,
                            valueColor: AlwaysStoppedAnimation<Color>(
                                widget.accentColor),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                if (missingGroups.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Sem séries nesta semana: ${missingGroups.join(', ')}',
                    style: TextStyle(
                      color: textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _WeeklyWaterSummary {
  final int avgMl;
  final int goalMl;
  final int daysTracked;

  const _WeeklyWaterSummary({
    required this.avgMl,
    required this.goalMl,
    required this.daysTracked,
  });
}

class _KpiTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? delta;
  final bool deltaPositive;
  final Color accentColor;
  final bool isDark;
  final Color textPrimary;
  final Color textMuted;
  final Color greenColor;
  final Color redColor;

  const _KpiTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.delta,
    required this.deltaPositive,
    required this.accentColor,
    required this.isDark,
    required this.textPrimary,
    required this.textMuted,
    required this.greenColor,
    required this.redColor,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      useBlur: false,
      borderRadius: 18,
      borderColor: (isDark ? Colors.white : Colors.black).withOpacity(0.06),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: accentColor),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: textPrimary,
              fontSize: 19,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.3,
            ),
          ),
          if (delta != null) ...[
            const SizedBox(height: 2),
            Text(
              delta!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: deltaPositive ? greenColor : redColor,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HighlightChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final bool isDark;
  final Color textPrimary;

  const _HighlightChip({
    required this.icon,
    required this.color,
    required this.label,
    required this.isDark,
    required this.textPrimary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
