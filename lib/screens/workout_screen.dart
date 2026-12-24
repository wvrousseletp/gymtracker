import 'profile_dialogs.dart';
import 'routines_screen.dart';
import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../providers/tracker_provider.dart';
import '../providers/workout_provider.dart';
import '../providers/diet_provider.dart';
import '../models/routine.dart';
import '../models/exercise.dart';
import '../models/workout_log.dart';
import '../models/planner_state.dart';
import '../models/engagement.dart';
import '../widgets/glass_card.dart';
import '../widgets/speech_notes_dialog.dart';

import '../widgets/profile_avatar.dart';
import '../utils/app_theme.dart';
import '../utils/pr_utils.dart';
import '../utils/workout_starter.dart';
import '../services/rest_timer_service.dart';
import '../widgets/premium_strength_set_card.dart';
import '../widgets/workout_numpad_sheet.dart';
import '../widgets/plate_calculator_dialog.dart';
import 'exercise_hub_screen.dart';

import '../widgets/premium_cardio_view.dart';
import 'notification_settings_dialog.dart';
import 'app_tutorial_screen.dart';
import 'badges_screen.dart';
import '../services/badges_service.dart';
import '../widgets/free_workout_sheet.dart';

class WorkoutScreen extends StatefulWidget {
  const WorkoutScreen({super.key});

  @override
  State<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends State<WorkoutScreen> {
  static const List<String> _defaultHomeSections = [
    'week_strip',
    'today_workout',
    'hydration',
    'quick_actions',
    'monthly_challenges',
    'quick_routines',
  ];
  static const String _homeOrderPrefsKey = 'home_section_order_v1';
  static const String _homeHiddenPrefsKey = 'home_hidden_sections_v1';

  String _quickRoutineFilter = 'Todos';
  String? _weeklyReportDismissedWeek;
  List<String> _homeSectionOrder = List<String>.from(_defaultHomeSections);
  Set<String> _hiddenHomeSections = {};

  @override
  void initState() {
    super.initState();
    _loadWeeklyReportDismissal();
    _loadHomeLayoutPrefs();
  }

  Future<void> _loadHomeLayoutPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final savedOrder = prefs.getStringList(_homeOrderPrefsKey);
    final savedHidden = prefs.getStringList(_homeHiddenPrefsKey);
    if (!mounted) return;
    setState(() {
      if (savedOrder != null && savedOrder.isNotEmpty) {
        final merged = <String>[
          for (final id in savedOrder)
            if (_defaultHomeSections.contains(id)) id,
          for (final id in _defaultHomeSections)
            if (!savedOrder.contains(id)) id,
        ];
        _homeSectionOrder = merged;
      }
      if (savedHidden != null) {
        _hiddenHomeSections = savedHidden.toSet();
      }
    });
  }

  Future<void> _saveHomeLayoutPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_homeOrderPrefsKey, _homeSectionOrder);
    await prefs.setStringList(
        _homeHiddenPrefsKey, _hiddenHomeSections.toList());
  }

  Future<void> _loadWeeklyReportDismissal() async {
    final prefs = await SharedPreferences.getInstance();
    final week = prefs.getString('weekly_report_dismissed_week');
    if (mounted && week != _weeklyReportDismissedWeek) {
      setState(() => _weeklyReportDismissedWeek = week);
    }
  }

  static String _isoWeekKey(DateTime date) {
    final dayOfYear = date.difference(DateTime(date.year, 1, 1)).inDays;
    return '${date.year}-W${(dayOfYear / 7).floor()}';
  }

  Future<void> _dismissWeeklyReport() async {
    final week = _isoWeekKey(DateTime.now());
    setState(() => _weeklyReportDismissedWeek = week);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('weekly_report_dismissed_week', week);
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) {
      return "BOM DIA";
    } else if (hour >= 12 && hour < 18) {
      return "BOA TARDE";
    } else {
      return "BOA NOITE";
    }
  }

  

  void _showRestDayModal(
      BuildContext context, WorkoutProvider provider, Color accentColor) {
    String selectedReason = 'Recuperação Muscular';
    String customReasonText = '';
    final TextEditingController customController = TextEditingController();

    final reasons = [
      (
        label: 'Recuperação Muscular',
        desc: 'Descanso fisiológico e prevenção de fadiga',
        icon: Icons.battery_charging_full_rounded,
      ),
      (
        label: 'Falta de Tempo',
        desc: 'Compromissos, rotina corrida ou imprevistos',
        icon: Icons.schedule_rounded,
      ),
      (
        label: 'Lesão ou Dor',
        desc: 'Descanso terapêutico para recuperação articular',
        icon: Icons.healing_rounded,
      ),
      (
        label: 'Viagem ou Lazer',
        desc: 'Viagem, descanso programado ou feriado',
        icon: Icons.flight_takeoff_rounded,
      ),
      (
        label: 'Outro Motivo',
        desc: 'Especificar outro motivo personalizado',
        icon: Icons.edit_note_rounded,
      ),
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.75),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final effectiveAccent = ThemeUtils.getAdaptiveColor(
            Provider.of<TrackerProvider>(ctx, listen: false)
                .currentProfile
                .colorAccent,
            isDark: isDark,
          );
          final backgroundColor =
              isDark ? const Color(0xFF1C1C1E) : Colors.white;
          final cardBg =
              isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7);
          final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
          final textSecondary =
              isDark ? Colors.white70 : const Color(0xFF3C3C43);
          final textMuted =
              isDark ? Colors.white54 : const Color(0xFF6E6E73);
          final borderSubtle = isDark
              ? Colors.white.withOpacity(0.12)
              : Colors.black.withOpacity(0.08);

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.85,
              ),
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(
                  color: borderSubtle,
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.6 : 0.15),
                    blurRadius: 30,
                    offset: const Offset(0, -6),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Handle pill
                      Center(
                        child: Container(
                          width: 40,
                          height: 4.5,
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: isDark ? (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : const Color(0xFFAEAEB2)) : Colors.black26,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      // Header
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: effectiveAccent.withOpacity(0.18),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.nightlight_round,
                                color: effectiveAccent, size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              "Registrar Dia de Descanso",
                              style: TextStyle(
                                color: textPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.close_rounded,
                                color: textMuted, size: 22),
                            onPressed: () => Navigator.pop(sheetCtx),
                            splashRadius: 20,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        "Selecione o motivo do descanso de hoje para manter seu histórico organizado:",
                        style: TextStyle(
                          color: textSecondary,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Motivos list
                      ...reasons.map((r) {
                        final isSelected = selectedReason == r.label;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setSheetState(() => selectedReason = r.label);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? effectiveAccent.withOpacity(isDark ? 0.18 : 0.10)
                                    : cardBg,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? effectiveAccent
                                      : borderSubtle,
                                  width: isSelected ? 1.5 : 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? effectiveAccent.withOpacity(0.22)
                                          : (isDark
                                              ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.06)
                                              : Colors.black.withOpacity(0.05)),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      r.icon,
                                      color: isSelected
                                          ? effectiveAccent
                                          : textSecondary,
                                      size: 18,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r.label,
                                          style: TextStyle(
                                            color: textPrimary,
                                            fontWeight: isSelected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          r.desc,
                                          style: TextStyle(
                                            color: isSelected
                                                ? textSecondary
                                                : textMuted,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    isSelected
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    color: isSelected
                                        ? effectiveAccent
                                        : (isDark ? (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : const Color(0xFFAEAEB2)) : Colors.black26),
                                    size: 20,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      if (selectedReason == 'Outro Motivo') ...[
                        const SizedBox(height: 4),
                        TextField(
                          controller: customController,
                          autofocus: true,
                          style: TextStyle(color: textPrimary, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: "Digite o motivo do descanso...",
                            hintStyle: TextStyle(color: textMuted, fontSize: 13),
                            filled: true,
                            fillColor: cardBg,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                  color: effectiveAccent.withOpacity(0.5)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                  color: effectiveAccent, width: 1.5),
                            ),
                          ),
                          onChanged: (val) {
                            customReasonText = val;
                          },
                        ),
                      ],
                      const SizedBox(height: 14),
                      // Info callout
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blueAccent.withOpacity(isDark ? 0.12 : 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: Colors.blueAccent.withOpacity(0.25)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.info_outline_rounded,
                                color: Colors.blueAccent, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                "Os treinos planejados para hoje serão automaticamente adiados para o próximo dia sem quebrar sua sequência.",
                                style: TextStyle(
                                  color: textSecondary,
                                  fontSize: 11.5,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      // Confirm button
                      ElevatedButton(
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          HapticFeedback.lightImpact();
                          final finalReason = (selectedReason == 'Outro Motivo' &&
                                  customReasonText.trim().isNotEmpty)
                              ? customReasonText.trim()
                              : selectedReason;
                          provider.shiftPlannerForward(finalReason);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                  'Descanso registrado ($finalReason). Treinos adiados.'),
                              action: SnackBarAction(
                                label: 'Desfazer',
                                onPressed: () {
                                  provider.undoShiftPlannerForward();
                                },
                              ),
                              behavior: SnackBarBehavior.floating,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                              duration: const Duration(seconds: 4),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: effectiveAccent,
                          foregroundColor: isDark ? Colors.black : Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                          elevation: 0,
                        ),
                        child: const Text(
                          "Confirmar Descanso",
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w900),
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        child: Text(
                          "Cancelar",
                          style: TextStyle(color: textMuted, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
  String _getTodayLabel() {
    final weekday = DateTime.now().weekday;
    switch (weekday) {
      case 1:
        return 'Segunda-feira';
      case 2:
        return 'Terça-feira';
      case 3:
        return 'Quarta-feira';
      case 4:
        return 'Quinta-feira';
      case 5:
        return 'Sexta-feira';
      case 6:
        return 'Sábado';
      case 7:
        return 'Domingo';
      default:
        return 'Segunda-feira';
    }
  }

  bool _isRoutineCompletedToday(String name, List<WorkoutLog> history) {
    final todayStr = DateTime.now().toLocal().toString().substring(0, 10);
    return history.any((log) {
      if (log.name != name) return false;
      try {
        final logDate = DateTime.parse(log.date).toLocal();
        return logDate.toString().substring(0, 10) == todayStr;
      } catch (e) {
        return false;
      }
    });
  }

  bool _isRestDayToday(List<WorkoutLog> history) {
    final todayStr = DateTime.now().toLocal().toString().substring(0, 10);
    return history.any((log) {
      if (!log.isRestDayLog) return false;
      try {
        final logDate = DateTime.parse(log.date).toLocal();
        return logDate.toString().substring(0, 10) == todayStr;
      } catch (e) {
        return false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<WorkoutProvider>(context);
    final activeWorkout = provider.activeWorkout;

    // Alternar visualização com base na presença de um treino ativo
    if (activeWorkout != null) {
      final trackerProvider =
          Provider.of<TrackerProvider>(context, listen: true);
      return ActiveWorkoutView(
          activeWorkout: activeWorkout, provider: trackerProvider);
    } else {
      return _buildIdleView(context, provider);
    }
  }

  
  Widget _buildTipRow(IconData icon, String title, String desc, Color accent) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: accent.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, color: accent, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 2),
                Text(desc, style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 11, height: 1.3)),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildPremiumFilterChip(String label, IconData icon, Color accentColor) {
    final isSelected = _quickRoutineFilter == label;
    return GestureDetector(
      onTap: () {
        setState(() {
          _quickRoutineFilter = label;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? accentColor : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? accentColor : Colors.white.withOpacity(0.1),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: isSelected ? Colors.black : (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.black : (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)),
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const List<String> _monthNames = [
    'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
    'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
  ];

  List<Widget> _buildEngagementCards(
      WorkoutProvider provider, Color accentColor) {
    final cards = <Widget>[];

    final challenges = provider.getMonthlyChallenges();
    if (challenges.isNotEmpty) {
      cards.add(_buildMonthlyChallengesCard(challenges, accentColor));
      cards.add(const SizedBox(height: 12));
    }

    final reportCard = _buildWeeklyReportCard(provider, accentColor);
    if (reportCard != null) {
      cards.add(reportCard);
      cards.add(const SizedBox(height: 12));
    }

    return cards;
  }

  Widget _buildMonthlyChallengesCard(
      List<MonthlyChallenge> challenges, Color accentColor) {
    final monthName = _monthNames[DateTime.now().month - 1];
    final completed = challenges.where((c) => c.isCompleted).length;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final mutedColor = isDark ? Colors.white54 : const Color(0xFF6E6E73);
    final greenColor = isDark ? Colors.greenAccent : const Color(0xFF1E8E3E);

    IconData iconForChallenge(MonthlyChallenge c) {
      final t = c.title.toLowerCase();
      if (t.contains('volume') || t.contains('carga')) {
        return Icons.monitor_weight_outlined;
      }
      if (t.contains('tempo') || t.contains('min')) {
        return Icons.timer_outlined;
      }
      return Icons.fitness_center_rounded;
    }

    String shortTitleForChallenge(MonthlyChallenge c) {
      final t = c.title.toLowerCase();
      if (t.contains('volume') || t.contains('carga')) return "Volume";
      if (t.contains('tempo') || t.contains('min')) return "Tempo";
      if (t.contains('dia')) return "Dias";
      return "Treinos";
    }

    String compactCurrent(MonthlyChallenge c) => c.currentLabel
        .replaceAll(' treinos', '')
        .replaceAll(' treino', '')
        .replaceAll(' dias', '')
        .replaceAll(' dia', '')
        .trim();

    String compactTarget(MonthlyChallenge c) => c.targetLabel
        .replaceAll(' treinos', '')
        .replaceAll(' treino', '')
        .replaceAll(' dias', '')
        .replaceAll(' dia', '')
        .trim();

    return GlassCard(
      padding: const EdgeInsets.all(12),
      borderColor: accentColor.withOpacity(0.22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.emoji_events_outlined, color: accentColor, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  "Desafios de $monthName",
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: (completed == challenges.length
                          ? greenColor
                          : accentColor)
                      .withOpacity(0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  "$completed/${challenges.length}",
                  style: TextStyle(
                    color: completed == challenges.length
                        ? greenColor
                        : accentColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: challenges.asMap().entries.map((entry) {
              final idx = entry.key;
              final c = entry.value;
              final color = c.isCompleted ? greenColor : accentColor;
              return Expanded(
                child: Container(
                  margin: EdgeInsets.only(
                      right: idx < challenges.length - 1 ? 8 : 0),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.white : Colors.black)
                        .withOpacity(0.04),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: c.isCompleted
                          ? greenColor.withOpacity(0.35)
                          : (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.06),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(iconForChallenge(c), size: 13, color: color),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              shortTitleForChallenge(c),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: mutedColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "${compactCurrent(c)}/${compactTarget(c)}",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: c.progress,
                          minHeight: 4,
                          backgroundColor: (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.08),
                          valueColor: AlwaysStoppedAnimation<Color>(color),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildWeekStripModule(WorkoutProvider provider, Color accentColor) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final mutedColor = isDark ? Colors.white54 : const Color(0xFF6E6E73);
    final streak = provider.streak;
    final goal = streak.weeklyGoal > 0 ? streak.weeklyGoal : 1;
    final goalMet = streak.currentWeekCount >= goal;
    final greenColor = isDark ? Colors.greenAccent : const Color(0xFF1E8E3E);
    final statusColor = goalMet ? Colors.amber : greenColor;
    final todayWeekday = DateTime.now().weekday;
    const dayLetters = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];
    final bestThisYear = streak.bestStreakThisYear > streak.consecutiveWeeks
        ? streak.bestStreakThisYear
        : streak.consecutiveWeeks;
    final nextTrophy = BadgesService.nextTrophyForStreak(bestThisYear);

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => BadgesScreen(accentColor: accentColor)),
        );
      },
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        borderColor: goalMet
            ? Colors.amber.withOpacity(0.35)
            : accentColor.withOpacity(0.2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  "Sua Semana (${streak.currentWeekCount}/$goal dias)",
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.blueAccent.withOpacity(
                        streak.availableFreezes > 0 ? 0.16 : 0.06),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.ac_unit,
                        size: 11,
                        color: streak.availableFreezes > 0
                            ? Colors.blueAccent
                            : mutedColor,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        "${streak.availableFreezes}/1",
                        style: TextStyle(
                          color: streak.availableFreezes > 0
                              ? Colors.blueAccent
                              : mutedColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(
                  nextTrophy != null
                      ? "${nextTrophy.icon} $bestThisYear/${nextTrophy.weeks} sem."
                      : "🏆 ${streak.currentYear}",
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right_rounded, size: 15, color: mutedColor),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(7, (idx) {
                final weekday = idx + 1;
                final isToday = weekday == todayWeekday;
                final filled = streak.weekdaysTrained.contains(weekday);
                final isRest = provider.currentWeekRestDays.contains(weekday);
                final restBlue =
                    isDark ? Colors.lightBlueAccent : const Color(0xFF0284C7);
                final isRestDot = !filled && isRest;
                return Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: filled
                        ? statusColor.withOpacity(isDark ? 0.24 : 0.15)
                        : (isRestDot
                            ? Colors.blueAccent
                                .withOpacity(isDark ? 0.22 : 0.14)
                            : (isDark ? Colors.white : Colors.black)
                                .withOpacity(0.04)),
                    border: Border.all(
                      color: isToday
                          ? (isRestDot
                              ? restBlue
                              : textPrimary.withOpacity(0.65))
                          : (filled
                              ? statusColor.withOpacity(0.8)
                              : (isRestDot
                                  ? Colors.blueAccent
                                      .withOpacity(isDark ? 0.75 : 0.65)
                                  : (isDark ? Colors.white : Colors.black)
                                      .withOpacity(0.08))),
                      width: isToday ? 1.8 : 1.1,
                    ),
                  ),
                  child: isRestDot
                      ? Icon(Icons.battery_charging_full_rounded,
                          size: 14, color: restBlue)
                      : Text(
                          dayLetters[idx],
                          style: TextStyle(
                            color: filled
                                ? (isDark ? Colors.white : statusColor)
                                : (isToday ? textPrimary : mutedColor),
                            fontSize: 11,
                            fontWeight: (filled || isToday)
                                ? FontWeight.w900
                                : FontWeight.w600,
                          ),
                        ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionsModule(
      BuildContext context, WorkoutProvider provider, Color accentColor) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final lastRealLog =
        provider.history.where((l) => !l.isRestDayLog).firstOrNull;
    final Routine? lastRoutine = lastRealLog != null
        ? provider.routines
            .where((r) =>
                r.name.trim().toLowerCase() ==
                lastRealLog.name.trim().toLowerCase())
            .firstOrNull
        : null;

    Widget actionPill({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
      bool highlight = false,
    }) {
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              color: highlight
                  ? accentColor.withOpacity(isDark ? 0.16 : 0.12)
                  : (isDark ? const Color(0xFF1C1C1E) : Colors.white),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: highlight
                    ? accentColor.withOpacity(0.38)
                    : (isDark ? Colors.white : Colors.black).withOpacity(0.07),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon,
                    size: 18, color: highlight ? accentColor : textPrimary),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: highlight ? accentColor : textPrimary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        actionPill(
          icon: Icons.add_circle_outline_rounded,
          label: "Treino Livre",
          highlight: true,
          onTap: () {
            FreeWorkoutSheet.show(
              context,
              provider: provider,
              accentColor: accentColor,
              onStart: (routine) {
                WorkoutStarter.startWithCountdown(
                  context,
                  provider,
                  routine,
                  WorkoutRecovery(
                      sleepOk: SleepQuality.okay, pain: [], warmUpDone: false),
                  false,
                );
              },
            );
          },
        ),
        const SizedBox(width: 8),
        if (lastRoutine != null) ...[
          actionPill(
            icon: Icons.replay_rounded,
            label: "Repetir",
            onTap: () => _startRoutineWithPendingCheck(
                context, provider, lastRoutine),
          ),
          const SizedBox(width: 8),
        ],
        actionPill(
          icon: Icons.calculate_outlined,
          label: "Anilhas",
          onTap: () {
            showDialog(
              context: context,
              builder: (_) => PlateCalculatorDialog(accentColor: accentColor),
            );
          },
        ),
        const SizedBox(width: 8),
        actionPill(
          icon: Icons.emoji_events_outlined,
          label: "Troféus",
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => BadgesScreen(accentColor: accentColor)),
            );
          },
        ),
      ],
    );
  }

  Widget _buildHydrationModule(BuildContext context, Color accentColor) {
    final dietProvider = Provider.of<DietProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final int current = dietProvider.diet.waterIntakeMl;
    final int goal =
        dietProvider.diet.waterGoalMl > 0 ? dietProvider.diet.waterGoalMl : 2000;
    final double pct = (current / goal).clamp(0.0, 1.0);
    final int pctInt = ((current / goal) * 100).round();
    final Color waterBlue =
        isDark ? Colors.lightBlueAccent : const Color(0xFF0284C7);

    Widget waterBtn(String label, int delta, {bool primary = false}) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          final next = (current + delta).clamp(0, 20000);
          dietProvider.updateWaterIntake(next);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: primary
                ? waterBlue.withOpacity(isDark ? 0.22 : 0.14)
                : (isDark ? Colors.white : Colors.black).withOpacity(0.05),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: primary
                  ? waterBlue.withOpacity(0.45)
                  : (isDark ? Colors.white : Colors.black).withOpacity(0.08),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: primary ? waterBlue : textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      borderColor: waterBlue.withOpacity(0.24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.water_drop_rounded, color: waterBlue, size: 17),
              const SizedBox(width: 6),
              Text(
                "Hidratação",
                style: TextStyle(
                  color: textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Text(
                "$current / $goal ml ($pctInt%)",
                style: TextStyle(
                  color: pct >= 1.0
                      ? (isDark ? Colors.greenAccent : const Color(0xFF1E8E3E))
                      : waterBlue,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 5,
              backgroundColor: waterBlue.withOpacity(0.14),
              valueColor: AlwaysStoppedAnimation<Color>(waterBlue),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              waterBtn("-250 ml", -250),
              const Spacer(),
              waterBtn("+250 ml", 250, primary: true),
              const SizedBox(width: 8),
              waterBtn("+500 ml", 500, primary: true),
            ],
          ),
        ],
      ),
    );
  }

  void _showCustomizeHomeSheet(BuildContext context, Color accentColor) {
    const labels = <String, ({String title, String subtitle, IconData icon})>{
      'week_strip': (
        title: 'Resumo Semanal',
        subtitle: 'Dias treinados Seg–Dom, gelo e próximo troféu',
        icon: Icons.calendar_view_week_rounded,
      ),
      'today_workout': (
        title: 'Treino de Hoje',
        subtitle: 'Treino planejado ou próximo da sequência',
        icon: Icons.fitness_center_rounded,
      ),
      'hydration': (
        title: 'Hidratação Diária',
        subtitle: 'Controle rápido de água (+250ml / +500ml)',
        icon: Icons.water_drop_rounded,
      ),
      'quick_actions': (
        title: 'Atalhos Rápidos',
        subtitle: 'Treino Livre, Repetir último, Anilhas e Troféus',
        icon: Icons.bolt_rounded,
      ),
      'monthly_challenges': (
        title: 'Desafios do Mês',
        subtitle: 'Metas compactas de treinos, volume e tempo',
        icon: Icons.emoji_events_outlined,
      ),
      'quick_routines': (
        title: 'Treino Rápido',
        subtitle: 'Filtros por categoria e carrossel de modelos',
        icon: Icons.flash_on_rounded,
      ),
    };

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            final textPrimary =
                isDark ? Colors.white : const Color(0xFF1C1C1E);
            final muted = isDark ? Colors.white54 : const Color(0xFF6E6E73);

            return Container(
              margin: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color:
                      (isDark ? Colors.white : Colors.black).withOpacity(0.08),
                ),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.dashboard_customize_outlined,
                              color: accentColor, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Personalizar Página Inicial",
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _homeSectionOrder =
                                    List<String>.from(_defaultHomeSections);
                                _hiddenHomeSections = {};
                              });
                              _saveHomeLayoutPrefs();
                              setSheetState(() {});
                            },
                            child: Text(
                              "Padrão",
                              style: TextStyle(
                                color: accentColor,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        "Arraste para reordenar ou oculte blocos que não usa.",
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.of(ctx).size.height * 0.48,
                        ),
                        child: ReorderableListView.builder(
                          shrinkWrap: true,
                          buildDefaultDragHandles: false,
                          itemCount: _homeSectionOrder.length,
                          onReorder: (oldIndex, newIndex) {
                            HapticFeedback.selectionClick();
                            setState(() {
                              if (newIndex > oldIndex) newIndex -= 1;
                              final item =
                                  _homeSectionOrder.removeAt(oldIndex);
                              _homeSectionOrder.insert(newIndex, item);
                            });
                            _saveHomeLayoutPrefs();
                            setSheetState(() {});
                          },
                          itemBuilder: (_, idx) {
                            final id = _homeSectionOrder[idx];
                            final meta = labels[id]!;
                            final isVisible =
                                !_hiddenHomeSections.contains(id);
                            return Container(
                              key: ValueKey("home_sec_$id"),
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: (isDark ? Colors.white : Colors.black)
                                    .withOpacity(0.04),
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(
                                  color:
                                      (isDark ? Colors.white : Colors.black)
                                          .withOpacity(0.07),
                                ),
                              ),
                              child: Row(
                                children: [
                                  ReorderableDragStartListener(
                                    index: idx,
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                          right: 8, left: 2),
                                      child: Icon(
                                        Icons.drag_indicator_rounded,
                                        color: muted.withOpacity(0.7),
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                  Icon(meta.icon,
                                      size: 18,
                                      color:
                                          isVisible ? accentColor : muted),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          meta.title,
                                          style: TextStyle(
                                            color: isVisible
                                                ? textPrimary
                                                : muted,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        Text(
                                          meta.subtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              color: muted, fontSize: 10.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Switch.adaptive(
                                    value: isVisible,
                                    activeColor: accentColor,
                                    onChanged: (val) {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        if (val) {
                                          _hiddenHomeSections.remove(id);
                                        } else {
                                          _hiddenHomeSections.add(id);
                                        }
                                      });
                                      _saveHomeLayoutPrefs();
                                      setSheetState(() {});
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget? _buildWeeklyReportCard(
      WorkoutProvider provider, Color accentColor) {
    final now = DateTime.now();
    // Só aparece aos domingos e uma vez por semana
    if (now.weekday != DateTime.sunday) return null;
    if (_weeklyReportDismissedWeek == _isoWeekKey(now)) return null;

    final report = provider.getWeeklyReportData();
    if (report.workoutsThisWeek == 0 && report.workoutsLastWeek == 0) {
      return null;
    }

    String deltaText(double percent) {
      if (percent > 0) return '+${percent.toStringAsFixed(0)}%';
      if (percent < 0) return '${percent.toStringAsFixed(0)}%';
      return '0%';
    }

    Color deltaColor(double percent) {
      if (percent > 0) return (Theme.of(context).brightness == Brightness.dark ? Colors.greenAccent : const Color(0xFF1E8E3E));
      if (percent < 0) return Colors.redAccent;
      return (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93));
    }

    Widget statTile(String label, String value, String delta,
        Color deltaCol) {
      return Expanded(
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 9),
              textAlign: TextAlign.center,
            ),
            Text(
              delta,
              style: TextStyle(
                color: deltaCol,
                fontSize: 9,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.all(14),
      borderColor: Colors.blueAccent.withOpacity(0.3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.insights_outlined,
                  color: Colors.blueAccent, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Resumo da Semana",
                  style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(Icons.close, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), size: 16),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: _dismissWeeklyReport,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              statTile(
                "treinos",
                "${report.workoutsThisWeek}",
                deltaText(report.workoutsDeltaPercent),
                deltaColor(report.workoutsDeltaPercent),
              ),
              statTile(
                "volume",
                report.volumeThisWeek >= 1000
                    ? "${(report.volumeThisWeek / 1000).toStringAsFixed(1)}t"
                    : "${report.volumeThisWeek.toStringAsFixed(0)}kg",
                deltaText(report.volumeDeltaPercent),
                deltaColor(report.volumeDeltaPercent),
              ),
              statTile(
                "tempo",
                "${report.durationMinutesThisWeek}min",
                "",
                (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text("🔥", style: TextStyle(fontSize: 12)),
              const SizedBox(width: 6),
              Text(
                "${report.streakWeeks} semana(s) consecutiva(s)",
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                "Meta: ${report.workoutsThisWeekGoalProgress}/${report.weeklyGoal} treinos",
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }

  int _findMatchingPostponedIndex(WorkoutProvider provider, Routine routine) {
    final targetName = routine.name.trim().toLowerCase();
    final byName = provider.postponedWorkouts.indexWhere(
      (p) => p.name.trim().toLowerCase() == targetName,
    );
    if (byName != -1) return byName;

    if (routine.exercises.isEmpty) return -1;
    final libById = {for (final l in provider.library) l.id: l.name.trim().toLowerCase()};
    final routineExNames = routine.exercises
        .map((e) => libById[e.exerciseId] ?? '')
        .where((n) => n.isNotEmpty)
        .toSet();
    if (routineExNames.isEmpty) return -1;
    final minOverlap =
        (routineExNames.length / 2).ceil().clamp(1, routineExNames.length);
    for (int i = 0; i < provider.postponedWorkouts.length; i++) {
      final pExNames = provider.postponedWorkouts[i].exercises
          .map((e) => e.name.trim().toLowerCase())
          .where((n) => n.isNotEmpty)
          .toSet();
      final overlap = routineExNames.intersection(pExNames).length;
      if (overlap >= minOverlap && pExNames.length >= minOverlap) {
        return i;
      }
    }
    return -1;
  }

  void _resumePostponedAt(WorkoutProvider provider, int index) {
    if (provider.activeWorkout != null) {
      provider.postponeActiveWorkout();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        provider.resumePostponedWorkout(index);
      });
    } else {
      provider.resumePostponedWorkout(index);
    }
  }

  Future<void> _startRoutineWithPendingCheck(
    BuildContext context,
    WorkoutProvider provider,
    Routine routine, {
    int? knownPendingIdx,
  }) async {
    final pendingIdx =
        knownPendingIdx ?? _findMatchingPostponedIndex(provider, routine);

    void startFresh() {
      if (provider.activeWorkout != null) {
        _promptPostponeOrCreateWorkout(context, provider, () {
          WorkoutStarter.startWithCountdown(
            context,
            provider,
            routine,
            WorkoutRecovery(
                sleepOk: SleepQuality.okay, pain: [], warmUpDone: false),
            false,
          );
        });
      } else {
        WorkoutStarter.startWithCountdown(
          context,
          provider,
          routine,
          WorkoutRecovery(
              sleepOk: SleepQuality.okay, pain: [], warmUpDone: false),
          false,
        );
      }
    }

    if (pendingIdx == -1 || pendingIdx >= provider.postponedWorkouts.length) {
      startFresh();
      return;
    }

    final pending = provider.postponedWorkouts[pendingIdx];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = isDark ? Colors.white60 : const Color(0xFF6E6E73);
    final accent = ThemeUtils.getAdaptiveColor(
      provider.currentProfile?.colorAccent ?? 'Branco',
      isDark: isDark,
    );
    final ctaFg = accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;

    final action = await showDialog<String>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          "Treino pendente encontrado",
          style: TextStyle(
            color: textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
        content: Text(
          "Você já tem um treino pendente de \"${pending.name}\" em andamento.\n\nDeseja retomar de onde parou ou descartar o progresso pendente e iniciar do zero?",
          style: TextStyle(color: muted, fontSize: 13, height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, 'cancel'),
            child: const Text("Cancelar"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dCtx, 'fresh'),
            child: const Text(
              "Iniciar do zero",
              style: TextStyle(
                color: Colors.redAccent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dCtx, 'resume'),
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: ctaFg,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text(
              "Retomar",
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );

    if (!context.mounted) return;
    if (action == 'resume') {
      _resumePostponedAt(provider, pendingIdx);
    } else if (action == 'fresh') {
      provider.discardPostponedWorkout(pendingIdx);
      startFresh();
    }
  }

  Widget _buildIdleView(BuildContext context, WorkoutProvider provider) {
    final todayLabel = _getTodayLabel();
    final plannedRoutineIds = provider.todayPlannedItems;
    final trackerProvider = Provider.of<TrackerProvider>(context, listen: false);
    final isDark = context.isDark;
    final accentColor = ThemeUtils.getAdaptiveColor(
      trackerProvider.currentProfile.colorAccent,
      isDark: isDark,
    );

    final isRestDay = _isRestDayToday(provider.history);
    final todayRestLog = isRestDay
        ? provider.history.where((log) {
            if (!log.isRestDayLog) return false;
            try {
              final logDate = DateTime.parse(log.date).toLocal();
              return logDate.toString().substring(0, 10) ==
                  DateTime.now().toLocal().toString().substring(0, 10);
            } catch (_) {
              return false;
            }
          }).firstOrNull
        : null;

    // Mapear IDs do planejador para as rotinas reais do usuário
    final List<Routine> plannedRoutines = isRestDay
        ? []
        : plannedRoutineIds
            .map((item) {
              if (item.isEmpty) return null;
              if (item.startsWith('exercise:')) {
                final parts = item.split(':');
                if (parts.length >= 3) {
                  final exerciseId = parts[1];
                  final sets = int.tryParse(parts[2]) ?? 3;
                  final confReps =
                      parts.length >= 4 ? int.tryParse(parts[3]) : null;
                  final confWeight = parts.length >= 5
                      ? double.tryParse(parts[4])
                      : null;
                  final libEx = provider.library
                      .where((l) => l.id == exerciseId)
                      .firstOrNull;
                  if (libEx != null) {
                    final isCardio =
                        (libEx.measurementType == MeasurementType.cardio ||
                                libEx.measurementType ==
                                    MeasurementType.distance) &&
                            libEx.measurementType != MeasurementType.time;
                    return Routine(
                      id: "temp-$exerciseId-$sets",
                      name: "${libEx.name} (Avulso)",
                      defaultRest: 60,
                      isDynamicExercise: true,
                      exercises: [
                        RoutineExercise(
                          id: "e-temp-1",
                          exerciseId: libEx.id,
                          sets: sets,
                          reps: isCardio
                              ? 30
                              : (confReps != null && confReps > 0
                                  ? confReps
                                  : 10),
                          rest: 60,
                          weight: isCardio
                              ? 0.0
                              : (confWeight != null && confWeight > 0
                                  ? confWeight
                                  : 0.0),
                          isCardio: isCardio,
                        )
                      ],
                    );
                  }
                }
                return null;
              } else {
                String routineId = item;
                if (item.startsWith('routine:')) {
                  routineId = item.substring(8);
                }
                return provider.routines
                    .where((r) => r.id == routineId)
                    .firstOrNull;
              }
            })
            .whereType<Routine>()
            .toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(left: 16, right: 16, top: 8, bottom: 120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Cabeçalho Unificado e Perfeitamente Adaptado
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Saudação e Dia da Semana
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${_getGreeting()}, ${(trackerProvider.currentProfile.name.isNotEmpty ? trackerProvider.currentProfile.name.split(' ').first : 'ATLETA').toUpperCase()} 👋",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.9,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          todayLabel.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Ações: Streak, Personalizar, Dicas e Configurações
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Badge de Ofensiva / Streak clicável -> Troféus
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  BadgesScreen(accentColor: accentColor),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 6),
                          decoration: BoxDecoration(
                            color: accentColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: accentColor.withOpacity(0.3)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text("🔥", style: TextStyle(fontSize: 12)),
                              const SizedBox(width: 4),
                              Text(
                                "${provider.streak.consecutiveWeeks} sem",
                                style: TextStyle(
                                  color: accentColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),

                      // Personalizar Página Inicial
                      IconButton(
                        tooltip: "Personalizar Página Inicial",
                        icon: Icon(Icons.dashboard_customize_outlined,
                            color: context.textSecondary, size: 19),
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          _showCustomizeHomeSheet(context, accentColor);
                        },
                      ),

                      // Botão de Dicas (?)
                      IconButton(
                        icon: Icon(Icons.help_outline, color: context.textSecondary, size: 20),
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(),
                        onPressed: () {
                          showModalBottomSheet(
                            context: context,
                            backgroundColor: Colors.transparent,
                            builder: (ctx) => Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: ctx.sheetBg,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.lightbulb_outline, color: accentColor),
                                      const SizedBox(width: 8),
                                      Text("Dicas e Gestos", style: TextStyle(color: ctx.textPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  _buildTipRow(Icons.more_vert, "Menu do Exercício", "Toque nos 3 pontinhos para marcar Falha ou adicionar Drop-Set na série ativa.", accentColor),
                                  _buildTipRow(Icons.dialpad, "Teclado Rápido", "Toque no peso ou nas repetições para abrir o teclado numérico customizado.", accentColor),
                                  _buildTipRow(Icons.mic, "Notas por Voz", "No botão de notas do exercício, segure o microfone para ditar suas observações.", accentColor),
                                  const SizedBox(height: 24),
                                ],
                              ),
                            ),
                          );
                        },
                      ),

                      // Configurações (⚙️)
                      IconButton(
                        icon: Icon(Icons.settings_outlined, color: context.textSecondary, size: 20),
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(),
                        onPressed: () {
                          _showSettingsDialog(context, trackerProvider);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 2. Shimmer & Swipe nos Treinos Adiados (apenas os que não estão nos cards abaixo)
            ...() {
              final now = DateTime.now();
              final todayIso =
                  "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
              final isContinuousDone =
                  provider.settings.organizationMode ==
                          OrganizationMode.continuousList &&
                      provider.history.any((l) =>
                          !l.isRestDayLog && l.date.startsWith(todayIso));
              final cardsVisible =
                  !provider.isContinuousRestToday && !isContinuousDone;
              final matchedByCards = cardsVisible
                  ? (<int>{
                      for (final r in plannedRoutines)
                        _findMatchingPostponedIndex(provider, r)
                    }..remove(-1))
                  : <int>{};

              return provider.postponedWorkouts
                  .asMap()
                  .entries
                  .where((entry) => !matchedByCards.contains(entry.key))
                  .map((entry) {
                final index = entry.key;
                final postponed = entry.value;
                return Dismissible(
                  key: ValueKey("postponed-$index-${postponed.name}"),
                  direction: DismissDirection.endToStart,
                  onDismissed: (_) {
                    provider.discardPostponedWorkout(index);
                  },
                  background: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(Icons.delete, color: Colors.white),
                  ),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        colors: [
                          accentColor.withOpacity(0.1),
                          accentColor.withOpacity(0.02),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      border: Border.all(color: accentColor.withOpacity(0.3)),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(Icons.snooze, color: accentColor, size: 24),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "TREINO ADIADO ${provider.postponedWorkouts.length > 1 ? '(${index + 1}/${provider.postponedWorkouts.length})' : ''}",
                                style: TextStyle(
                                  color: (Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors.white54
                                      : const Color(0xFF6E6E73)),
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                postponed.name,
                                style: TextStyle(
                                  color: (Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors.white
                                      : const Color(0xFF1C1C1E)),
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ElevatedButton(
                          onPressed: () => _resumePostponedAt(provider, index),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentColor,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            minimumSize: Size.zero,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text("Retomar",
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 11)),
                        ),
                      ],
                    ),
                  ),
                );
              });
            }(),

            const SizedBox(height: 4),
            ...(() {
              final Widget todayWorkoutWidget = Builder(builder: (context) {
              final isContinuousMode = provider.settings.organizationMode == OrganizationMode.continuousList;
              final todayStr = DateTime.now().toLocal().toString().substring(0, 10);
              final todayCompletedLogs = provider.history.where((log) {
                if (log.isRestDayLog) return false;
                try {
                  return DateTime.parse(log.date).toLocal().toString().substring(0, 10) == todayStr;
                } catch (_) {
                  return false;
                }
              }).toList();
              final bool blockPartiallyDoneToday = plannedRoutines
                  .any((r) => _isRoutineCompletedToday(r.name, provider.history));
              final isContinuousDoneToday = isContinuousMode &&
                  !isRestDay &&
                  todayCompletedLogs.isNotEmpty &&
                  !blockPartiallyDoneToday;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isContinuousDoneToday ? "Treino de Hoje" : "Treino Planejado para Hoje",
                        style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      if (!isRestDay && !isContinuousDoneToday)
                        TextButton.icon(
                          onPressed: () {
                            _showRestDayModal(context, provider, accentColor);
                          },
                          icon: Icon(Icons.nightlight_round, color: accentColor, size: 14),
                          label: Text(
                            "Descansar Hoje",
                            style: TextStyle(color: accentColor, fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // 3. Hero Card
                  if (isRestDay)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                      decoration: BoxDecoration(
                        color: isDark ? null : Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: isDark
                              ? Colors.blueAccent.withOpacity(0.25)
                              : Colors.blueAccent.withOpacity(0.22),
                        ),
                        gradient: isDark
                            ? const LinearGradient(
                                colors: [Color(0xff1a1a2e), Color(0xff16213e)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                            : null,
                        boxShadow: [
                          BoxShadow(
                            color: isDark
                                ? const Color(0xff1a1a2e).withOpacity(0.5)
                                : Colors.black.withOpacity(0.05),
                            blurRadius: isDark ? 20 : 16,
                            offset: Offset(0, isDark ? 10 : 6),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.nightlight_round,
                              color: Colors.blueAccent, size: 40),
                          const SizedBox(height: 12),
                          Text(
                            "Dia de Descanso",
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                                fontSize: 18,
                                fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            (todayRestLog != null && todayRestLog.name.isNotEmpty)
                                ? todayRestLog.name
                                : "Aproveite para se recuperar.",
                            textAlign: TextAlign.center,
                            style:
                                TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), fontSize: 13),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              provider.undoShiftPlannerForward();
                            },
                            icon: Icon(Icons.undo_rounded,
                                size: 16, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43))),
                            label: Text(
                              "Desfazer descanso e voltar a treinar",
                              style: TextStyle(
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)).withOpacity(0.2)),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (isContinuousDoneToday)
                    Builder(builder: (context) {
                      final completedNames = <String>[];
                      for (final log in todayCompletedLogs.reversed) {
                        final name = log.name.trim();
                        if (name.isNotEmpty && !completedNames.contains(name)) {
                          completedNames.add(name);
                        }
                      }
                      final doneSummary = completedNames.isNotEmpty
                          ? completedNames.join(' • ')
                          : todayCompletedLogs.first.name;
                      final nextRoutine = plannedRoutines.isNotEmpty ? plannedRoutines.first : null;
                      final greenColor = isDark ? Colors.greenAccent : const Color(0xFF1E8E3E);

                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isDark ? null : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          gradient: isDark
                              ? LinearGradient(colors: [Colors.green.withOpacity(0.22), Colors.green.withOpacity(0.06)])
                              : null,
                          border: Border.all(
                            color: greenColor.withOpacity(isDark ? 0.5 : 0.35),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? Colors.green.withOpacity(0.15)
                                  : Colors.black.withOpacity(0.05),
                              blurRadius: isDark ? 18 : 14,
                              offset: Offset(0, isDark ? 6 : 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(9),
                                  decoration: BoxDecoration(
                                    color: greenColor.withOpacity(0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(Icons.check_circle_rounded, color: greenColor, size: 22),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        completedNames.length > 1
                                            ? "Treinos de hoje concluídos!"
                                            : "Treino de hoje concluído!",
                                        style: TextStyle(
                                          color: greenColor,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        doneSummary,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                                          fontSize: 17,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (nextRoutine != null) ...[
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    if (provider.activeWorkout != null) {
                                      _promptPostponeOrCreateWorkout(context, provider, () {
                                        WorkoutStarter.startWithCountdown(context, provider, nextRoutine, WorkoutRecovery(sleepOk: SleepQuality.okay, pain: [], warmUpDone: false), false);
                                      });
                                    } else {
                                      WorkoutStarter.startWithCountdown(context, provider, nextRoutine, WorkoutRecovery(sleepOk: SleepQuality.okay, pain: [], warmUpDone: false), false);
                                    }
                                  },
                                  icon: Icon(Icons.play_arrow_rounded, size: 18, color: accentColor),
                                  label: Text(
                                    "Próximo: ${nextRoutine.name}",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(color: accentColor.withOpacity(0.4)),
                                    backgroundColor: accentColor.withOpacity(0.08),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    })
                  else if (plannedRoutines.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        color: context.cardBg,
                        border: Border.all(color: context.subtleBorder),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.calendar_today_outlined, color: context.textFaint, size: 40),
                          const SizedBox(height: 12),
                          Text(
                            "Nenhum treino planejado.",
                            style: TextStyle(color: context.textSecondary, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Selecione um treino rápido abaixo.",
                            style: TextStyle(color: context.textFaint, fontSize: 13),
                          ),
                        ],
                      ),
                    )
                  else
                    Column(
                      children: plannedRoutines.map((routine) {
                        final isCompleted = _isRoutineCompletedToday(routine.name, provider.history);
                        final pendingIdx = _findMatchingPostponedIndex(provider, routine);
                        final hasPending = pendingIdx != -1;
                        int totalSets = 0;
                        int totalRestSec = 0;
                        for (final ex in routine.exercises) {
                          totalSets += ex.sets;
                          final r = ex.rest > 0 ? ex.rest : routine.defaultRest;
                          totalRestSec += (ex.sets * r);
                        }
                  final estMins = ((totalRestSec + (totalSets * 45)) / 60).round().clamp(10, 180);
                  final statusColor = isCompleted
                      ? (isDark ? Colors.greenAccent : const Color(0xFF1E8E3E))
                      : accentColor;
                  final ctaTextColor = accentColor.computeLuminance() > 0.5
                      ? Colors.black
                      : Colors.white;

                  return GestureDetector(
                    onTap: () => _showPlannedRoutineDetails(context, provider, routine),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: isDark ? null : Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        gradient: isDark
                            ? (isCompleted
                                ? LinearGradient(colors: [Colors.green.withOpacity(0.20), Colors.green.withOpacity(0.05)])
                                : LinearGradient(colors: [accentColor.withOpacity(0.28), accentColor.withOpacity(0.06)]))
                            : null,
                        border: Border.all(
                          color: isCompleted
                              ? statusColor.withOpacity(isDark ? 0.5 : 0.35)
                              : accentColor.withOpacity(isDark ? 0.5 : 0.35),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: isDark
                                ? (isCompleted ? Colors.green : accentColor).withOpacity(0.15)
                                : Colors.black.withOpacity(0.06),
                            blurRadius: isDark ? 20 : 18,
                            offset: Offset(0, isDark ? 8 : 6),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: statusColor.withOpacity(0.14),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    hasPending
                                        ? Icons.snooze_rounded
                                        : (isCompleted ? Icons.check_circle_rounded : Icons.fitness_center_rounded),
                                    color: statusColor,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              routine.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                                                fontSize: 20,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: -0.3,
                                              ),
                                            ),
                                          ),
                                          if (hasPending) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: accentColor.withOpacity(0.16),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: accentColor.withOpacity(0.45)),
                                              ),
                                              child: Text(
                                                "PENDENTE",
                                                style: TextStyle(
                                                  color: accentColor,
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 0.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        "${routine.exercises.length} exerc. • $totalSets séries • ~$estMins min",
                                        style: TextStyle(
                                          color: (isDark ? Colors.white : const Color(0xFF1C1C1E)).withOpacity(0.6),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: (isDark ? Colors.white : const Color(0xFF1C1C1E)).withOpacity(0.35),
                                  size: 24,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: provider.getRoutineMuscleTags(routine).take(4).map((tag) => Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isDark ? Colors.black.withOpacity(0.35) : accentColor.withOpacity(0.10),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  tag,
                                  style: TextStyle(
                                    color: isDark ? Colors.white70 : accentColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              )).toList(),
                            ),
                            const SizedBox(height: 18),
                            if (hasPending) ...[
                              SizedBox(
                                width: double.infinity,
                                height: 52,
                                child: ElevatedButton.icon(
                                  onPressed: () => _resumePostponedAt(provider, pendingIdx),
                                  icon: Icon(Icons.play_arrow_rounded, color: ctaTextColor, size: 22),
                                  label: Text(
                                    "RETOMAR TREINO",
                                    style: TextStyle(
                                      color: ctaTextColor,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: accentColor,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                    elevation: 0,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                height: 38,
                                child: OutlinedButton.icon(
                                  onPressed: () => _startRoutineWithPendingCheck(
                                    context,
                                    provider,
                                    routine,
                                    knownPendingIdx: pendingIdx,
                                  ),
                                  icon: Icon(
                                    Icons.replay_rounded,
                                    size: 15,
                                    color: isDark ? Colors.white70 : const Color(0xFF48484A),
                                  ),
                                  label: Text(
                                    "Iniciar treino do zero",
                                    style: TextStyle(
                                      color: isDark ? Colors.white70 : const Color(0xFF48484A),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(
                                      color: (isDark ? Colors.white : Colors.black).withOpacity(0.14),
                                    ),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                              ),
                            ] else
                              SizedBox(
                                width: double.infinity,
                                height: 54,
                                child: ElevatedButton.icon(
                                  onPressed: () => _startRoutineWithPendingCheck(context, provider, routine),
                                  icon: Icon(
                                    isCompleted ? Icons.replay_rounded : Icons.play_arrow_rounded,
                                    color: isCompleted ? (isDark ? Colors.white : const Color(0xFF1C1C1E)) : ctaTextColor,
                                    size: 22,
                                  ),
                                  label: Text(
                                    isCompleted ? "TREINAR NOVAMENTE" : "INICIAR TREINO",
                                    style: TextStyle(
                                      color: isCompleted ? (isDark ? Colors.white : const Color(0xFF1C1C1E)) : ctaTextColor,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isCompleted
                                        ? (isDark ? Colors.white.withOpacity(0.18) : Colors.black.withOpacity(0.08))
                                        : accentColor,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                    elevation: 0,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
                ],
              );
            });

              final Widget quickRoutinesWidget = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Treino Rápido",
                        style: TextStyle(
                            color: (Theme.of(context).brightness ==
                                    Brightness.dark
                                ? Colors.white70
                                : const Color(0xFF3C3C43)),
                            fontSize: 13,
                            fontWeight: FontWeight.w700),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          final accent = ThemeUtils.getAdaptiveColor(
                            provider.currentProfile?.colorAccent ?? 'Branco',
                            isDark:
                                Theme.of(context).brightness == Brightness.dark,
                          );
                          FreeWorkoutSheet.show(
                            context,
                            provider: provider,
                            accentColor: accent,
                            onStart: (routine) {
                              WorkoutStarter.startWithCountdown(
                                context,
                                provider,
                                routine,
                                WorkoutRecovery(
                                    sleepOk: SleepQuality.okay,
                                    pain: [],
                                    warmUpDone: false),
                                false,
                              );
                            },
                          );
                        },
                        icon: Icon(Icons.add,
                            color: context.textPrimary, size: 16),
                        label: Text("Treino Livre",
                            style: TextStyle(
                                color: context.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 12)),
                        style: TextButton.styleFrom(
                            backgroundColor: context.subtleBg,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 12)),
                      )
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildPremiumFilterChip(
                            'Todos', Icons.grid_view, accentColor),
                        ...provider.allRoutineCategories.map((cat) => Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: _buildPremiumFilterChip(
                                  cat, Icons.label_outline_rounded, accentColor),
                            )),
                        const SizedBox(width: 8),
                        _buildPremiumFilterChip(
                            'Superiores', Icons.fitness_center, accentColor),
                        const SizedBox(width: 8),
                        _buildPremiumFilterChip(
                            'Inferiores', Icons.directions_run, accentColor),
                        const SizedBox(width: 8),
                        _buildPremiumFilterChip(
                            'Cardio', Icons.favorite, accentColor),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (provider.routines.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: (Theme.of(context).brightness == Brightness.dark
                                ? Colors.white
                                : Colors.black)
                            .withOpacity(0.04),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Center(
                        child: Text("Nenhuma rotina cadastrada.",
                            style: TextStyle(
                                color: (Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? Colors.white38
                                    : const Color(0xFF8E8E93)))),
                      ),
                    )
                  else
                    Builder(builder: (context) {
                      final customCats = provider.allRoutineCategories
                          .map((c) => c.toLowerCase())
                          .toSet();
                      final filtered = provider.routines.where((r) {
                        if (_quickRoutineFilter == 'Todos') return true;
                        if (customCats
                            .contains(_quickRoutineFilter.toLowerCase())) {
                          return (r.category ?? '').trim().toLowerCase() ==
                              _quickRoutineFilter.toLowerCase();
                        }
                        final tags = provider
                            .getRoutineMuscleTags(r)
                            .map((t) => t.toLowerCase())
                            .toList();
                        if (_quickRoutineFilter == 'Superiores') {
                          return tags.any((t) =>
                              t.contains('peito') ||
                              t.contains('costas') ||
                              t.contains('ombro') ||
                              t.contains('bíceps') ||
                              t.contains('tríceps'));
                        } else if (_quickRoutineFilter == 'Inferiores') {
                          return tags.any((t) =>
                              t.contains('perna') ||
                              t.contains('quad') ||
                              t.contains('panturrilha') ||
                              t.contains('glút'));
                        } else if (_quickRoutineFilter == 'Cardio') {
                          return r.exercises.any((e) => e.isCardio);
                        }
                        return true;
                      }).toList();

                      if (filtered.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text("Nenhuma rotina nesta categoria.",
                              style: TextStyle(
                                  color: (Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors.white38
                                      : const Color(0xFF8E8E93)))),
                        );
                      }

                      return SizedBox(
                        height: 156,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final routine = filtered[index];
                            final tags = provider.getRoutineMuscleTags(routine);
                            return GestureDetector(
                              onTap: () {
                                if (provider.activeWorkout != null) {
                                  _promptPostponeOrCreateWorkout(
                                      context, provider, () {
                                    WorkoutStarter.startWithCountdown(
                                        context,
                                        provider,
                                        routine,
                                        WorkoutRecovery(
                                            sleepOk: SleepQuality.okay,
                                            pain: [],
                                            warmUpDone: false),
                                        false);
                                  });
                                } else {
                                  WorkoutStarter.startWithCountdown(
                                      context,
                                      provider,
                                      routine,
                                      WorkoutRecovery(
                                          sleepOk: SleepQuality.okay,
                                          pain: [],
                                          warmUpDone: false),
                                      false);
                                }
                              },
                              child: Container(
                                width: 140,
                                margin: const EdgeInsets.only(right: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: (Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? const Color(0xFF1C1C1E)
                                      : Colors.white),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                      color: (Theme.of(context).brightness ==
                                                  Brightness.dark
                                              ? Colors.white
                                              : Colors.black)
                                          .withOpacity(0.05)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color:
                                                accentColor.withOpacity(0.1),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(Icons.fitness_center,
                                              color: accentColor, size: 18),
                                        ),
                                        if (routine.category != null &&
                                            routine.category!
                                                .trim()
                                                .isNotEmpty)
                                          Flexible(
                                            child: Container(
                                              margin: const EdgeInsets.only(
                                                  left: 4),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: accentColor
                                                    .withOpacity(0.12),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                routine.category!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: accentColor,
                                                  fontSize: 8.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const Spacer(),
                                    Text(
                                      routine.name,
                                      style: TextStyle(
                                          color:
                                              (Theme.of(context).brightness ==
                                                      Brightness.dark
                                                  ? Colors.white
                                                  : const Color(0xFF1C1C1E)),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13.5),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      "${routine.exercises.length} ex.",
                                      style: TextStyle(
                                          color:
                                              (Theme.of(context).brightness ==
                                                      Brightness.dark
                                                  ? Colors.white54
                                                  : const Color(0xFF6E6E73)),
                                          fontSize: 11),
                                    ),
                                    const SizedBox(height: 6),
                                    if (tags.isNotEmpty)
                                      Text(
                                        tags.first,
                                        style: TextStyle(
                                            color: accentColor,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    }),
                ],
              );

              final engagementWidgets =
                  _buildEngagementCards(provider, accentColor);
              final Map<String, Widget?> sectionMap = {
                'week_strip': _buildWeekStripModule(provider, accentColor),
                'today_workout': todayWorkoutWidget,
                'hydration': _buildHydrationModule(context, accentColor),
                'quick_actions':
                    _buildQuickActionsModule(context, provider, accentColor),
                'monthly_challenges': engagementWidgets.isNotEmpty
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: engagementWidgets,
                      )
                    : null,
                'quick_routines': quickRoutinesWidget,
              };

              final visibleWidgets = <Widget>[];
              for (final id in _homeSectionOrder) {
                if (_hiddenHomeSections.contains(id)) continue;
                final w = sectionMap[id];
                if (w != null) {
                  visibleWidgets.add(Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: w,
                  ));
                }
              }

              if (visibleWidgets.isEmpty) {
                visibleWidgets.add(
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _showCustomizeHomeSheet(context, accentColor),
                        icon: Icon(Icons.dashboard_customize_outlined,
                            color: accentColor),
                        label: Text(
                          "Personalizar Página Inicial",
                          style: TextStyle(
                              color: accentColor, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                );
              }

              return visibleWidgets;
            })(),
          ],
        ),
      ),
    );
  }



  void _showPlannedRoutineDetails(
      BuildContext context, WorkoutProvider provider, Routine routine) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.4),
      isScrollControlled: true,
      builder: (context) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            height: MediaQuery.of(context).size.height * 0.65,
            decoration: BoxDecoration(
              color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white).withOpacity(0.65),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08)),
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : const Color(0xFFC7C7CC)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        routine.name,
                        style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                            fontSize: 18,
                            fontWeight: FontWeight.w800),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), size: 22),
                      onPressed: () => Navigator.pop(context),
                      style: IconButton.styleFrom(
                        backgroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                        padding: const EdgeInsets.all(6),
                        minimumSize: const Size(36, 36),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.builder(
                    physics: const BouncingScrollPhysics(),
                    itemCount: routine.exercises.length,
                    itemBuilder: (context, idx) {
                      final ex = routine.exercises[idx];
                      final libEx = provider.library.firstWhere(
                        (l) => l.id == ex.exerciseId,
                        orElse: () => LibraryExercise(
                            id: '',
                            name: 'Deletado',
                            muscle: '',
                            measurementType: MeasurementType.reps),
                      );
                      final isCardio =
                          libEx.muscle.toLowerCase().contains('cardio');

                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(libEx.name,
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                                fontSize: 14,
                                fontWeight: FontWeight.bold)),
                        subtitle: Text(libEx.muscle,
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 12)),
                        trailing: Text(
                          isCardio
                              ? "${ex.reps} min"
                              : "${ex.sets}x${ex.reps} @ ${ex.weight.toStringAsFixed(1).replaceAll('.0', '')}kg",
                          style: TextStyle(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)),
                              fontSize: 12,
                              fontWeight: FontWeight.bold),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      // Check if there are any cardio exercises in this routine
                      final hasCardio = routine.exercises.any((ex) {
                        final libEx = provider.library.firstWhere(
                          (l) => l.id == ex.exerciseId,
                          orElse: () => LibraryExercise(
                              id: '',
                              name: '',
                              muscle: '',
                              measurementType: MeasurementType.reps),
                        );
                        return libEx.muscle.toLowerCase().contains('cardio');
                      });

                      double customDistance = 0.0;
                      int customDurationMinutes = 30;

                      if (hasCardio) {
                        final result = await showDialog<Map<String, dynamic>>(
                          context: context,
                          builder: (dialogCtx) {
                            final distCtrl = TextEditingController(text: "5.0");
                            final durCtrl = TextEditingController(text: "30");
                            return Dialog(
                              backgroundColor: Colors.transparent,
                              child: GlassCard(
                                useBlur: true,
                                borderColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                                borderRadius: 20,
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      "Métricas de Cardio",
                                      style: TextStyle(
                                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      "Informe a distância e duração do seu treino de hoje:",
                                      style: TextStyle(
                                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), fontSize: 12),
                                    ),
                                    const SizedBox(height: 16),
                                    TextField(
                                      controller: distCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                              decimal: true),
                                      style:
                                          TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E))),
                                      decoration: InputDecoration(
                                        labelText: "Distância (km)",
                                        labelStyle: TextStyle(
                                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43))),
                                        enabledBorder: OutlineInputBorder(
                                            borderSide: BorderSide(
                                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E))
                                                    .withOpacity(0.12))),
                                        focusedBorder: const OutlineInputBorder(
                                            borderSide: BorderSide(
                                                color: Colors.green)),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    TextField(
                                      controller: durCtrl,
                                      keyboardType: TextInputType.number,
                                      style: TextStyle(
                                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E))),
                                      decoration: InputDecoration(
                                        labelText: "Duração (minutos)",
                                        labelStyle: TextStyle(
                                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43))),
                                        enabledBorder: OutlineInputBorder(
                                            borderSide: BorderSide(
                                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E))
                                                    .withOpacity(0.12))),
                                        focusedBorder: const OutlineInputBorder(
                                            borderSide: BorderSide(
                                                color: Colors.green)),
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        TextButton(
                                          onPressed: () {
                                            distCtrl.dispose();
                                            durCtrl.dispose();
                                            Navigator.pop(dialogCtx);
                                          },
                                          child: Text("Cancelar",
                                              style: TextStyle(
                                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)),
                                                  fontWeight: FontWeight.bold)),
                                        ),
                                        const SizedBox(width: 8),
                                        TextButton(
                                          onPressed: () {
                                            final d = double.tryParse(
                                                    distCtrl.text) ??
                                                0.0;
                                            final t =
                                                int.tryParse(durCtrl.text) ??
                                                    30;
                                            distCtrl.dispose();
                                            durCtrl.dispose();
                                            Navigator.pop(dialogCtx,
                                                {"distance": d, "duration": t});
                                          },
                                          child: const Text("Salvar",
                                              style: TextStyle(
                                                  color: Colors.green,
                                                  fontWeight: FontWeight.bold)),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );

                        if (result == null) {
                          // User cancelled the cardio prompt
                          return;
                        }
                        customDistance = result["distance"] as double;
                        customDurationMinutes = result["duration"] as int;
                      }

                      final nowUtc = DateTime.now().toUtc().toIso8601String();
                      final totalSets = routine.exercises
                          .fold<int>(0, (sum, ex) => sum + ex.sets);
                      final totalWeight = routine.exercises.fold<double>(
                          0, (sum, ex) => sum + (ex.sets * ex.weight));

                      final List<LogExercise> logExercises =
                          routine.exercises.map((re) {
                        final lib = provider.library.firstWhere(
                          (l) => l.id == re.exerciseId,
                          orElse: () => LibraryExercise(
                              id: '',
                              name: 'Exercício',
                              muscle: 'Geral',
                              measurementType: MeasurementType.reps),
                        );

                        final isExCardio =
                            lib.muscle.toLowerCase().contains('cardio');
                        return LogExercise(
                          name: lib.name,
                          muscle: lib.muscle,
                          sets: re.sets,
                          completedSets: re.sets,
                          reps: isExCardio ? customDurationMinutes : re.reps,
                          weight: isExCardio ? customDistance : re.weight,
                          rpe: 8,
                          performedCardios: isExCardio
                              ? List.generate(
                                  re.sets,
                                  (i) => PerformedCardio(
                                      distanceKm: customDistance,
                                      durationSeconds:
                                          customDurationMinutes * 60))
                              : [],
                          failureReport: List.filled(re.sets, false),
                          failureReps: List.filled(re.sets, null),
                        );
                      }).toList();

                      final newLog = WorkoutLog(
                        id: "l-${const Uuid().v4()}",
                        name: routine.name,
                        date: nowUtc,
                        duration:
                            customDurationMinutes * 60, // custom card duration
                        completedSets: totalSets,
                        totalSets: totalSets,
                        totalWeight: hasCardio ? 0.0 : totalWeight,
                        rpe: 8,
                        notes: "Concluído manualmente sem celular",
                        avgHeartRate: null,
                        activeCalories: null,
                        exercises: logExercises,
                      );

                      provider.addManualWorkoutLog(newLog);
                      if (!context.mounted) return;
                      Navigator.pop(context);

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                              "Treino '${routine.name}' concluído com sucesso!"),
                          backgroundColor: Colors.green,
                        ),
                      );
                    },
                    icon: const Icon(Icons.check_circle_outline,
                        color: Colors.black, size: 18),
                    label: const Text(
                      "MARCAR COMO CONCLUÍDO",
                      style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.w900,
                          fontSize: 12),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSettingsDialog(BuildContext context, TrackerProvider provider) {
    final soundState = ValueNotifier<bool>(provider.state!.settings.sound);
    final vibrationState =
        ValueNotifier<bool>(provider.state!.settings.vibration);
    final reminderEnabled = ValueNotifier<bool>(
        provider.state!.settings.workoutReminderEnabled);
    final reminderTime = ValueNotifier<TimeOfDay>(TimeOfDay(
        hour: provider.state!.settings.workoutReminderHour,
        minute: provider.state!.settings.workoutReminderMinute));
    final themeModeState =
        ValueNotifier<String>(provider.state!.settings.themeMode);
    final waterController = TextEditingController(
        text: (provider.state?.diet.waterGoalMl ?? 2000).toString());

    showDialog(
      context: context,
      builder: (dialogCtx) {
        final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
        final accentColor = ThemeUtils.getAdaptiveColor(
          provider.currentProfile.colorAccent,
          isDark: isDark,
        );
        final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
        final textMuted = isDark ? Colors.white54 : const Color(0xFF6E6E73);
        final textFaint = isDark ? Colors.white38 : const Color(0xFF8E8E93);
        final subtleBg = isDark
            ? Colors.white.withOpacity(0.05)
            : Colors.black.withOpacity(0.04);
        final subtleBorder = isDark
            ? Colors.white.withOpacity(0.10)
            : Colors.black.withOpacity(0.08);

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: GlassCard(
            useBlur: true,
            borderColor: subtleBorder,
            borderRadius: 24,
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 340,
                maxHeight: MediaQuery.of(dialogCtx).size.height * 0.82,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.settings, color: accentColor, size: 22),
                        const SizedBox(width: 8),
                        Text(
                          "Configurações Gerais",
                          style: TextStyle(
                              color: textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 16),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Botão Tutorial & Guia do App
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AppTutorialScreen(),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: accentColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(14),
                          border:
                              Border.all(color: accentColor.withOpacity(0.35)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: accentColor.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.menu_book_rounded,
                                  color: accentColor, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Tutorial & Guia do App",
                                    style: TextStyle(
                                      color: textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    "Aprenda o essencial e os recursos avançados (iPhone + Watch)",
                                    style: TextStyle(
                                      color: textMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded,
                                color: accentColor, size: 22),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // SEÇÃO APARÊNCIA
                    Text(
                      "APARÊNCIA 🎨",
                      style: TextStyle(
                          color: textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.0),
                    ),
                    const SizedBox(height: 8),
                    ValueListenableBuilder<String>(
                      valueListenable: themeModeState,
                      builder: (context, selectedMode, _) {
                        final options = [
                          (
                            id: 'system',
                            label: 'Automático',
                            icon: Icons.brightness_auto_rounded
                          ),
                          (
                            id: 'light',
                            label: 'Claro',
                            icon: Icons.light_mode_rounded
                          ),
                          (
                            id: 'dark',
                            label: 'Escuro',
                            icon: Icons.dark_mode_rounded
                          ),
                        ];
                        return Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: subtleBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: subtleBorder),
                          ),
                          child: Row(
                            children: options.map((opt) {
                              final isSelected = selectedMode == opt.id;
                              return Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    themeModeState.value = opt.id;
                                    provider.updateThemeMode(opt.id);
                                  },
                                  child: AnimatedContainer(
                                    duration:
                                        const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 8, horizontal: 4),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? accentColor
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          opt.icon,
                                          size: 16,
                                          color: isSelected
                                              ? (isDark
                                                  ? Colors.black
                                                  : Colors.white)
                                              : textMuted,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          opt.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: isSelected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: isSelected
                                                ? (isDark
                                                    ? Colors.black
                                                    : Colors.white)
                                                : textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 20),

                    // SEÇÃO META SEMANAL & OFENSIVA
                    Text(
                      "META SEMANAL & OFENSIVA 🔥",
                      style: TextStyle(
                          color: textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.0),
                    ),
                    const SizedBox(height: 8),
                    Consumer<TrackerProvider>(
                      builder: (context, tracker, _) {
                        final streak = tracker.state?.streak;
                        final int goal = (streak?.weeklyGoal ?? 4).clamp(1, 7);
                        final List<int> restDays =
                            List<int>.from(streak?.plannedRestDays ?? const []);
                        const dayLetters = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];

                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: subtleBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: subtleBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    "Meta de treinos na semana",
                                    style: TextStyle(
                                      color: textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    "$goal ${goal == 1 ? 'dia' : 'dias'}/sem",
                                    style: TextStyle(
                                      color: accentColor,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                              Slider(
                                value: goal.toDouble(),
                                min: 1,
                                max: 7,
                                divisions: 6,
                                activeColor: accentColor,
                                onChanged: (val) {
                                  HapticFeedback.selectionClick();
                                  tracker.workoutProvider
                                      ?.updateWeeklyConsistencySettings(
                                          val.toInt(), restDays);
                                },
                              ),
                              Text(
                                "Dias de descanso planejados (Seg–Dom):",
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: List.generate(7, (idx) {
                                  final weekday = idx + 1;
                                  final isRest = restDays.contains(weekday);
                                  return GestureDetector(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      final updated = List<int>.from(restDays);
                                      if (isRest) {
                                        updated.remove(weekday);
                                      } else {
                                        updated.add(weekday);
                                      }
                                      tracker.workoutProvider
                                          ?.updateWeeklyConsistencySettings(
                                              goal, updated);
                                    },
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: isRest
                                            ? accentColor.withOpacity(0.18)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isRest
                                              ? accentColor
                                              : subtleBorder,
                                        ),
                                      ),
                                      child: Text(
                                        dayLetters[idx],
                                        style: TextStyle(
                                          color: isRest
                                              ? accentColor
                                              : textMuted,
                                          fontSize: 11.5,
                                          fontWeight: isRest
                                              ? FontWeight.w900
                                              : FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                "Zera todo ano • Limite de 1 gelo (❄️) acumulado.",
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 20),

                    // SEÇÃO PERFIL DO ATLETA
                    Text(
                      "PERFIL DO ATLETA 👤",
                      style: TextStyle(
                          color: textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.0),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () {
                        Navigator.pop(dialogCtx);
                        showProfileManagerDialog(context);
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: subtleBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: subtleBorder),
                        ),
                        child: Row(
                          children: [
                            ProfileAvatar(
                              avatar: provider.currentProfile.avatar,
                              colorName: provider.currentProfile.colorAccent,
                              size: 32,
                              fontSize: 16,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    provider.currentProfile.name.isNotEmpty
                                        ? provider.currentProfile.name
                                        : "Atleta",
                                    style: TextStyle(
                                      color: textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    "Trocar ou editar perfil",
                                    style: TextStyle(
                                        color: textFaint, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right,
                                color: accentColor, size: 18),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // SEÇÃO TREINO
                    Text(
                      "TREINO 🏋️",
                      style: TextStyle(
                          color: textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.0),
                    ),
                    const SizedBox(height: 8),
                    ValueListenableBuilder<bool>(
                      valueListenable: soundState,
                      builder: (context, val, child) => SwitchListTile(
                        title: Text("Bips Sonoros",
                            style: TextStyle(
                                color: textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                        value: val,
                        activeColor: accentColor,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (newVal) => soundState.value = newVal,
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: vibrationState,
                      builder: (context, val, child) => SwitchListTile(
                        title: Text("Vibração",
                            style: TextStyle(
                                color: textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                        value: val,
                        activeColor: accentColor,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (newVal) => vibrationState.value = newVal,
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: reminderEnabled,
                      builder: (context, enabled, child) => Column(
                        children: [
                          SwitchListTile(
                            title: Text("Lembrete de Treino",
                                style: TextStyle(
                                    color: textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)),
                            subtitle: Text(
                                "Notificação diária no horário escolhido",
                                style:
                                    TextStyle(color: textFaint, fontSize: 11)),
                            value: enabled,
                            activeColor: accentColor,
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            onChanged: (newVal) =>
                                reminderEnabled.value = newVal,
                          ),
                          if (enabled)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: ValueListenableBuilder<TimeOfDay>(
                                valueListenable: reminderTime,
                                builder: (context, time, child) =>
                                    TextButton.icon(
                                  onPressed: () async {
                                    final picked = await showTimePicker(
                                      context: context,
                                      initialTime: time,
                                    );
                                    if (picked != null) {
                                      reminderTime.value = picked;
                                    }
                                  },
                                  icon: Icon(Icons.access_time,
                                      color: accentColor, size: 16),
                                  label: Text(
                                    "Todos os dias às ${time.format(context)}",
                                    style: TextStyle(
                                        color: accentColor,
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // SEÇÃO DIETA/HIDRATAÇÃO
                    Text(
                      "HIDRATAÇÃO 💧",
                      style: TextStyle(
                          color: textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.0),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text("Meta de Água (ml)",
                            style: TextStyle(
                                color: textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                        Container(
                          width: 70,
                          height: 36,
                          decoration: BoxDecoration(
                            color: subtleBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: subtleBorder),
                          ),
                          child: TextField(
                            controller: waterController,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.bold),
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text("Notificações",
                            style: TextStyle(
                                color: textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                        ButtonTheme(
                          alignedDropdown: true,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(dialogCtx);
                              showNotificationSettingsDialog(context);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: subtleBg,
                              foregroundColor: accentColor,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                                side: BorderSide(
                                    color: accentColor.withOpacity(0.3)),
                              ),
                            ),
                            icon: const Icon(
                                Icons.notifications_active_outlined,
                                size: 16),
                            label: const Text("Configurar",
                                style: TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // AÇÕES
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () {
                            waterController.dispose();
                            Navigator.pop(dialogCtx);
                          },
                          child: Text("Cancelar",
                              style: TextStyle(
                                  color: textMuted,
                                  fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () {
                            final waterGoal =
                                int.tryParse(waterController.text.trim()) ??
                                    2000;
                            provider.updateSettings(
                                soundState.value,
                                vibrationState.value,
                                provider.state!.settings.prepSeconds);
                            provider.updateWorkoutReminder(
                                reminderEnabled.value,
                                reminderTime.value.hour,
                                reminderTime.value.minute);
                            provider.updateThemeMode(themeModeState.value);
                            provider.updateWaterGoal(waterGoal);
                            waterController.dispose();
                            Navigator.pop(dialogCtx);
                          },
                          child: Text("Salvar",
                              style: TextStyle(
                                  color: accentColor,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _promptPostponeOrCreateWorkout(BuildContext context,
      WorkoutProvider provider, VoidCallback onConfirmNewWorkout) {
    final accentColor =
        ThemeUtils.getColor(provider.currentProfile?.colorAccent ?? 'Branco');
    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        child: GlassCard(
          useBlur: true,
          borderColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
          borderRadius: 20,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "Treino em Andamento ⏳",
                style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                    fontWeight: FontWeight.bold,
                    fontSize: 16),
              ),
              const SizedBox(height: 12),
              Text(
                "Você possui uma sessão ativa. O que deseja fazer com ela antes de iniciar a nova?",
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), fontSize: 13),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    child: Text("Voltar",
                        style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)),
                            fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      provider.discardActiveWorkout();
                      Navigator.pop(dialogCtx);
                      onConfirmNewWorkout();
                    },
                    child: const Text("Descartar",
                        style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () {
                      provider.postponeActiveWorkout();
                      Navigator.pop(dialogCtx);
                      onConfirmNewWorkout();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                    ),
                    child: const Text("Adiar",
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// VIEW DE TREINO ATIVO (ACTIVE WORKOUT VIEW)
// ==========================================
class ActiveWorkoutView extends StatefulWidget {
  final ActiveWorkoutState activeWorkout;
  final TrackerProvider provider;

  const ActiveWorkoutView({
    super.key,
    required this.activeWorkout,
    required this.provider,
  });

  @override
  State<ActiveWorkoutView> createState() => _ActiveWorkoutViewState();
}

class _ActiveWorkoutViewState extends State<ActiveWorkoutView>
    with WidgetsBindingObserver {
  Timer? _stopwatchTimer;
  Timer? _healthSyncTimer;
  late final ValueNotifier<int> _workoutDurationNotifier;

  // ─── Rest/Prep timer – driven by RestTimerService (global singleton) ───
  // We only keep local UI state here; the actual countdown runs in the service.
  // _countdownSecondsNotifier mirrors RestTimerService.secondsRemaining so the
  // circular ring and text update each second, but the timer keeps running even
  // when this widget is not mounted (user navigated to another tab).
  bool _timerActive = false;
  final bool _showFullScreenRestOverlay = false;
  bool _timerIsPrep = false;
  String _timerNextExName = '';
  int _timerNextSetNum = 0;
  int? _timerNextTargetReps;
  double? _timerNextTargetWeight;
  int _countdownTotalSeconds = 0;

  // Track last endTime to avoid re-registering the same timer
  int _lastEndTime = 0;

  // Global keys for sets and exercise cards to allow accurate scrolling centering
  final Map<String, GlobalKey> _setCardKeys = {};
  final Map<int, GlobalKey> _exerciseCardKeys = {};

  List<List<int>> get _exerciseGroups {
    final exercises = widget.provider.state?.activeWorkout?.exercises ?? [];
    List<List<int>> groups = [];
    for (int i = 0; i < exercises.length; i++) {
      final ex = exercises[i];
      if (ex.supersetId != null &&
          ex.supersetId!.isNotEmpty &&
          groups.isNotEmpty &&
          groups.last.isNotEmpty &&
          exercises[groups.last.first].supersetId == ex.supersetId) {
        groups.last.add(i);
      } else {
        groups.add([i]);
      }
    }
    return groups;
  }

  int _groupIndexForExercise(int exIdx) {
    final groups = _exerciseGroups;
    for (int g = 0; g < groups.length; g++) {
      if (groups[g].contains(exIdx)) return g;
    }
    return 0;
  }

  GlobalKey _getOrCreateKey(int exIdx, int setIdx) {
    final keyStr = '${exIdx}_$setIdx';
    return _setCardKeys.putIfAbsent(keyStr, () => GlobalKey());
  }

  GlobalKey _getExerciseCardKey(int exIdx) {
    return _exerciseCardKeys.putIfAbsent(exIdx, () => GlobalKey());
  }

  // Controladores de páginas para exercícios
  int _currentExIdx = 0;
  late PageController _pageController;
  final Map<int, ScrollController> _scrollControllers = {};

  ScrollController _getScrollController(int groupIndex) {
    return _scrollControllers.putIfAbsent(
        groupIndex, () => ScrollController());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentExIdx = widget.activeWorkout.currentExerciseIndex;
    final initialGroupIdx = _groupIndexForExercise(_currentExIdx);
    _pageController =
        PageController(initialPage: initialGroupIdx, viewportFraction: 0.95);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToNextSet(_currentExIdx);
    });

    // Calculate initial elapsed seconds from startTime if valid
    final initialElapsed = _calculateRealElapsed();
    _workoutDurationNotifier = ValueNotifier<int>(
      initialElapsed > 0 ? initialElapsed : widget.activeWorkout.elapsedSeconds,
    );

    // Iniciar cronômetro do treino
    _startStopwatch();

    // Sincronizar métricas de saúde inicialmente e a cada 15 segundos
    widget.provider.syncHealthMetrics();
    _healthSyncTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      widget.provider.syncHealthMetrics();
    });

    // Ouvir alterações do provedor para sincronizar timer de descanso e exercício atual
    widget.provider.addListener(_onProviderChange);

    // Listen to RestTimerService for tick sounds (the service itself handles the countdown)
    RestTimerService.instance.secondsRemaining.addListener(_onRestTimerTick);

    // Sync initial timer state from service (in case user navigated back during rest)
    _syncFromService();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.provider.removeListener(_onProviderChange);
    RestTimerService.instance.secondsRemaining.removeListener(_onRestTimerTick);
    _stopwatchTimer?.cancel();
    _healthSyncTimer?.cancel();
    _workoutDurationNotifier.dispose();
    _pageController.dispose();
    for (var sc in _scrollControllers.values) {
      sc.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncElapsedSecondsFromClock();
    }
  }

  int _calculateRealElapsed() {
    final start = widget.activeWorkout.startTime;
    if (start <= 0) return widget.activeWorkout.elapsedSeconds;
    final now = DateTime.now().millisecondsSinceEpoch;
    final diff = (now - start) ~/ 1000;
    return diff > 0 ? diff : widget.activeWorkout.elapsedSeconds;
  }

  void _syncElapsedSecondsFromClock() {
    if (!mounted || widget.activeWorkout.paused) return;
    final realElapsed = _calculateRealElapsed();
    if (_workoutDurationNotifier.value != realElapsed) {
      _workoutDurationNotifier.value = realElapsed;
      widget.provider.updateWorkoutTimer(realElapsed);
    }
  }

  void _startStopwatch() {
    _stopwatchTimer?.cancel();
    _stopwatchTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!widget.activeWorkout.paused) {
        final realElapsed = _calculateRealElapsed();
        if (realElapsed != _workoutDurationNotifier.value) {
          _workoutDurationNotifier.value = realElapsed;
          widget.provider.updateWorkoutTimer(realElapsed);
        }
      }
    });
  }

  /// Called every second by RestTimerService – play tick sound if near end.
  void _onRestTimerTick() {
    if (!mounted) return;
    final remaining = RestTimerService.instance.secondsRemaining.value;
    final settings = widget.provider.state?.settings;
    if (settings?.sound == true && remaining <= 3 && remaining > 0) {
      SystemSound.play(SystemSoundType.click);
    }
  }

  /// Sync local UI state from the global RestTimerService.
  void _syncFromService() {
    final svc = RestTimerService.instance;
    final active = svc.isActive.value;
    if (active != _timerActive ||
        svc.isPrep.value != _timerIsPrep ||
        svc.nextExName.value != _timerNextExName ||
        svc.nextSetNum.value != _timerNextSetNum ||
        svc.nextTargetReps.value != _timerNextTargetReps ||
        svc.nextTargetWeight.value != _timerNextTargetWeight ||
        svc.totalSeconds.value != _countdownTotalSeconds) {
      if (mounted) {
        setState(() {
          _timerActive = active;
          _timerIsPrep = svc.isPrep.value;
          _timerNextExName = svc.nextExName.value;
          _timerNextSetNum = svc.nextSetNum.value;
          _timerNextTargetReps = svc.nextTargetReps.value;
          _timerNextTargetWeight = svc.nextTargetWeight.value;
          _countdownTotalSeconds = svc.totalSeconds.value;
        });
      }
    }
  }

  bool _autoFinishDialogShowing = false;

  void _onProviderChange() {
    if (!mounted) return;
    final active = widget.provider.state?.activeWorkout;
    if (active == null) {
      _autoFinishDialogShowing = false;
      return;
    }

    if (active.currentExerciseIndex != _currentExIdx) {
      final newExIdx = active.currentExerciseIndex;
      final targetGroupIdx = _groupIndexForExercise(newExIdx);
      setState(() {
        _currentExIdx = newExIdx;
      });
      if (_pageController.hasClients) {
        final currentPage = _pageController.page?.round() ?? 0;
        if (currentPage != targetGroupIdx) {
          _pageController.animateToPage(
            targetGroupIdx,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        }
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToNextSet(newExIdx);
      });
    } else if (_pageController.hasClients) {
      final targetGroupIdx = _groupIndexForExercise(_currentExIdx);
      final currentPage = _pageController.page?.round() ?? 0;
      if (currentPage != targetGroupIdx) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pageController.hasClients) {
            _pageController.jumpToPage(targetGroupIdx);
          }
        });
      }
    }

    // Auto-finalize workout when all sets of all exercises are completed
    final bool allDone = active.exercises
        .every((ex) => ex.setsState.every((setDone) => setDone));
    if (allDone && !_autoFinishDialogShowing) {
      _autoFinishDialogShowing = true;
      // Schedule dialog launch after current build frame to avoid layout errors
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _finishWorkoutDirectly(context);
      });
    }

    final timerState = active.restTimer;
    if (timerState == null) {
      if (_timerActive) {
        setState(() {
          _timerActive = false;
        });
      }
    } else {
      // A new timer started in the provider – register its completion callback
      // only if the endTime changed (avoid duplicate registrations).
      if (_lastEndTime != timerState.endTime) {
        _lastEndTime = timerState.endTime;
        // The RestTimerService was already started by TrackerProvider.startRestTimer().
        // We just update local UI state and attach the completion callback.
        RestTimerService.instance.onTimerCompleted = _handleTimerCompleted;
      }
      final svc = RestTimerService.instance;
      setState(() {
        _timerActive = svc.isActive.value;
        _timerIsPrep = svc.isPrep.value;
        _countdownTotalSeconds = svc.totalSeconds.value;
        _timerNextExName = svc.nextExName.value;
        _timerNextSetNum = svc.nextSetNum.value;
        _timerNextTargetReps = svc.nextTargetReps.value;
        _timerNextTargetWeight = svc.nextTargetWeight.value;
      });
    }
  }

  void _handleTimerCompleted() {
    if (!mounted) return;
    final settings = widget.provider.state?.settings;
    if (settings?.vibration == true) {
      HapticFeedback.mediumImpact();
    }
    if (settings?.sound == true) {
      SystemSound.play(SystemSoundType.click);
    }

    setState(() {
      _timerActive = false;
    });

    widget.provider.clearRestTimer();
  }

  @override
  Widget build(BuildContext context) {
    final workout = widget.activeWorkout;
    final exercises = workout.exercises;
    final accentColor =
        ThemeUtils.getColor(widget.provider.currentProfile.colorAccent);
    final hr = widget.provider.currentHeartRate > 0
        ? widget.provider.currentHeartRate
        : workout.heartRate;
    final cal = widget.provider.todayBurnedCalories > 0
        ? widget.provider.todayBurnedCalories
        : workout.activeCalories;

    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    final isDarkActive = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          backgroundColor: isDarkActive ? Colors.black : const Color(0xFFF2F2F7),
          body: Stack(
            children: [
              // Dynamic Glowing Background
              Positioned.fill(
                child: AnimatedContainer(
                  duration: const Duration(seconds: 2),
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.8),
                      radius: 1.5,
                      colors: [
                        accentColor.withOpacity(isDarkActive ? 0.15 : 0.06),
                        isDarkActive ? Colors.black : const Color(0xFFF2F2F7),
                      ],
                    ),
                  ),
                ),
              ),
              // Tela Principal de Treino Ativo
              Column(
                children: [
                  // Barra Superior Compacta Glass (~48px)
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Esquerda: Nome do Treino + Chip do Exercício Atual
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: accentColor.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                        color: accentColor.withOpacity(0.35)),
                                  ),
                                  child: Text(
                                    workout.name.toUpperCase(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: accentColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                              ),
                              if (exercises.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                if (workout.executionType ==
                                        RoutineExecutionType.circuit &&
                                    workout.circuitCycles > 0) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.deepOrangeAccent
                                          .withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                          color: Colors.deepOrangeAccent
                                              .withOpacity(0.35)),
                                    ),
                                    child: Text(
                                      "Ciclo ${(_currentExIdx ~/ (exercises.length / workout.circuitCycles)) + 1}/${workout.circuitCycles}",
                                      style: const TextStyle(
                                        color: Colors.deepOrangeAccent,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.06),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    workout.executionType ==
                                                RoutineExecutionType.circuit &&
                                            workout.circuitCycles > 0 &&
                                            exercises.length >=
                                                workout.circuitCycles
                                        ? "Ex. ${(_currentExIdx % (exercises.length ~/ workout.circuitCycles)) + 1}/${exercises.length ~/ workout.circuitCycles}"
                                        : "Ex. ${_currentExIdx + 1}/${exercises.length}",
                                    style: TextStyle(
                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                        // Centro/Direita: Cronômetro Compacto + Telemetria Inline + Menu
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Cronômetro digital em cápsula com telemetria
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.06),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: Colors.white.withOpacity(0.1)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.timer_outlined,
                                      color: accentColor, size: 14),
                                  const SizedBox(width: 5),
                                  ValueListenableBuilder<int>(
                                    valueListenable: _workoutDurationNotifier,
                                    builder: (context, elapsed, child) {
                                      return Text(
                                        _formatDuration(elapsed),
                                        style: TextStyle(
                                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                                          fontSize: 13,
                                          fontWeight: FontWeight.w900,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures()
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                  if (hr > 0) ...[
                                    const SizedBox(width: 8),
                                    Text("❤️ $hr",
                                        style: const TextStyle(
                                            color: Colors.redAccent,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold)),
                                  ],
                                  if (cal > 0) ...[
                                    const SizedBox(width: 6),
                                    Text("🔥 $cal",
                                        style: const TextStyle(
                                            color: Colors.orangeAccent,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold)),
                                  ],
                                ],
                              ),
                            ),

                            const SizedBox(width: 4),

                            // Menu de Opções Rápido (Adiar / Descartar)
                            PopupMenuButton<String>(
                              color: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? const Color(0xff2c2c2e)
                                  : Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16)),
                              icon: Icon(Icons.more_vert_rounded,
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onSelected: (value) {
                                if (value == 'postpone') {
                                  widget.provider.postponeActiveWorkout();
                                } else if (value == 'discard') {
                                  _confirmDiscardWorkout(context);
                                } else if (value == 'reorder') {
                                  _showReorderExercisesSheet(context);
                                }
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: 'reorder',
                                  child: Row(
                                    children: [
                                      const Icon(Icons.swap_vert,
                                          color: Colors.blueAccent, size: 20),
                                      const SizedBox(width: 12),
                                      Text("Reordenar",
                                          style:
                                              TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)))),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'postpone',
                                  child: Row(
                                    children: [
                                      Icon(Icons.snooze,
                                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.amberAccent : const Color(0xFFB45309)), size: 20),
                                      const SizedBox(width: 12),
                                      Text("Adiar Treino",
                                          style:
                                              TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)))),
                                    ],
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'discard',
                                  child: Row(
                                    children: [
                                      Icon(Icons.close,
                                          color: Colors.redAccent, size: 20),
                                      SizedBox(width: 12),
                                      Text("Descartar",
                                          style: TextStyle(
                                              color: Colors.redAccent)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Micro-barra de Progresso Segmentada Clicável (toque para pular direto ao exercício)
                  if (exercises.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 2),
                      child: Row(
                        children: List.generate(exercises.length, (index) {
                          final isCurrent = _currentExIdx == index;
                          final isCompleted =
                              exercises[index].setsState.isNotEmpty &&
                                  exercises[index]
                                      .setsState
                                      .every((done) => done);
                          return Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                final targetGroup = _groupIndexForExercise(index);
                                setState(() => _currentExIdx = index);
                                widget.provider.setCurrentExerciseIndex(index);
                                if (_pageController.hasClients) {
                                  _pageController.animateToPage(
                                    targetGroup,
                                    duration: const Duration(milliseconds: 240),
                                    curve: Curves.easeOutCubic,
                                  );
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 260),
                                  height: isCurrent ? 5 : 3.5,
                                  decoration: BoxDecoration(
                                    color: isCurrent
                                        ? accentColor
                                        : isCompleted
                                            ? accentColor.withOpacity(0.45)
                                            : (Theme.of(context).brightness ==
                                                        Brightness.dark
                                                    ? Colors.white
                                                    : Colors.black)
                                                .withOpacity(0.14),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),

                  // Barra de Ações Rápidas Compacta
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Builder(builder: (context) {
                      final isDark =
                          Theme.of(context).brightness == Brightness.dark;
                      final chipBg = (isDark ? Colors.white : Colors.black)
                          .withOpacity(0.05);
                      final chipBorder = (isDark ? Colors.white : Colors.black)
                          .withOpacity(0.08);
                      final chipText =
                          isDark ? Colors.white70 : const Color(0xFF3C3C43);

                      Widget quickBtn(
                          IconData icon, String label, VoidCallback onTap,
                          {bool highlight = false}) {
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onTap();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: highlight
                                  ? accentColor.withOpacity(0.14)
                                  : chipBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: highlight
                                      ? accentColor.withOpacity(0.35)
                                      : chipBorder),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(icon,
                                    size: 13,
                                    color: highlight ? accentColor : chipText),
                                const SizedBox(width: 5),
                                Text(
                                  label,
                                  style: TextStyle(
                                    color: highlight ? accentColor : chipText,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return Row(
                        children: [
                          quickBtn(Icons.calculate_outlined, "Anilhas", () {
                            showDialog(
                              context: context,
                              builder: (_) =>
                                  PlateCalculatorDialog(accentColor: accentColor),
                            );
                          }),
                          const SizedBox(width: 8),
                          quickBtn(Icons.swap_vert_rounded, "Reordenar", () {
                            _showReorderExercisesSheet(context);
                          }),
                          const Spacer(),
                          if (exercises.isNotEmpty &&
                              _currentExIdx >= 0 &&
                              _currentExIdx < exercises.length)
                            quickBtn(Icons.local_fire_department_outlined,
                                "+ Aquec.", () {
                              final group = widget.provider.workoutProvider
                                      ?.getSupersetGroupIndices(_currentExIdx) ??
                                  <int>[_currentExIdx];
                              final isBiSet = group.length > 1 &&
                                  workout.executionType !=
                                      RoutineExecutionType.circuit;
                              widget.provider.addWarmupSet(_currentExIdx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(isBiSet
                                      ? "Série de aquecimento (A) adicionada aos exercícios do bi-set!"
                                      : "Série de aquecimento (A) adicionada no início!"),
                                  duration: const Duration(seconds: 2),
                                  behavior: SnackBarBehavior.floating,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10)),
                                ),
                              );
                            }, highlight: true),
                        ],
                      );
                    }),
                  ),

                  // Carrossel de Exercícios (PageView)
                  if (exercises.isNotEmpty)
                    Expanded(
                      child: PageView.builder(
                        controller: _pageController,
                        physics: const BouncingScrollPhysics(),
                        onPageChanged: (groupIndex) {
                          final groups = _exerciseGroups;
                          if (groupIndex < 0 || groupIndex >= groups.length) {
                            return;
                          }
                          final group = groups[groupIndex];
                          final targetExIdx = group.firstWhere(
                            (i) => exercises[i].setsState.contains(false),
                            orElse: () => group.first,
                          );
                          setState(() {
                            _currentExIdx = targetExIdx;
                          });
                          widget.provider.setCurrentExerciseIndex(targetExIdx);
                          _scrollToNextSet(targetExIdx, fromUserSwipe: true);
                        },
                        itemCount: _exerciseGroups.length,
                        itemBuilder: (context, groupIndex) {
                          final group = _exerciseGroups[groupIndex];
                          final isSupersetGroup = group.length > 1 &&
                              workout.executionType !=
                                  RoutineExecutionType.circuit;
                          return SingleChildScrollView(
                            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                            controller: _getScrollController(groupIndex),
                            padding: const EdgeInsets.only(left: 8, right: 8, top: 4, bottom: 160),
                            child: Column(
                              children: [
                                if (isSupersetGroup)
                                  _buildSupersetGroupHeader(group, accentColor),
                                for (int i = 0; i < group.length; i++) ...[
                                  KeyedSubtree(
                                    key: _getExerciseCardKey(group[i]),
                                    child: _buildExerciseCard(
                                      exercises[group[i]],
                                      group[i],
                                      accentColor,
                                      groupPos: isSupersetGroup ? i : null,
                                    ),
                                  ),
                                  if (i < group.length - 1)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                                      child: Icon(Icons.link, color: accentColor.withOpacity(0.5), size: 28),
                                    ),
                                ],

                                // Botão Concluir Treino no último grupo
                                if (groupIndex == _exerciseGroups.length - 1)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                        top: 20.0, bottom: 20.0),
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        _finishWorkoutDirectly(context);
                                      },
                                      icon: const Icon(
                                          Icons.check_circle_outline,
                                          size: 22,
                                          color: Colors.black),
                                      label: const Text(
                                        "FINALIZAR TREINO",
                                        style: TextStyle(
                                            color: Colors.black,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 15,
                                            letterSpacing: 1),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: accentColor,
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(20)),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 24, vertical: 14),
                                        elevation: 8,
                                        shadowColor:
                                            accentColor.withOpacity(0.5),
                                      ),
                                    ),
                                  )
                                else
                                  const SizedBox(height: 20),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),

              // FLOATING BOTTOM ACTION BAR (oculta quando o banner de descanso está ativo para nunca sobrepor)
              if (!keyboardOpen && !_timerActive)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 96,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white).withOpacity(0.85),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                              color: Colors.white.withOpacity(0.12), width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.35),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            )
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Botão Play/Pause Compacto
                            GestureDetector(
                              onTap: () {
                                widget.provider.pauseWorkout(!workout.paused);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: workout.paused
                                      ? (Theme.of(context).brightness == Brightness.dark ? Colors.amberAccent : const Color(0xFFB45309)).withOpacity(0.2)
                                      : accentColor.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: workout.paused
                                        ? (Theme.of(context).brightness == Brightness.dark ? Colors.amberAccent : const Color(0xFFB45309)).withOpacity(0.5)
                                        : accentColor.withOpacity(0.4),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      workout.paused
                                          ? Icons.play_arrow_rounded
                                          : Icons.pause_rounded,
                                      color: workout.paused
                                          ? (Theme.of(context).brightness == Brightness.dark ? Colors.amberAccent : const Color(0xFFB45309))
                                          : accentColor,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      workout.paused ? "PAUSADO" : "PAUSAR",
                                      style: TextStyle(
                                        color: workout.paused
                                            ? (Theme.of(context).brightness == Brightness.dark ? Colors.amberAccent : const Color(0xFFB45309))
                                            : accentColor,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // Botão Finalizar Treino (Direita)
                            GestureDetector(
                              onTap: () {
                                _finishWorkoutDirectly(context);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: accentColor,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.check_circle_outline_rounded,
                                      color: Colors.black,
                                      size: 16,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      "FINALIZAR",
                                      style: TextStyle(
                                        color: Colors.black,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // OVERLAY DE DESCANSO / PREPARO ATIVO - DISABLED IN FAVOR OF FLOATING BAR
              if (_timerActive && _showFullScreenRestOverlay)
                Positioned.fill(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: Container(
                      color: Colors.black.withOpacity(0.94),
                      child: SafeArea(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            return SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                    minHeight: constraints.maxHeight),
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    left: 24,
                                    right: 24,
                                    top: 24,
                                    bottom: 24 +
                                        88 +
                                        MediaQuery.of(context).padding.bottom,
                                  ),
                                  child: Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      // Cabeçalho da tela de descanso
                                      Column(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 16, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: _timerIsPrep
                                                  ? Colors.amber
                                                      .withOpacity(0.12)
                                                  : accentColor
                                                      .withOpacity(0.12),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              border: Border.all(
                                                color: _timerIsPrep
                                                    ? Colors.amber
                                                        .withOpacity(0.25)
                                                    : accentColor
                                                        .withOpacity(0.25),
                                                width: 1.5,
                                              ),
                                            ),
                                            child: Text(
                                              _timerIsPrep
                                                  ? "TEMPO DE PREPARO"
                                                  : "DESCANSO ATIVO",
                                              style: TextStyle(
                                                color: _timerIsPrep
                                                    ? Colors.amber
                                                    : accentColor,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: 1.5,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),

                                      // Painel Central com Timer e controles de acréscimo
                                      Column(
                                        children: [
                                          ValueListenableBuilder<int>(
                                            valueListenable: RestTimerService
                                                .instance.secondsRemaining,
                                            builder:
                                                (context, remaining, child) {
                                              return Stack(
                                                alignment: Alignment.center,
                                                children: [
                                                  // Anel de progresso grande e elegante
                                                  SizedBox(
                                                    width: 220,
                                                    height: 220,
                                                    child:
                                                        CircularProgressIndicator(
                                                      value: _countdownTotalSeconds >
                                                              0
                                                          ? (remaining /
                                                              _countdownTotalSeconds)
                                                          : 0,
                                                      strokeWidth: 6,
                                                      backgroundColor: Colors
                                                          .white
                                                          .withOpacity(0.04),
                                                      valueColor:
                                                          AlwaysStoppedAnimation<
                                                                  Color>(
                                                              _timerIsPrep
                                                                  ? Colors.amber
                                                                  : accentColor),
                                                    ),
                                                  ),
                                                  Column(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        "$remaining",
                                                        style: TextStyle(
                                                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                                                          fontSize: 72,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          letterSpacing: -2.0,
                                                        ),
                                                      ),
                                                      Text(
                                                        "segundos",
                                                        style: TextStyle(
                                                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : const Color(0xFFAEAEB2)),
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              );
                                            },
                                          ),
                                          const SizedBox(height: 32),
                                          // Ajustes rápidos de tempo (+15s / -15s) - Mais destacados
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Container(
                                                decoration: BoxDecoration(
                                                  color: Colors.white
                                                      .withOpacity(0.06),
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                  border: Border.all(
                                                      color: Colors.white
                                                          .withOpacity(0.12),
                                                      width: 1.5),
                                                ),
                                                child: IconButton(
                                                  onPressed: () {
                                                    final currentRemaining =
                                                        RestTimerService
                                                            .instance
                                                            .secondsRemaining
                                                            .value;
                                                    if (currentRemaining > 15) {
                                                      widget.provider
                                                          .startRestTimer(
                                                        currentRemaining - 15,
                                                        _timerNextExName,
                                                        _timerNextSetNum,
                                                        _timerIsPrep,
                                                      );
                                                    }
                                                  },
                                                  icon: Text("-15s",
                                                      style: TextStyle(
                                                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 16)),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 16,
                                                      vertical: 12),
                                                  constraints:
                                                      const BoxConstraints(
                                                          minWidth: 56,
                                                          minHeight: 56),
                                                ),
                                              ),
                                              const SizedBox(width: 24),
                                              Container(
                                                decoration: BoxDecoration(
                                                  color: accentColor
                                                      .withOpacity(0.12),
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                  border: Border.all(
                                                      color: accentColor
                                                          .withOpacity(0.3),
                                                      width: 1.0),
                                                ),
                                                child: IconButton(
                                                  onPressed: () {
                                                    final currentRemaining =
                                                        RestTimerService
                                                            .instance
                                                            .secondsRemaining
                                                            .value;
                                                    widget.provider
                                                        .startRestTimer(
                                                      currentRemaining + 15,
                                                      _timerNextExName,
                                                      _timerNextSetNum,
                                                      _timerIsPrep,
                                                    );
                                                  },
                                                  icon: Text("+15s",
                                                      style: TextStyle(
                                                          color: accentColor,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 16)),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 16,
                                                      vertical: 12),
                                                  constraints:
                                                      const BoxConstraints(
                                                          minWidth: 56,
                                                          minHeight: 56),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),

                                      // Próximo Exercício e Botão de Pular no rodapé
                                      Column(
                                        children: [
                                          GlassCard(
                                            padding: const EdgeInsets.all(16),
                                            borderColor:
                                                (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.06),
                                            borderRadius: 16,
                                            child: Column(
                                              children: [
                                                Text(
                                                  _timerIsPrep
                                                      ? "PREPARE-SE PARA A SÉRIE $_timerNextSetNum"
                                                      : "PRÓXIMO EXERCÍCIO",
                                                  style: TextStyle(
                                                    color: _timerIsPrep
                                                        ? Colors.amber
                                                            .withOpacity(0.7)
                                                        : accentColor
                                                            .withOpacity(0.7),
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: 1.0,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                Text(
                                                  _timerNextExName,
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                                                    fontSize: 20,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  "Série $_timerNextSetNum",
                                                  style: TextStyle(
                                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)),
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                                if (_timerNextTargetReps !=
                                                        null &&
                                                    _timerNextTargetWeight !=
                                                        null)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            top: 4),
                                                    child: Text(
                                                      "$_timerNextTargetReps reps • ${_timerNextTargetWeight == _timerNextTargetWeight!.toInt() ? _timerNextTargetWeight!.toInt() : _timerNextTargetWeight} kg",
                                                      style: TextStyle(
                                                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)),
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 20),
                                          // Botão de Pular Premium
                                          SizedBox(
                                            width: double.infinity,
                                            height: 52,
                                            child: ElevatedButton(
                                              onPressed: () {
                                                widget.provider
                                                    .clearRestTimer();
                                              },
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: Colors.white,
                                                foregroundColor: Colors.black,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                ),
                                                elevation: 0,
                                              ),
                                              child: Text(
                                                _timerIsPrep
                                                    ? "Iniciar Exercício Agora"
                                                    : "Pular Descanso",
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w900,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ));
  }

  Widget _buildSupersetGroupHeader(List<int> group, Color accentColor) {
    final wp = widget.provider.workoutProvider;
    if (wp == null || group.length <= 1) return const SizedBox.shrink();
    final exercises = widget.activeWorkout.exercises;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = isDark ? Colors.white60 : const Color(0xFF6E6E73);
    final isNoRest = group.any((i) => exercises[i].supersetNoRest);

    // Verifica se ainda há séries de aquecimento pendentes no grupo
    bool hasPendingWarmup = false;
    int maxWorkingRounds = 0;
    int minWorkingDone = 999;
    for (final i in group) {
      final ex = exercises[i];
      int workingTotal = 0;
      int workingDone = 0;
      for (int s = 0; s < ex.setsState.length; s++) {
        final isW = ex.setTypes != null &&
            s < ex.setTypes!.length &&
            ex.setTypes![s].toUpperCase() == 'W';
        if (isW) {
          if (!ex.setsState[s]) hasPendingWarmup = true;
        } else {
          workingTotal++;
          if (ex.setsState[s]) workingDone++;
        }
      }
      if (workingTotal > maxWorkingRounds) maxWorkingRounds = workingTotal;
      if (workingDone < minWorkingDone) minWorkingDone = workingDone;
    }
    if (minWorkingDone == 999) minWorkingDone = 0;
    final currentRound =
        (minWorkingDone + 1).clamp(1, maxWorkingRounds > 0 ? maxWorkingRounds : 1);
    final statusTitle = hasPendingWarmup
        ? "${group.length == 2 ? 'BI-SET' : 'SUPERSET'} • Aquecimento"
        : "${group.length == 2 ? 'BI-SET' : 'SUPERSET'} • Rodada $currentRound/$maxWorkingRounds";

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: accentColor.withOpacity(isDark ? 0.11 : 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withOpacity(isDark ? 0.38 : 0.30),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasPendingWarmup
                    ? Icons.local_fire_department_rounded
                    : Icons.link_rounded,
                size: 15,
                color: hasPendingWarmup ? Colors.amber : accentColor,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  statusTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: hasPendingWarmup ? Colors.amber : accentColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  wp.toggleSupersetNoRest(group.first);
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isNoRest
                        ? Colors.orange.withOpacity(0.18)
                        : (isDark ? Colors.white : Colors.black)
                            .withOpacity(0.06),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isNoRest
                          ? Colors.orange.withOpacity(0.55)
                          : (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.10),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isNoRest ? Icons.bolt_rounded : Icons.timer_outlined,
                        size: 12,
                        color: isNoRest ? Colors.orange : muted,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        isNoRest ? "Sem descanso" : "Descanso/rodada",
                        style: TextStyle(
                          color: isNoRest ? Colors.orange : muted,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  wp.unlinkSuperset(group.first);
                },
                child: Tooltip(
                  message: "Desconectar bi-set",
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(Icons.link_off_rounded, size: 16, color: muted),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: List.generate(group.length, (pos) {
              final gIdx = group[pos];
              final gEx = exercises[gIdx];
              final isCurrent = gIdx == _currentExIdx;
              final doneCount = gEx.setsState.where((d) => d).length;
              final letter = String.fromCharCode(65 + pos); // A, B, C
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: pos < group.length - 1 ? 6 : 0),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      if (!isCurrent) {
                        setState(() => _currentExIdx = gIdx);
                        widget.provider.setCurrentExerciseIndex(gIdx);
                      }
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) _scrollToNextSet(gIdx);
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 7),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? accentColor.withOpacity(isDark ? 0.24 : 0.18)
                            : (isDark ? Colors.white : Colors.black)
                                .withOpacity(0.04),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: isCurrent
                              ? accentColor
                              : (isDark ? Colors.white : Colors.black)
                                  .withOpacity(0.08),
                          width: isCurrent ? 1.4 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 18,
                            height: 18,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? accentColor
                                  : (isDark ? Colors.white : Colors.black)
                                      .withOpacity(0.10),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              letter,
                              style: TextStyle(
                                color: isCurrent
                                    ? (accentColor.computeLuminance() > 0.5
                                        ? Colors.black
                                        : Colors.white)
                                    : muted,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  gEx.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isCurrent ? textPrimary : muted,
                                    fontSize: 11,
                                    fontWeight: isCurrent
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  "$doneCount/${gEx.sets} séries",
                                  style: TextStyle(
                                    color: isCurrent
                                        ? accentColor
                                        : muted.withOpacity(0.75),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildExerciseCard(ActiveExercise ex, int exIdx, Color accentColor,
      {int? groupPos}) {
    final isCardio = ex.isCardio;
    final isSingleCardio = isCardio && !ex.allowCardioSets;
    final bool isInSupersetCard = groupPos != null;
    final bool isFocusedInSuperset = !isInSupersetCard || exIdx == _currentExIdx;

    // Calculate total accumulated volume for strength exercises
    double totalVolume = 0;
    for (int i = 0; i < ex.sets; i++) {
      if (ex.setsState[i]) {
        final w = (ex.weightsPerSet != null && i < ex.weightsPerSet!.length)
            ? ex.weightsPerSet![i]
            : ex.weight;
        final r = (ex.repsPerSet != null && i < ex.repsPerSet!.length)
            ? ex.repsPerSet![i]
            : ex.reps;
        totalVolume += (w * r);
      }
    }

    const cardioAccent = Color(0xff00e676); // Vibrant Lime/Cyan for Cardio

    return GlassCard(
      padding: const EdgeInsets.all(16),
      borderColor: isCardio
          ? cardioAccent.withOpacity(0.25)
          : (isInSupersetCard && isFocusedInSuperset
              ? accentColor.withOpacity(0.55)
              : accentColor.withOpacity(0.15)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Category Icon, Name and Badges
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: isInSupersetCard && !isFocusedInSuperset
                ? () {
                    HapticFeedback.selectionClick();
                    setState(() => _currentExIdx = exIdx);
                    widget.provider.setCurrentExerciseIndex(exIdx);
                  }
                : null,
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isCardio
                      ? cardioAccent.withOpacity(0.12)
                      : accentColor.withOpacity(
                          isInSupersetCard && isFocusedInSuperset ? 0.22 : 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isCardio
                        ? cardioAccent.withOpacity(0.4)
                        : accentColor.withOpacity(
                            isInSupersetCard && isFocusedInSuperset ? 0.75 : 0.4),
                    width: 1.5,
                  ),
                ),
                child: groupPos != null
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: Center(
                          child: Text(
                            String.fromCharCode(65 + groupPos),
                            style: TextStyle(
                              color: isCardio ? cardioAccent : accentColor,
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      )
                    : Icon(
                        isCardio ? Icons.directions_run : Icons.fitness_center,
                        color: isCardio ? cardioAccent : accentColor,
                        size: 20,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              final libEx = widget.provider.state?.library
                                      .where((l) => l.id == ex.id)
                                      .firstOrNull ??
                                  LibraryExercise(
                                    id: ex.id,
                                    name: ex.name,
                                    muscle: ex.muscle,
                                    measurementType: ex.measurementType,
                                  );
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      ExerciseHubScreen(exercise: libEx),
                                ),
                              );
                            },
                            child: Text(
                              ex.name,
                              style: TextStyle(
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.2),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: IconButton(
                            icon: Icon(Icons.more_vert,
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), size: 20),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => _showExerciseOptionsBottomSheet(
                                context, widget.provider, ex, exIdx, accentColor),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.06),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08)),
                          ),
                          child: Text(
                            ex.muscle.toUpperCase(),
                            style: TextStyle(
                              color: isCardio ? cardioAccent : accentColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        if (ex.executionType != null &&
                            ex.executionType!.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Text(
                            "• ${ex.executionType}",
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 11),
                          ),
                        ],
                      ],
                    ),
                    Builder(builder: (context) {
                      final customNote = widget.provider.state?.exerciseNotes[ex.id]?.trim();
                      final libNote = widget.provider.state?.library
                          .where((l) => l.id == ex.id)
                          .firstOrNull
                          ?.notes
                          ?.trim();
                      final displayNote = (customNote != null && customNote.isNotEmpty)
                          ? customNote
                          : (libNote != null && libNote.isNotEmpty ? libNote : null);
                      if (displayNote == null) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            Icon(Icons.edit_note_rounded, color: accentColor, size: 14),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                displayNote,
                                style: TextStyle(
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF48484A)),
                                  fontSize: 11.5,
                                  fontStyle: FontStyle.italic,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
              if (!isCardio && totalVolume > 0) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: accentColor.withOpacity(0.3)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        "VOLUME",
                        style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)),
                            fontSize: 8,
                            fontWeight: FontWeight.w800),
                      ),
                      Text(
                        "${totalVolume.toStringAsFixed(0)} kg",
                        style: TextStyle(
                            color: accentColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          ),

          const SizedBox(height: 12),

          // Sugestão inteligente de progressão de carga
          if (!isSingleCardio && ex.measurementType != MeasurementType.time)
            Builder(builder: (context) {
              final lastPerf = widget.provider.workoutProvider?.getLastPerformance(ex.name);
              if (lastPerf == null || lastPerf.weight <= 0) return const SizedBox.shrink();
              if (lastPerf.completedSets < ex.sets) return const SizedBox.shrink();
              final currentRefWeight = (ex.weightsPerSet != null && ex.weightsPerSet!.isNotEmpty)
                  ? ex.weightsPerSet!.first
                  : ex.weight;
              if (currentRefWeight > lastPerf.weight) return const SizedBox.shrink();
              final hasUncompleted = ex.setsState.any((done) => !done);
              if (!hasUncompleted) return const SizedBox.shrink();

              final double step = currentRefWeight >= 20 ? 2.5 : 1.0;
              final double suggestedWeight = currentRefWeight + step;
              final stepLabel = step == 2.5 ? "+2.5 kg" : "+1 kg";
              final targetLabel = suggestedWeight % 1 == 0
                  ? "${suggestedWeight.toStringAsFixed(0)} kg"
                  : "${suggestedWeight.toStringAsFixed(1)} kg";

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.green.withOpacity(0.32)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.trending_up_rounded,
                        size: 16,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.greenAccent
                            : const Color(0xFF1E8E3E)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "Pronto para subir para $targetLabel ($stepLabel)",
                        style: TextStyle(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.greenAccent
                              : const Color(0xFF1E8E3E),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        for (int i = 0; i < ex.sets; i++) {
                          if (i < ex.setsState.length && !ex.setsState[i]) {
                            final r = (ex.repsPerSet != null && i < ex.repsPerSet!.length)
                                ? ex.repsPerSet![i]
                                : ex.reps;
                            widget.provider.updateExerciseSetWeightReps(
                                exIdx, i, suggestedWeight, r);
                          }
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.greenAccent
                              : const Color(0xFF1E8E3E),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          "Aplicar",
                          style: TextStyle(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? Colors.black
                                : Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),

          // Botão rápido para ligar Bi-set no meio do treino (quando ainda não está em Bi-set)
          Builder(builder: (context) {
            if (widget.activeWorkout.executionType ==
                RoutineExecutionType.circuit) {
              return const SizedBox.shrink();
            }
            final wp = widget.provider.workoutProvider;
            if (wp == null) return const SizedBox.shrink();
            final group = wp.getSupersetGroupIndices(exIdx);
            if (group.length > 1) return const SizedBox.shrink();

            final isDark = Theme.of(context).brightness == Brightness.dark;
            final muted = isDark ? Colors.white60 : const Color(0xFF6E6E73);

            if (exIdx < widget.activeWorkout.exercises.length - 1) {
              final nextEx = widget.activeWorkout.exercises[exIdx + 1];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      wp.toggleSupersetWithNext(exIdx);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.white : Colors.black)
                            .withOpacity(0.045),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.09),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.link_rounded, size: 14, color: accentColor),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              "Fazer em bi-set com ${nextEx.name}",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }

            return const SizedBox.shrink();
          }),

          // Lista de Séries ou Sessão de Cardio Única
          Builder(builder: (context) {
            // For single cardio sessions, show one input instead of multiple sets
            if (isSingleCardio) {
              final pc = ex.singleCardioSession;
              final isDone = ex.setsState.isNotEmpty && ex.setsState[0];
              return PremiumCardioSessionView(
                key: _getOrCreateKey(exIdx, 0),
                setIndex: 0,
                isDone: isDone,
                initialDistance: pc?.distanceKm,
                initialMinutes: pc != null ? pc.durationSeconds ~/ 60 : null,
                goalMinutes: ex.reps > 0 ? ex.reps : null,
                workoutDurationNotifier: _workoutDurationNotifier,
                onChanged: (dist, durMinutes, done) {
                  widget.provider.completeSet(
                    exIdx,
                    0,
                    done,
                    distance: dist,
                    duration: durMinutes * 60,
                  );
                  if (done) {
                    HapticFeedback.heavyImpact();
                    final nextEx =
                        widget.provider.state?.activeWorkout?.currentExerciseIndex ??
                            exIdx;
                    if (nextEx == exIdx) _scrollToNextSet(exIdx);
                  }
                },
              );
            }

            // Traditional sets or cardio with sets (HIIT)
            final activeSetIdx = ex.setsState.indexOf(false);
            final wp = widget.provider.workoutProvider;
            final supersetGroup =
                widget.activeWorkout.executionType ==
                        RoutineExecutionType.circuit
                    ? <int>[exIdx]
                    : (wp?.getSupersetGroupIndices(exIdx) ?? <int>[exIdx]);
            final isInSuperset = supersetGroup.length > 1;
            final isExerciseFocusedInGroup =
                !isInSuperset || exIdx == _currentExIdx;

            return ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: ex.sets,
              itemBuilder: (context, setIdx) {
                final isDone = ex.setsState[setIdx];
                final isFailure = ex.failureReport[setIdx];
                final isActive =
                    isExerciseFocusedInGroup && (setIdx == activeSetIdx);

                if (isCardio) {
                  // RENDERIZAR SESSÃO DE CARDIO COM SETS (HIIT)
                  final pc = ex.performedCardios[setIdx];
                  return PremiumCardioSessionView(
                    key: _getOrCreateKey(exIdx, setIdx),
                    setIndex: setIdx,
                    isDone: isDone,
                    initialDistance: pc?.distanceKm,
                    initialMinutes:
                        pc != null ? pc.durationSeconds ~/ 60 : null,
                    goalMinutes: ex.reps > 0 ? ex.reps : null,
                    workoutDurationNotifier: _workoutDurationNotifier,
                    onChanged: (dist, durMinutes, done) {
                      widget.provider.completeSet(
                        exIdx,
                        setIdx,
                        done,
                        distance: dist,
                        duration: durMinutes * 60,
                      );
                      if (done) {
                        HapticFeedback.heavyImpact();
                        final nextEx = widget.provider.state?.activeWorkout
                                ?.currentExerciseIndex ??
                            exIdx;
                        if (nextEx == exIdx) _scrollToNextSet(exIdx);
                      }
                    },
                  );
                } else {
                  final ghostSet = widget.provider.workoutProvider?.getLastPerformance(ex.name);
                  String? smartDoneLabel;
                  if (isActive && isInSuperset && wp != null) {
                    final preview = wp.getSupersetStepPreview(exIdx, setIdx);
                    final isCurrentWarmup = ex.setTypes != null &&
                        setIdx < ex.setTypes!.length &&
                        ex.setTypes![setIdx].toUpperCase() == 'W';
                    if (preview.partnerIdx != -1) {
                      final pName = widget
                          .activeWorkout.exercises[preview.partnerIdx].name
                          .toUpperCase();
                      smartDoneLabel =
                          isCurrentWarmup ? "AQUEC. → $pName" : "IR P/ $pName";
                    } else if (preview.allGroupDone) {
                      smartDoneLabel = "CONCLUIR BI-SET";
                    } else if (preview.groupNoRest &&
                        preview.nextRoundExIdx != -1) {
                      final nextName = widget
                          .activeWorkout.exercises[preview.nextRoundExIdx].name
                          .toUpperCase();
                      smartDoneLabel = "VOLTAR P/ $nextName";
                    } else {
                      smartDoneLabel = isCurrentWarmup
                          ? "CONCLUIR AQUEC."
                          : "CONCLUIR RODADA";
                    }
                  }
                  final int firstWorkingIdx = ex.setTypes != null
                      ? ex.setTypes!.indexWhere((t) => t.toUpperCase() != 'W')
                      : 0;
                  final double? progressionStep =
                      (isActive && setIdx == (firstWorkingIdx < 0 ? 0 : firstWorkingIdx))
                          ? widget.provider.getProgressionSuggestion(ex)
                          : null;

                  final card = PremiumStrengthSetCard(
                    key: _getOrCreateKey(exIdx, setIdx),
                    setIndex: setIdx,
                    ex: ex,
                    ghostSet: ghostSet,
                    personalRecord:
                        widget.provider.getPersonalRecordForExercise(ex),
                    isDone: isDone,
                    isActive: isActive,
                    isFailure: isFailure,
                    accentColor: accentColor,
                    customDoneLabel: smartDoneLabel,
                    progressionStep: progressionStep,
                    onEditTap: () async {
                      final currentWeight = ex.weightsPerSet != null && setIdx < ex.weightsPerSet!.length
                          ? ex.weightsPerSet![setIdx]
                          : ex.weight;
                      final currentReps = ex.repsPerSet != null && setIdx < ex.repsPerSet!.length
                          ? ex.repsPerSet![setIdx]
                          : ex.reps;
                      String? numpadGhostText;
                      if (ghostSet != null) {
                        final double gw = (ghostSet.weightsPerSet != null &&
                                ghostSet.weightsPerSet!.isNotEmpty)
                            ? ghostSet.weightsPerSet![setIdx.clamp(
                                0, ghostSet.weightsPerSet!.length - 1)]
                            : ghostSet.weight;
                        final int gr = (ghostSet.repsPerSet != null &&
                                ghostSet.repsPerSet!.isNotEmpty)
                            ? ghostSet.repsPerSet![setIdx.clamp(
                                0, ghostSet.repsPerSet!.length - 1)]
                            : ghostSet.reps;
                        final gwStr =
                            gw.toStringAsFixed(1).replaceAll('.0', '');
                        if (ex.measurementType == MeasurementType.time) {
                          numpadGhostText = gr > 0 ? "Último: ${gr}s" : null;
                        } else if (gw > 0 && gr > 0) {
                          numpadGhostText = "Último: $gwStr kg × $gr reps";
                        } else if (gr > 0) {
                          numpadGhostText = "Último: $gr reps";
                        }
                      }
                      final result = await WorkoutNumpadSheet.show(
                        context,
                        initialWeight: currentWeight,
                        initialReps: currentReps,
                        isTime: ex.measurementType == MeasurementType.time,
                        title: "Editar Série ${setIdx + 1}",
                        ghostText: numpadGhostText,
                        initialEditingWeight: true,
                      );
                      if (result != null) {
                        widget.provider.updateExerciseSetWeightReps(
                            exIdx, setIdx, result['weight'], result['reps']);
                      }
                    },
                    onEditWeightTap: () async {
                      final currentWeight = ex.weightsPerSet != null && setIdx < ex.weightsPerSet!.length
                          ? ex.weightsPerSet![setIdx]
                          : ex.weight;
                      final currentReps = ex.repsPerSet != null && setIdx < ex.repsPerSet!.length
                          ? ex.repsPerSet![setIdx]
                          : ex.reps;
                      String? numpadGhostText;
                      if (ghostSet != null) {
                        final double gw = (ghostSet.weightsPerSet != null &&
                                ghostSet.weightsPerSet!.isNotEmpty)
                            ? ghostSet.weightsPerSet![setIdx.clamp(
                                0, ghostSet.weightsPerSet!.length - 1)]
                            : ghostSet.weight;
                        final int gr = (ghostSet.repsPerSet != null &&
                                ghostSet.repsPerSet!.isNotEmpty)
                            ? ghostSet.repsPerSet![setIdx.clamp(
                                0, ghostSet.repsPerSet!.length - 1)]
                            : ghostSet.reps;
                        final gwStr =
                            gw.toStringAsFixed(1).replaceAll('.0', '');
                        if (ex.measurementType == MeasurementType.time) {
                          numpadGhostText = gr > 0 ? "Último: ${gr}s" : null;
                        } else if (gw > 0 && gr > 0) {
                          numpadGhostText = "Último: $gwStr kg × $gr reps";
                        } else if (gr > 0) {
                          numpadGhostText = "Último: $gr reps";
                        }
                      }
                      final result = await WorkoutNumpadSheet.show(
                        context,
                        initialWeight: currentWeight,
                        initialReps: currentReps,
                        isTime: ex.measurementType == MeasurementType.time,
                        title: "Editar Série ${setIdx + 1}",
                        ghostText: numpadGhostText,
                        initialEditingWeight: true,
                      );
                      if (result != null) {
                        widget.provider.updateExerciseSetWeightReps(
                            exIdx, setIdx, result['weight'], result['reps']);
                      }
                    },
                    onEditRepsTap: () async {
                      final currentWeight = ex.weightsPerSet != null && setIdx < ex.weightsPerSet!.length
                          ? ex.weightsPerSet![setIdx]
                          : ex.weight;
                      final currentReps = ex.repsPerSet != null && setIdx < ex.repsPerSet!.length
                          ? ex.repsPerSet![setIdx]
                          : ex.reps;
                      String? numpadGhostText;
                      if (ghostSet != null) {
                        final double gw = (ghostSet.weightsPerSet != null &&
                                ghostSet.weightsPerSet!.isNotEmpty)
                            ? ghostSet.weightsPerSet![setIdx.clamp(
                                0, ghostSet.weightsPerSet!.length - 1)]
                            : ghostSet.weight;
                        final int gr = (ghostSet.repsPerSet != null &&
                                ghostSet.repsPerSet!.isNotEmpty)
                            ? ghostSet.repsPerSet![setIdx.clamp(
                                0, ghostSet.repsPerSet!.length - 1)]
                            : ghostSet.reps;
                        final gwStr =
                            gw.toStringAsFixed(1).replaceAll('.0', '');
                        if (ex.measurementType == MeasurementType.time) {
                          numpadGhostText = gr > 0 ? "Último: ${gr}s" : null;
                        } else if (gw > 0 && gr > 0) {
                          numpadGhostText = "Último: $gwStr kg × $gr reps";
                        } else if (gr > 0) {
                          numpadGhostText = "Último: $gr reps";
                        }
                      }
                      final result = await WorkoutNumpadSheet.show(
                        context,
                        initialWeight: currentWeight,
                        initialReps: currentReps,
                        isTime: ex.measurementType == MeasurementType.time,
                        title: "Editar Série ${setIdx + 1}",
                        ghostText: numpadGhostText,
                        initialEditingWeight: false,
                      );
                      if (result != null) {
                        widget.provider.updateExerciseSetWeightReps(
                            exIdx, setIdx, result['weight'], result['reps']);
                      }
                    },
                    onSaveValues: (w, r) {
                      widget.provider
                          .updateExerciseSetWeightReps(exIdx, setIdx, w, r);
                    },
                    onTypeChanged: (newType) {
                      widget.provider.updateExerciseSetType(exIdx, setIdx, newType);
                    },
                    onRirChanged: (newRir) {
                      widget.provider.updateExerciseRir(exIdx, setIdx, newRir);
                    },
                    onFailureTap: () {
                      widget.provider.completeSet(
                        exIdx,
                        setIdx,
                        isDone,
                        isFailure: !isFailure,
                        failureRep: !isFailure ? ex.failureReps[setIdx] : null,
                      );
                      if (!isFailure) {
                        HapticFeedback.heavyImpact();
                        _showFailureRepDialog(
                            context, exIdx, setIdx, ex.failureReps[setIdx]);
                        final nextEx = widget.provider.state?.activeWorkout
                                ?.currentExerciseIndex ??
                            exIdx;
                        if (nextEx == exIdx) _scrollToNextSet(exIdx);
                      }
                    },
                    onDoneTap: () {
                      if (isDone) {
                        widget.provider.completeSet(
                          exIdx,
                          setIdx,
                          false,
                          isFailure: isFailure,
                          failureRep: isFailure ? ex.failureReps[setIdx] : null,
                        );
                      } else {
                        widget.provider.completeSet(
                          exIdx,
                          setIdx,
                          true,
                          isFailure: isFailure,
                          failureRep: isFailure ? ex.failureReps[setIdx] : null,
                        );
                        HapticFeedback.heavyImpact();
                        final nextEx = widget.provider.state?.activeWorkout
                                ?.currentExerciseIndex ??
                            exIdx;
                        if (nextEx == exIdx) _scrollToNextSet(exIdx);
                      }
                    },
                  );
                  return card;
                }
              },
            );
          }),
        ],
      ),
    );
  }

  void _showExerciseOptionsBottomSheet(BuildContext context,
      TrackerProvider provider, ActiveExercise ex, int exIdx, Color accentColor) {
    showModalBottomSheet(
      context: context,
      backgroundColor: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : const Color(0xFFC7C7CC)),
                    borderRadius: BorderRadius.circular(2)),
              ),
              ListTile(
                leading: Icon(Icons.edit_note, color: accentColor),
                title: Text("Anotações do Exercício",
                    style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontWeight: FontWeight.bold)),
                subtitle: Text("Salvo globalmente para este exercício",
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showExerciseNotesDialog(context, provider, ex);
                },
              ),
              ListTile(
                leading: const Icon(Icons.swap_horiz_rounded, color: Colors.purpleAccent),
                title: Text("Trocar Exercício",
                    style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                        fontWeight: FontWeight.bold)),
                subtitle: Text("Substituir por outro de ${ex.muscle} só neste treino",
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  final isDarkModal = Theme.of(context).brightness == Brightness.dark;
                  final library = provider.state?.library ?? [];
                  final sameMuscle = library
                      .where((l) => l.muscle.toLowerCase() == ex.muscle.toLowerCase() && l.id != ex.id)
                      .toList()
                    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
                  final options = sameMuscle.isNotEmpty
                      ? sameMuscle
                      : library.where((l) => l.id != ex.id).toList();
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: isDarkModal ? const Color(0xFF1C1C1E) : Colors.white,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                    ),
                    builder: (swapCtx) => DraggableScrollableSheet(
                      initialChildSize: 0.6,
                      maxChildSize: 0.85,
                      minChildSize: 0.35,
                      expand: false,
                      builder: (_, scrollCtrl) => Column(
                        children: [
                          Container(
                            margin: const EdgeInsets.symmetric(vertical: 10),
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: (isDarkModal ? Colors.white : Colors.black).withOpacity(0.18),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                            child: Row(
                              children: [
                                const Icon(Icons.swap_horiz_rounded, color: Colors.purpleAccent, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    "Trocar ${ex.name} (${ex.muscle})",
                                    style: TextStyle(
                                      color: isDarkModal ? Colors.white : const Color(0xFF1C1C1E),
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: ListView.builder(
                              controller: scrollCtrl,
                              itemCount: options.length,
                              itemBuilder: (_, idx) {
                                final alt = options[idx];
                                return ListTile(
                                  leading: CircleAvatar(
                                    radius: 16,
                                    backgroundColor: accentColor.withOpacity(0.14),
                                    child: Icon(Icons.fitness_center_rounded, color: accentColor, size: 15),
                                  ),
                                  title: Text(
                                    alt.name,
                                    style: TextStyle(
                                      color: isDarkModal ? Colors.white : const Color(0xFF1C1C1E),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  subtitle: Text(
                                    alt.executionType != null && alt.executionType!.isNotEmpty
                                        ? "${alt.muscle} • ${alt.executionType}"
                                        : alt.muscle,
                                    style: TextStyle(
                                      color: isDarkModal ? Colors.white54 : const Color(0xFF6E6E73),
                                      fontSize: 11,
                                    ),
                                  ),
                                  onTap: () {
                                    HapticFeedback.mediumImpact();
                                    provider.swapActiveExercise(exIdx, alt);
                                    Navigator.pop(swapCtx);
                                  },
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              if (provider.workoutProvider
                      ?.findActiveExerciseSourceRoutine(exIdx) !=
                  null)
                ListTile(
                  leading: Icon(Icons.bookmark_added,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E))),
                  title: Text("Aplicar à Rotina",
                      style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                          fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      "Salva peso/reps/séries atuais na rotina de origem",
                      style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 12)),
                  onTap: () {
                    Navigator.pop(ctx);
                    final ok = provider.workoutProvider
                            ?.applyActiveExerciseToRoutine(exIdx) ??
                        false;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(ok
                            ? 'Rotina atualizada com os valores atuais!'
                            : 'Não foi possível aplicar à rotina.'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ListTile(
                leading: Icon(Icons.swap_horiz, color: accentColor),
                title: Text("Substituir Exercício",
                    style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontWeight: FontWeight.bold)),
                subtitle: Text("Trocar por outro exercício similar",
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (ctx) => ExerciseSelectionSheet(
                      library: provider.state?.library ?? [],
                      accentColor: accentColor,
                      onSave: (selected) {
                        if (selected.isNotEmpty) {
                          provider.workoutProvider?.replaceActiveExercise(ex.id, selected.first);
                        }
                      },
                    ),
                  );
                },
              ),
              if (!ex.isCardio && ex.sets > 0) ...[
                Builder(builder: (context) {
                  final activeIdx = ex.setsState.indexOf(false);
                  final setIdx = activeIdx >= 0 ? activeIdx : ex.sets - 1;
                  final isFailure = ex.failureReport[setIdx];
                  return Column(
                    children: [
                      ListTile(
                        leading: Icon(
                          Icons.whatshot,
                          color: isFailure ? Colors.redAccent : accentColor,
                        ),
                        title: Text(
                          isFailure ? "Remover Falha" : "Marcar Falha",
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text("Série ${setIdx + 1} de ${ex.sets}",
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 12)),
                        onTap: () {
                          Navigator.pop(ctx);
                          HapticFeedback.heavyImpact();
                          widget.provider.completeSet(
                            exIdx,
                            setIdx,
                            ex.setsState[setIdx],
                            isFailure: !isFailure,
                            failureRep: !isFailure
                                ? ex.failureReps[setIdx]
                                : null,
                          );
                          if (!isFailure) {
                            _showFailureRepDialog(context, exIdx, setIdx,
                                ex.failureReps[setIdx]);
                            _scrollToNextSet(exIdx);
                          }
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.arrow_downward,
                            color: Colors.purpleAccent),
                        title: Text("Adicionar Drop-set",
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                                fontWeight: FontWeight.bold)),
                        subtitle: Text(
                            "Insere uma série com -20% do peso após a série atual",
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 12)),
                        onTap: () {
                          Navigator.pop(ctx);
                          HapticFeedback.heavyImpact();
                          final w = ex.weightsPerSet != null &&
                                  setIdx < ex.weightsPerSet!.length
                              ? ex.weightsPerSet![setIdx]
                              : ex.weight;
                          final dropWeight = (w * 0.8).roundToDouble();
                          final r = ex.repsPerSet != null &&
                                  setIdx < ex.repsPerSet!.length
                              ? ex.repsPerSet![setIdx]
                              : ex.reps;
                          provider.workoutProvider?.addDropSet(
                              exIdx, setIdx, dropWeight, r);
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Drop-set adicionado!'),
                                  duration: Duration(seconds: 1)));
                        },
                      ),
                    ],
                  );
                }),
              ],
              ListTile(
                leading:
                    Icon(Icons.calculate_outlined, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E))),
                title: Text("Calculadora de Anilhas",
                    style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  showDialog(
                    context: context,
                    builder: (_) =>
                        PlateCalculatorDialog(accentColor: accentColor),
                  );
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  void _showExerciseNotesDialog(
      BuildContext context, TrackerProvider provider, ActiveExercise ex) {
    final initialNote = provider.state?.exerciseNotes[ex.id] ?? "";
    showDialog(
      context: context,
      builder: (ctx) => SpeechNotesDialog(
        exerciseName: ex.name,
        initialNote: initialNote,
        onSave: (note) {
          provider.updateExerciseNote(ex.id, note);
        },
      ),
    );
  }



  void _showFailureRepDialog(
      BuildContext context, int exIdx, int setIdx, int? currentRep) {
    final controller =
        TextEditingController(text: currentRep?.toString() ?? "");
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08)),
        ),
        title: Text("Repetição de Falha",
            style: TextStyle(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white
                    : const Color(0xFF1C1C1E),
                fontSize: 15,
                fontWeight: FontWeight.bold)),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E))),
          decoration: InputDecoration(
            filled: true,
            fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
            hintText: "Digite a repetição (ex: 8)",
            hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : const Color(0xFFC7C7CC))),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child:
                Text("Cancelar", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)))),
          ),
          TextButton(
            onPressed: () {
              final rep = int.tryParse(controller.text.trim());
              final provider =
                  Provider.of<TrackerProvider>(context, listen: false);
              final active = provider.state!.activeWorkout!;
              final ex = active.exercises[exIdx];
              provider.completeSet(
                exIdx,
                setIdx,
                ex.setsState[setIdx],
                isFailure: true,
                failureRep: rep,
              );
              Navigator.pop(dialogCtx);
            },
            child: const Text("Salvar",
                style: TextStyle(
                    color: Colors.blueAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // A sincronização de timers de descanso e do índice de exercício ativo
  void _showReorderExercisesSheet(BuildContext context) {
    final workoutProvider = Provider.of<WorkoutProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      backgroundColor: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setStateSheet) {
            final workout = workoutProvider.activeWorkout;
            if (workout == null) return const SizedBox.shrink();
            final exercises = List<ActiveExercise>.from(workout.exercises);

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    "Reordenar Exercícios",
                    style: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    itemCount: exercises.length,
                    onReorder: (oldIndex, newIndex) {
                      setStateSheet(() {
                        if (newIndex > oldIndex) {
                          newIndex -= 1;
                        }
                        final item = exercises.removeAt(oldIndex);
                        exercises.insert(newIndex, item);
                      });
                      workoutProvider.reorderActiveExercises(exercises);
                    },
                    itemBuilder: (ctx, idx) {
                      final ex = exercises[idx];
                      return ListTile(
                        key: ValueKey(ex.id),
                        leading: Icon(Icons.drag_handle, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73))),
                        title: Text(ex.name, style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)))),
                        subtitle: Text("${ex.sets} séries", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 12)),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ThemeUtils.getColor(widget.provider.currentProfile.colorAccent),
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => Navigator.pop(sheetCtx),
                    child: const Text("Pronto", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }


  void _confirmDiscardWorkout(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        child: GlassCard(
          useBlur: true,
          borderColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
          borderRadius: 20,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "Descartar Treino?",
                style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                    fontWeight: FontWeight.w800,
                    fontSize: 16),
              ),
              const SizedBox(height: 12),
              Text(
                "Tem certeza que deseja cancelar e descartar este treino em andamento? O progresso de hoje será perdido.",
                style:
                    TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    child: Text("Cancelar",
                        style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)),
                            fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      widget.provider.discardActiveWorkout();
                      Navigator.pop(dialogCtx);
                    },
                    child: const Text("Descartar",
                        style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _scrollToNextSet(int exIdx, {bool fromUserSwipe = false}) {
    final active = widget.provider.state?.activeWorkout;
    if (active == null || exIdx < 0 || exIdx >= active.exercises.length) return;

    final groups = _exerciseGroups;
    final groupIdx = _groupIndexForExercise(exIdx);
    final group =
        (groupIdx >= 0 && groupIdx < groups.length) ? groups[groupIdx] : [exIdx];

    final ex = active.exercises[exIdx];
    final allCompleted = ex.setsState.every((isDone) => isDone);

    if (allCompleted) {
      if (fromUserSwipe) return;
      // Em um Bi-set, só avança de página quando TODOS os exercícios do grupo concluírem.
      final pendingInGroup = group.firstWhere(
        (i) => active.exercises[i].setsState.contains(false),
        orElse: () => -1,
      );
      if (pendingInGroup != -1 && pendingInGroup != exIdx) {
        _scrollToNextSet(pendingInGroup);
        return;
      }
      _scrollToNextExerciseAfterRpe(exIdx);
      return;
    }

    if (fromUserSwipe) return;

    // Find next unfinished set index
    final nextSetIdx = ex.setsState.indexOf(false);
    if (nextSetIdx != -1) {
      final isFirstInGroup = group.isNotEmpty && group.first == exIdx;

      if (nextSetIdx == 0 && isFirstInGroup) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final sc = _scrollControllers[groupIdx];
          if (sc != null && sc.hasClients) {
            sc.animateTo(
              0.0,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
            );
          }
        });
        return;
      }

      // Quando é a 1ª série do 2º+ exercício do Bi-set, foca no card do exercício
      // para manter o nome do exercício parceiro visível acima da série.
      final targetKey = (nextSetIdx == 0 && !isFirstInGroup)
          ? (_exerciseCardKeys[exIdx] ?? _setCardKeys['${exIdx}_$nextSetIdx'])
          : _setCardKeys['${exIdx}_$nextSetIdx'];
      final targetAlignment = (nextSetIdx == 0 && !isFirstInGroup) ? 0.04 : 0.25;

      if (targetKey != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final context = targetKey.currentContext;
          if (context != null) {
            Scrollable.ensureVisible(
              context,
              alignment: targetAlignment,
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
            );
          }
        });
      }
    }
  }

  void _scrollToNextExerciseAfterRpe(int exIdx) {
    final active = widget.provider.state?.activeWorkout;
    if (active == null) return;
    final groups = _exerciseGroups;
    final currentGroupIdx = _groupIndexForExercise(exIdx);
    if (currentGroupIdx < groups.length - 1) {
      if (_pageController.hasClients) {
        _pageController.animateToPage(
          currentGroupIdx + 1,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOut,
        );
      }
    } else {
      // Last group completed - scroll smoothly to the finish workout button
      final sc = _scrollControllers[currentGroupIdx];
      if (sc != null && sc.hasClients) {
        sc.animateTo(
          sc.position.maxScrollExtent,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOut,
        );
      }
    }
  }

  void _finishWorkoutDirectly(BuildContext context) {
    final workoutProv = widget.provider.workoutProvider;
    final active = workoutProv?.activeWorkout;
    if (active == null) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final mutedColor = isDark ? Colors.white60 : const Color(0xFF6E6E73);
    final accentColor = ThemeUtils.getAdaptiveColor(
      widget.provider.currentProfile.colorAccent,
      isDark: isDark,
    );
    final ctaTextColor =
        accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white;

    int completedSets = 0;
    int totalSets = 0;
    double sessionVolume = 0;
    final List<String> prExerciseNames = [];

    for (final ex in active.exercises) {
      totalSets += ex.setsState.length;
      final doneCount = ex.setsState.where((s) => s).length;
      completedSets += doneCount;
      if (doneCount == 0 || ex.isCardio) continue;

      final lastPerf = workoutProv?.getLastPerformance(ex.name);
      final existingPr = workoutProv?.prs[ex.name];
      double bestW = -1;
      int bestR = 0;
      if (existingPr != null && existingPr.weight > 0) {
        bestW = existingPr.weight;
        bestR = existingPr.reps;
      } else if (lastPerf != null && lastPerf.weight > 0) {
        bestW = lastPerf.weight;
        bestR = lastPerf.reps;
      }

      bool beatPr = false;
      for (int i = 0; i < ex.setsState.length; i++) {
        if (!ex.setsState[i]) continue;
        final setType = (ex.setTypes != null && i < ex.setTypes!.length)
            ? ex.setTypes![i].toUpperCase()
            : 'N';
        if (setType == 'W') continue;

        final double w =
            (ex.weightsPerSet != null && i < ex.weightsPerSet!.length)
                ? ex.weightsPerSet![i]
                : ex.weight;
        final int plannedR =
            (ex.repsPerSet != null && i < ex.repsPerSet!.length)
                ? ex.repsPerSet![i]
                : ex.reps;
        final bool isFail =
            i < ex.failureReport.length && ex.failureReport[i];
        final int? failRepsVal =
            i < ex.failureReps.length ? ex.failureReps[i] : null;
        final int actualR =
            (isFail && failRepsVal != null && failRepsVal > 0)
                ? failRepsVal
                : plannedR;

        sessionVolume += w * actualR;
        if (ex.measurementType != MeasurementType.time &&
            bestW > 0 &&
            isStrengthSetBetter(
              weight: w,
              reps: actualR,
              bestWeight: bestW,
              bestReps: bestR,
            )) {
          beatPr = true;
        }
      }
      if (beatPr) prExerciseNames.add(ex.name);
    }

    // Proteção contra finalização acidental com 0 séries concluídas
    if (completedSets == 0) {
      showDialog<void>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            "Nenhuma série concluída",
            style: TextStyle(
                color: textColor, fontWeight: FontWeight.w800, fontSize: 17),
          ),
          content: Text(
            "Você ainda não marcou nenhuma série neste treino. Deseja continuar treinando ou descartar?",
            style: TextStyle(color: mutedColor, fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogCtx);
                _confirmDiscardWorkout(context);
              },
              child: const Text("Descartar",
                  style: TextStyle(
                      color: Colors.redAccent, fontWeight: FontWeight.w700)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogCtx),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                foregroundColor: ctaTextColor,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: const Text("Continuar Treino",
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ).then((_) {
        if (mounted) _autoFinishDialogShowing = false;
      });
      return;
    }

    // Comparativo com o último treino de mesmo nome (usa volume real por série)
    double? prevSameVolume;
    for (final log in (workoutProv?.history ?? const <WorkoutLog>[])) {
      if (log.isRestDayLog) continue;
      if (log.name.trim().toLowerCase() == active.name.trim().toLowerCase()) {
        if (log.totalWeight > 0) {
          prevSameVolume = log.totalWeight;
          break;
        }
        double vol = 0;
        for (final ex in log.exercises) {
          final isCardioEx = ex.muscle.toLowerCase().contains('cardio') ||
              (ex.performedCardios?.isNotEmpty ?? false);
          if (isCardioEx || ex.completedSets <= 0) continue;

          if (ex.weightsPerSet != null && ex.weightsPerSet!.isNotEmpty) {
            for (int i = 0; i < ex.weightsPerSet!.length; i++) {
              final setType = (ex.setTypes != null && i < ex.setTypes!.length)
                  ? ex.setTypes![i].toUpperCase()
                  : 'N';
              if (setType == 'W') continue;
              final w = ex.weightsPerSet![i];
              final int plannedR =
                  (ex.repsPerSet != null && i < ex.repsPerSet!.length)
                      ? ex.repsPerSet![i]
                      : ex.reps;
              final bool isFail = ex.failureReport != null &&
                  i < ex.failureReport!.length &&
                  ex.failureReport![i];
              final int? failRepsVal = (ex.failureReps != null &&
                      i < ex.failureReps!.length)
                  ? ex.failureReps![i]
                  : null;
              final int actualR =
                  (isFail && failRepsVal != null && failRepsVal > 0)
                      ? failRepsVal
                      : plannedR;
              if (w > 0 && actualR > 0) {
                vol += w * actualR;
              }
            }
          } else {
            vol += ex.weight * ex.reps * ex.completedSets;
          }
        }
        if (vol > 0) {
          prevSameVolume = vol;
          break;
        }
      }
    }
    final int? volumeDeltaPct = (prevSameVolume != null && prevSameVolume > 0)
        ? (((sessionVolume - prevSameVolume) / prevSameVolume) * 100).round()
        : null;

    final modifiedIndices =
        workoutProv?.getModifiedRoutineExerciseIndices() ?? const <int>[];
    final modifiedExercises = modifiedIndices
        .where((i) => i >= 0 && i < active.exercises.length)
        .map((i) => active.exercises[i])
        .toList();

    bool updateRoutineGoals = modifiedExercises.isNotEmpty;
    final notesController = TextEditingController();
    final pendingSets = totalSets - completedSets;
    final durationLabel = _formatDuration(_workoutDurationNotifier.value);
    final volLabel = sessionVolume >= 1000
        ? "${(sessionVolume / 1000).toStringAsFixed(1)}t"
        : "${sessionVolume.toStringAsFixed(0)} kg";

    showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.transparent,
          child: GlassCard(
            useBlur: true,
            borderColor: (isDark ? Colors.white : Colors.black).withOpacity(0.1),
            borderRadius: 24,
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: accentColor.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(Icons.emoji_events_rounded,
                            color: accentColor, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Resumo do Treino",
                              style: TextStyle(
                                color: textColor,
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                              ),
                            ),
                            Text(
                              active.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: mutedColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // KPIs rápidos
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: (isDark ? Colors.white : Colors.black)
                                .withOpacity(0.04),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Text("Tempo",
                                  style: TextStyle(
                                      color: mutedColor,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 3),
                              Text(durationLabel,
                                  style: TextStyle(
                                      color: textColor,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: (isDark ? Colors.white : Colors.black)
                                .withOpacity(0.04),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Text("Séries",
                                  style: TextStyle(
                                      color: mutedColor,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 3),
                              Text("$completedSets/$totalSets",
                                  style: TextStyle(
                                      color: textColor,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: (isDark ? Colors.white : Colors.black)
                                .withOpacity(0.04),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Text("Volume",
                                  style: TextStyle(
                                      color: mutedColor,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 3),
                              Text(volLabel,
                                  style: TextStyle(
                                      color: textColor,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900)),
                              if (volumeDeltaPct != null)
                                Text(
                                  "${volumeDeltaPct > 0 ? '+' : ''}$volumeDeltaPct% vs ant.",
                                  style: TextStyle(
                                    color: volumeDeltaPct >= 0
                                        ? (isDark
                                            ? Colors.greenAccent
                                            : const Color(0xFF1E8E3E))
                                        : Colors.redAccent,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  if (pendingSets > 0) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(10),
                        border:
                            Border.all(color: Colors.amber.withOpacity(0.4)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded,
                              size: 16,
                              color: isDark
                                  ? Colors.amberAccent
                                  : const Color(0xFFB45309)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Ainda restam $pendingSets série${pendingSets > 1 ? 's' : ''} não marcada${pendingSets > 1 ? 's' : ''}.",
                              style: TextStyle(
                                color: isDark
                                    ? Colors.amberAccent
                                    : const Color(0xFFB45309),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (prExerciseNames.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: Colors.amber.withOpacity(0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "🏆 ${prExerciseNames.length} NOVO${prExerciseNames.length > 1 ? 'S' : ''} RECORDE${prExerciseNames.length > 1 ? 'S' : ''} (PR)",
                            style: TextStyle(
                              color: isDark
                                  ? Colors.amberAccent
                                  : const Color(0xFFB45309),
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            prExerciseNames.join(" • "),
                            style: TextStyle(
                              color: textColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (modifiedExercises.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.white : Colors.black)
                            .withOpacity(0.04),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Atualizar metas da rotina base",
                                  style: TextStyle(
                                      color: textColor,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  "${modifiedExercises.length} exercício(s) alterado(s) hoje",
                                  style: TextStyle(
                                      color: mutedColor, fontSize: 10),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: updateRoutineGoals,
                            activeColor: accentColor,
                            onChanged: (v) =>
                                setDialogState(() => updateRoutineGoals = v),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 12),
                  TextField(
                    controller: notesController,
                    maxLines: 2,
                    minLines: 1,
                    textInputAction: TextInputAction.done,
                    style: TextStyle(color: textColor, fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: "Anotação rápida do treino (opcional)...",
                      hintStyle: TextStyle(
                        color: mutedColor.withOpacity(0.8),
                        fontSize: 12,
                      ),
                      prefixIcon: Icon(
                        Icons.edit_note_rounded,
                        size: 18,
                        color: mutedColor,
                      ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      filled: true,
                      fillColor: (isDark ? Colors.white : Colors.black)
                          .withOpacity(0.04),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.1),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.1),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: accentColor, width: 1.2),
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(dialogCtx, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: mutedColor,
                            side: BorderSide(
                                color: (isDark ? Colors.white : Colors.black)
                                    .withOpacity(0.16)),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          child: const Text(
                            "Voltar",
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: () {
                            if (updateRoutineGoals &&
                                modifiedExercises.isNotEmpty) {
                              workoutProv?.applyAllModifiedExercisesToRoutine();
                            }
                            final workoutNotes = notesController.text.trim();
                            final rootNav =
                                Navigator.of(context, rootNavigator: true);
                            Navigator.pop(dialogCtx, true);
                            final newlyUnlocked =
                                widget.provider.finishWorkout(
                              _workoutDurationNotifier.value,
                              8,
                              workoutNotes,
                            );
                            if (newlyUnlocked.isNotEmpty) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (rootNav.mounted) {
                                  _showUnlockedBadgesDialog(
                                    rootNav.context,
                                    newlyUnlocked,
                                    accentColor,
                                  );
                                }
                              });
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentColor,
                            foregroundColor: ctaTextColor,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            elevation: 0,
                          ),
                          child: const Text(
                            "Concluir Treino",
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ).then((result) {
      if ((result == null || result == false) && mounted) {
        _autoFinishDialogShowing = false;
      }
    }).whenComplete(() => notesController.dispose());
  }

  String _formatDuration(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    String twoDigits(int n) => n.toString().padLeft(2, '0');

    if (hours > 0) {
      return "${twoDigits(hours)}:${twoDigits(minutes)}:${twoDigits(seconds)}";
    }
    return "${twoDigits(minutes)}:${twoDigits(seconds)}";
  }


}

void _showUnlockedBadgesDialog(
  BuildContext context,
  List<String> badgeIds,
  Color accentColor,
) {
  final items = badgeIds
      .map(BadgesService.describeUnlockedId)
      .whereType<({String icon, String name, String description})>()
      .toList();
  if (items.isEmpty) return;

  final isDark = Theme.of(context).brightness == Brightness.dark;
  final textColor = isDark ? Colors.white : const Color(0xFF1C1C1E);
  final mutedColor = isDark ? Colors.white70 : const Color(0xFF6E6E73);
  final ctaTextColor =
      accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white;
  final isPlural = items.length > 1;

  showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogCtx) => Dialog(
      backgroundColor: Colors.transparent,
      child: GlassCard(
        useBlur: true,
        borderColor: accentColor.withOpacity(0.35),
        borderRadius: 24,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.16),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  isPlural ? "🎉" : items.first.icon,
                  style: const TextStyle(fontSize: 32),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              isPlural ? "Novas Conquistas!" : "Nova Conquista!",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textColor,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              isPlural
                  ? "Você desbloqueou ${items.length} conquistas neste treino:"
                  : "Você acabou de desbloquear uma nova medalha:",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: mutedColor,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: SingleChildScrollView(
                child: Column(
                  children: items.map((item) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.white : Colors.black)
                            .withOpacity(0.05),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: accentColor.withOpacity(0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(item.icon,
                              style: const TextStyle(fontSize: 22)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.description,
                                  style: TextStyle(
                                    color: mutedColor,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(dialogCtx);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              BadgesScreen(accentColor: accentColor),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textColor,
                      side: BorderSide(
                        color: (isDark ? Colors.white : Colors.black)
                            .withOpacity(0.18),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text(
                      "Ver Conquistas",
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: ctaTextColor,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text(
                      "Continuar",
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

