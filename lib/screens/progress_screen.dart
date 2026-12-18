import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/tracker_provider.dart';
import '../models/workout_log.dart';
import '../models/medidas.dart';
import '../widgets/measurements/measurement_guide_sheet.dart';
import '../widgets/measurements/measurement_evolution_chart.dart';
import '../widgets/measurements/measurement_form_sheet.dart';
import '../models/exercise.dart';
import '../widgets/glass_card.dart';
import '../widgets/profile_avatar.dart';
import 'package:table_calendar/table_calendar.dart';
import 'analytics_tab.dart';
import '../widgets/history_export_sheet.dart';


class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = context.select<TrackerProvider, Color>(
      (p) => ThemeUtils.getAdaptiveColor(
        p.currentProfile.colorAccent,
        isDark: isDark,
      ),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(58),
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withOpacity(0.06)
                : Colors.black.withOpacity(0.06),
            borderRadius: BorderRadius.circular(16),
          ),
          child: TabBar(
            controller: _tabController,
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.tab,
            indicator: BoxDecoration(
              color: isDark ? accentColor.withOpacity(0.22) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: isDark
                  ? Border.all(color: accentColor.withOpacity(0.45))
                  : null,
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            labelColor: isDark ? accentColor : const Color(0xFF1C1C1E),
            unselectedLabelColor:
                isDark ? Colors.white54 : const Color(0xFF6E6E73),
            labelStyle:
                const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            unselectedLabelStyle:
                const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            tabs: const [
              Tab(height: 36, text: "Histórico"),
              Tab(height: 36, text: "Estatísticas"),
              Tab(height: 36, text: "Medidas"),
            ],
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          HistoryTab(accentColor: accentColor),
          AnalyticsTab(accentColor: accentColor),
          MedidasTab(accentColor: accentColor),
        ],
      ),
    );
  }
}

// ==========================================
// 1. DIÁRIO (HISTORY) TAB
// ==========================================
class HistoryTab extends StatefulWidget {
  final Color accentColor;
  const HistoryTab({super.key, required this.accentColor});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class MonthGroup {
  final String key;
  final String name;
  final List<WorkoutLog> logs;

  MonthGroup({required this.key, required this.name, required this.logs});
}

class DayGroup {
  final String dateKey;
  final DateTime date;
  final String title;
  final List<WorkoutLog> logs;

  DayGroup({
    required this.dateKey,
    required this.date,
    required this.title,
    required this.logs,
  });
}

class _HistoryTabState extends State<HistoryTab> {
  final Set<String> _expandedLogIds = {};
  final Set<String> _expandedMonths = {};
  bool _loadingHistory = false;
  bool _monthsInitialized = false;
  bool _isCalendarView = false;
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _normalizeSearch(String input) {
    const withDiacritics = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
    const withoutDiacritics = 'aaaaaeeeeiiiiooooouuuucn';
    var res = input.toLowerCase();
    for (int i = 0; i < withDiacritics.length; i++) {
      res = res.replaceAll(withDiacritics[i], withoutDiacritics[i]);
    }
    return res;
  }

  static const Map<int, String> _monthNames = {
    1: 'Janeiro',
    2: 'Fevereiro',
    3: 'Março',
    4: 'Abril',
    5: 'Maio',
    6: 'Junho',
    7: 'Julho',
    8: 'Agosto',
    9: 'Setembro',
    10: 'Outubro',
    11: 'Novembro',
    12: 'Dezembro',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadHistory();
    });
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loadingHistory = true;
    });
    final provider = Provider.of<TrackerProvider>(context, listen: false);
    await provider.loadWorkoutHistory();
    if (mounted) {
      setState(() {
        _loadingHistory = false;
      });
      _initializeExpandedMonths(provider.state?.history ?? []);
    }
  }

  void _initializeExpandedMonths(List<WorkoutLog> history) {
    if (_monthsInitialized || history.isEmpty) return;
    final sortedHistory = List<WorkoutLog>.from(history)
      ..sort((a, b) {
        final ad = DateTime.tryParse(a.date) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bd = DateTime.tryParse(b.date) ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bd.compareTo(ad);
      });
    if (sortedHistory.isNotEmpty) {
      final firstLog = sortedHistory.first;
      final date = DateTime.tryParse(firstLog.date)?.toLocal() ?? DateTime.now();
      final mostRecentKey = "${date.year}-${date.month.toString().padLeft(2, '0')}";
      _expandedMonths.add(mostRecentKey);
      _monthsInitialized = true;
    }
  }

  List<MonthGroup> _groupHistory(List<WorkoutLog> history) {
    final Map<String, List<WorkoutLog>> grouped = {};
    final sortedHistory = List<WorkoutLog>.from(history)
      ..sort((a, b) {
        final ad = DateTime.tryParse(a.date) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bd = DateTime.tryParse(b.date) ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bd.compareTo(ad);
      });

    for (final log in sortedHistory) {
      final date = DateTime.tryParse(log.date)?.toLocal() ?? DateTime.now();
      final key = "${date.year}-${date.month.toString().padLeft(2, '0')}";
      grouped.putIfAbsent(key, () => []).add(log);
    }

    final List<MonthGroup> groups = [];
    grouped.forEach((key, logs) {
      final parts = key.split('-');
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      final monthName = _monthNames[month] ?? '';
      groups.add(MonthGroup(
        key: key,
        name: "$monthName de $year",
        logs: logs,
      ));
    });

    // Sort chronologically descending
    groups.sort((a, b) => b.key.compareTo(a.key));
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<TrackerProvider>(context);
    final state = provider.state;

    if (state == null || _loadingHistory) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }

    final rawHistory = state.history;
    if (!_monthsInitialized && rawHistory.isNotEmpty) {
      _initializeExpandedMonths(rawHistory);
    }
    final normalizedQuery = _normalizeSearch(_searchQuery);
    final history = normalizedQuery.isEmpty
        ? rawHistory
        : rawHistory.where((log) {
            if (_normalizeSearch(log.name).contains(normalizedQuery)) {
              return true;
            }
            return log.exercises.any(
                (ex) => _normalizeSearch(ex.name).contains(normalizedQuery));
          }).toList();
    final monthGroups = _groupHistory(history);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fabIconColor = widget.accentColor.computeLuminance() > 0.5
        ? Colors.black
        : Colors.white;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 92.0),
        child: FloatingActionButton(
          onPressed: () {
            _openAddManualLogDialog(context, provider);
          },
          backgroundColor: widget.accentColor,
          mini: true,
          child: Icon(Icons.add_task, color: fabIconColor),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Seu Histórico",
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (rawHistory.isNotEmpty) ...[
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          HistoryExportSheet.show(
                            context,
                            history: rawHistory,
                            accentColor: widget.accentColor,
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: widget.accentColor.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: widget.accentColor.withOpacity(0.38),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.copy_all_rounded,
                                  size: 14, color: widget.accentColor),
                              const SizedBox(width: 5),
                              Text(
                                "Exportar",
                                style: TextStyle(
                                  color: widget.accentColor,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    IconButton(
                      icon: Icon(
                        _isCalendarView
                            ? Icons.view_list_rounded
                            : Icons.calendar_month_rounded,
                        color: widget.accentColor,
                      ),
                      onPressed: () {
                        setState(() {
                          _isCalendarView = !_isCalendarView;
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (rawHistory.isNotEmpty)
            Builder(builder: (context) {
              final now = DateTime.now();
              final currentMonthStart = DateTime(now.year, now.month, 1);
              final prevMonthDate = DateTime(now.year, now.month - 1, 1);
              final prevMonthLastDay = DateTime(now.year, now.month, 0).day;
              final cutoffDay =
                  now.day <= prevMonthLastDay ? now.day : prevMonthLastDay;

              final monthLogs = rawHistory.where((log) {
                if (log.isRestDayLog) return false;
                final dt = DateTime.tryParse(log.date)?.toLocal();
                return dt != null && dt.year == now.year && dt.month == now.month;
              }).toList();
              if (monthLogs.isEmpty) return const SizedBox.shrink();

              final bool hasPriorHistory = rawHistory.any((log) {
                if (log.isRestDayLog) return false;
                final dt = DateTime.tryParse(log.date)?.toLocal();
                return dt != null && dt.isBefore(currentMonthStart);
              });

              final prevPeriodLogs = rawHistory.where((log) {
                if (log.isRestDayLog) return false;
                final dt = DateTime.tryParse(log.date)?.toLocal();
                return dt != null &&
                    dt.year == prevMonthDate.year &&
                    dt.month == prevMonthDate.month &&
                    dt.day <= cutoffDay;
              }).toList();

              double sumVolume(List<WorkoutLog> logs) {
                double vol = 0;
                for (final log in logs) {
                  if (log.totalWeight > 0) {
                    vol += log.totalWeight;
                  } else {
                    for (final ex in log.exercises) {
                      if (ex.completedSets > 0 && ex.weight > 0 && ex.reps > 0) {
                        vol += ex.weight * ex.reps * ex.completedSets;
                      }
                    }
                  }
                }
                return vol;
              }

              int sumSeconds(List<WorkoutLog> logs) =>
                  logs.fold(0, (acc, log) => acc + log.duration);

              final double monthVolume = sumVolume(monthLogs);
              final int monthSeconds = sumSeconds(monthLogs);
              final double prevVolume = sumVolume(prevPeriodLogs);
              final int prevSeconds = sumSeconds(prevPeriodLogs);

              final int monthMinutes = monthSeconds ~/ 60;
              final int h = monthMinutes ~/ 60;
              final int m = monthMinutes % 60;
              final volLabel = monthVolume >= 1000
                  ? "${(monthVolume / 1000).toStringAsFixed(1)}t"
                  : "${monthVolume.toStringAsFixed(0)}kg";
              final hoursLabel = h > 0
                  ? (m > 0 ? "${h}h ${m}m" : "${h}h")
                  : "${monthMinutes}min";

              Widget buildDeltaBadge(String label, bool isPositive, bool isNeutral) {
                final Color c = isNeutral
                    ? (isDark ? Colors.white38 : const Color(0xFF8E8E93))
                    : (isPositive
                        ? const Color(0xFF34C759)
                        : const Color(0xFFFF9F0A));
                return Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: c,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                );
              }

              Widget? countDeltaWidget;
              Widget? volDeltaWidget;
              Widget? timeDeltaWidget;

              if (hasPriorHistory) {
                final countDelta = monthLogs.length - prevPeriodLogs.length;
                countDeltaWidget = buildDeltaBadge(
                  countDelta == 0
                      ? "= mês ant."
                      : "${countDelta > 0 ? '+' : ''}$countDelta",
                  countDelta >= 0,
                  countDelta == 0,
                );

                if (prevVolume > 0) {
                  final pct =
                      (((monthVolume - prevVolume) / prevVolume) * 100).round();
                  volDeltaWidget = buildDeltaBadge(
                    "${pct > 0 ? '+' : ''}$pct%",
                    pct >= 0,
                    pct == 0,
                  );
                } else if (monthVolume > 0) {
                  volDeltaWidget = buildDeltaBadge("+$volLabel", true, false);
                }

                if (prevSeconds > 0) {
                  final pct =
                      (((monthSeconds - prevSeconds) / prevSeconds) * 100)
                          .round();
                  timeDeltaWidget = buildDeltaBadge(
                    "${pct > 0 ? '+' : ''}$pct%",
                    pct >= 0,
                    pct == 0,
                  );
                } else if (monthSeconds > 0) {
                  timeDeltaWidget = buildDeltaBadge("+$hoursLabel", true, false);
                }
              }

              final String periodCaption = now.day == 1
                  ? "Comparativo do dia 1 vs. dia 1 do mês anterior"
                  : "Comparativo até o dia ${now.day} vs. mesmo período do mês anterior";

              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: GlassCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  borderColor: widget.accentColor.withOpacity(0.22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              Text("ESTE MÊS", style: TextStyle(color: isDark ? Colors.white38 : const Color(0xFF8E8E93), fontSize: 9, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text("${monthLogs.length} treinos", style: TextStyle(color: isDark ? Colors.white : const Color(0xFF1C1C1E), fontSize: 13, fontWeight: FontWeight.w900)),
                              if (countDeltaWidget != null) countDeltaWidget,
                            ],
                          ),
                          Container(width: 1, height: 30, color: (isDark ? Colors.white : Colors.black).withOpacity(0.08)),
                          Column(
                            children: [
                              Text("VOLUME (MÊS)", style: TextStyle(color: isDark ? Colors.white38 : const Color(0xFF8E8E93), fontSize: 9, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text(volLabel, style: TextStyle(color: widget.accentColor, fontSize: 13, fontWeight: FontWeight.w900)),
                              if (volDeltaWidget != null) volDeltaWidget,
                            ],
                          ),
                          Container(width: 1, height: 30, color: (isDark ? Colors.white : Colors.black).withOpacity(0.08)),
                          Column(
                            children: [
                              Text("TEMPO (MÊS)", style: TextStyle(color: isDark ? Colors.white38 : const Color(0xFF8E8E93), fontSize: 9, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text(hoursLabel, style: TextStyle(color: isDark ? Colors.white : const Color(0xFF1C1C1E), fontSize: 13, fontWeight: FontWeight.w900)),
                              if (timeDeltaWidget != null) timeDeltaWidget,
                            ],
                          ),
                        ],
                      ),
                      if (hasPriorHistory) ...[
                        const SizedBox(height: 6),
                        Text(
                          periodCaption,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark
                                ? Colors.white30
                                : const Color(0xFF8E8E93),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          if (!_isCalendarView && rawHistory.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: (isDark ? Colors.white : Colors.black).withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: (isDark ? Colors.white : Colors.black)
                          .withOpacity(0.08)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded,
                        size: 18,
                        color: (isDark ? Colors.white : const Color(0xFF1C1C1E))
                            .withOpacity(0.45)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) =>
                            setState(() => _searchQuery = v.trim()),
                        style: TextStyle(
                          color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          hintText: "Buscar treino ou exercício...",
                          hintStyle: TextStyle(
                            color: (isDark
                                    ? Colors.white
                                    : const Color(0xFF1C1C1E))
                                .withOpacity(0.4),
                            fontSize: 13,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                        child: Icon(Icons.close_rounded,
                            size: 16,
                            color: (isDark
                                    ? Colors.white
                                    : const Color(0xFF1C1C1E))
                                .withOpacity(0.5)),
                      ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              color: widget.accentColor,
              backgroundColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
              onRefresh: () async {
                await provider.syncAppleWorkouts();
                await provider.loadWorkoutHistory();
              },
              child: Builder(
                builder: (context) {
                  if (_isCalendarView) {
                    return _buildCalendarView(rawHistory, provider);
                  }
                  if (monthGroups.isEmpty) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 80),
                      children: [
                        GlassCard(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            children: [
                              Icon(
                                _searchQuery.isNotEmpty
                                    ? Icons.search_off_rounded
                                    : Icons.history_rounded,
                                size: 36,
                                color: widget.accentColor.withOpacity(0.85),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _searchQuery.isNotEmpty
                                    ? "Nenhum treino encontrado para \"$_searchQuery\""
                                    : "Nenhum treino no diário ainda",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF1C1C1E),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _searchQuery.isNotEmpty
                                    ? "Tente buscar outro nome de treino ou exercício."
                                    : "Puxe para sincronizar ou registre um treino manualmente.",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.white54
                                      : const Color(0xFF6E6E73),
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 16),
                              if (_searchQuery.isEmpty)
                                ElevatedButton.icon(
                                  onPressed: () =>
                                      _openAddManualLogDialog(context, provider),
                                  icon: const Icon(Icons.add_task_rounded,
                                      size: 16),
                                  label: const Text(
                                    "Registrar Treino Manual",
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: widget.accentColor,
                                    foregroundColor: fabIconColor,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    elevation: 0,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }
                  return ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 136),
                          itemCount: monthGroups.length,
                          itemBuilder: (context, groupIndex) {
                  final group = monthGroups[groupIndex];
                  final isMonthExpanded = _expandedMonths.contains(group.key);

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Cabeçalho do Mês
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            if (isMonthExpanded) {
                              _expandedMonths.remove(group.key);
                            } else {
                              _expandedMonths.add(group.key);
                            }
                          });
                        },
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                        margin: const EdgeInsets.only(top: 8, bottom: 8),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05))),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Text(
                                  group.name,
                                  style: TextStyle(
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: widget.accentColor.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    "${group.logs.length} ${group.logs.length == 1 ? 'treino' : 'treinos'}",
                                    style: TextStyle(
                                      color: widget.accentColor,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Icon(
                              isMonthExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)),
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (isMonthExpanded) ...[
                      ..._groupLogsByDay(group.logs).map((dayGroup) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 6, left: 4),
                              child: Row(
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: widget.accentColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    dayGroup.title,
                                    style: TextStyle(
                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ...dayGroup.logs.map((log) => _buildLogCard(log, provider)),
                          ],
                        );
                      }),
                    ],
                  ],
                );
              },
            );
          },
        ), // Closes Builder
      ), // Closes RefreshIndicator
    ), // Closes Expanded
  ], // Closes children of Column
  ), // Closes Column
); // Closes Scaffold
  }

  String _formatDayHeader(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final target = DateTime(date.year, date.month, date.day);

    final monthName = _monthNames[date.month] ?? '';

    if (target == today) {
      return "Hoje • ${date.day} de $monthName";
    } else if (target == yesterday) {
      return "Ontem • ${date.day} de $monthName";
    } else {
      const weekdayNames = ['Segunda-feira', 'Terça-feira', 'Quarta-feira', 'Quinta-feira', 'Sexta-feira', 'Sábado', 'Domingo'];
      final weekdayStr = weekdayNames[date.weekday - 1];
      return "$weekdayStr, ${date.day} de $monthName";
    }
  }

  List<DayGroup> _groupLogsByDay(List<WorkoutLog> logs) {
    final Map<String, List<WorkoutLog>> dayMap = {};
    for (final log in logs) {
      final d = DateTime.tryParse(log.date)?.toLocal() ?? DateTime.now();
      final dayKey = "${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}";
      dayMap.putIfAbsent(dayKey, () => []).add(log);
    }

    final List<DayGroup> dayGroups = [];
    dayMap.forEach((key, dayLogs) {
      final firstLogDate = DateTime.tryParse(dayLogs.first.date)?.toLocal() ?? DateTime.now();
      dayGroups.add(DayGroup(
        dateKey: key,
        date: firstLogDate,
        title: _formatDayHeader(firstLogDate),
        logs: dayLogs,
      ));
    });

    dayGroups.sort((a, b) => b.date.compareTo(a.date));
    return dayGroups;
  }

  Map<DateTime, List<WorkoutLog>> _groupHistoryByDay(List<WorkoutLog> history) {
    final Map<DateTime, List<WorkoutLog>> grouped = {};
    for (final log in history) {
      final date = DateTime.tryParse(log.date)?.toLocal() ?? DateTime.now();
      final normalizedDate = DateTime.utc(date.year, date.month, date.day);
      grouped.putIfAbsent(normalizedDate, () => []).add(log);
    }
    return grouped;
  }

  Widget _buildPremiumCalendarCell(
    BuildContext context,
    DateTime date,
    List<WorkoutLog> logs,
    Color accent, {
    bool isToday = false,
    bool isSelected = false,
    bool isOutside = false,
  }) {
    if (isOutside) {
      return Center(
        child: Text(
          '${date.day}',
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : const Color(0xFFC7C7CC)), fontSize: 12),
        ),
      );
    }

    if (logs.isEmpty) {
      return Container(
        margin: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: isToday ? accent.withOpacity(0.12) : Colors.transparent,
          shape: BoxShape.circle,
          border: isSelected
              ? Border.all(color: Colors.white, width: 2)
              : (isToday ? Border.all(color: accent, width: 1.8) : null),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.white.withOpacity(0.2),
                    blurRadius: 8,
                  )
                ]
              : null,
        ),
        child: Center(
          child: Text(
            '${date.day}',
            style: TextStyle(
              color: isToday ? accent : (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)),
              fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
              fontSize: 12,
            ),
          ),
        ),
      );
    }

    // Days with workouts
    bool isRest = false;
    bool isCardioOnly = true;
    for (final log in logs) {
      if (log.name == 'Dia de Descanso' || log.notes.contains('Descanso registrado')) {
        isRest = true;
      }
      for (final ex in log.exercises) {
        final hasActualCardios = ex.performedCardios != null && ex.performedCardios!.any((c) => c != null);
        final nameLower = ex.name.toLowerCase();
        final muscleLower = ex.muscle.toLowerCase();
        final execLower = (ex.executionType ?? '').toLowerCase();
        final isExCardio = muscleLower.contains('cardio') || 
                           execLower.contains('cardio') || 
                           nameLower.contains('cardio') || 
                           nameLower.contains('corrida') || 
                           nameLower.contains('esteira') || 
                           nameLower.contains('bicicleta') || 
                           nameLower.contains('bike') || 
                           nameLower.contains('elíptico') || 
                           nameLower.contains('caminhada') || 
                           hasActualCardios;
        if (!isExCardio) {
          isCardioOnly = false;
        }
      }
    }

    Color cellColor;
    IconData cellIcon;

    if (isRest) {
      cellColor = const Color(0xFF7C4DFF); // Vibrant Deep Purple / Indigo
      cellIcon = Icons.bedtime_rounded;
    } else if (isCardioOnly) {
      cellColor = const Color(0xFF00E676); // Emerald Neon
      cellIcon = Icons.directions_run_rounded;
    } else {
      cellColor = accent; // Musculação / Força
      cellIcon = Icons.fitness_center_rounded;
    }

    return Container(
      margin: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: cellColor.withOpacity(0.28),
        shape: BoxShape.circle,
        border: Border.all(
          color: isSelected
              ? Colors.white
              : (isToday ? Colors.white : cellColor.withOpacity(0.85)),
          width: isSelected ? 2.2 : (isToday ? 2.0 : 1.2),
        ),
        boxShadow: [
          BoxShadow(
            color: cellColor.withOpacity(0.4),
            blurRadius: isSelected ? 10 : 6,
            spreadRadius: isSelected ? 2 : 0,
          )
        ],
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${date.day}',
              style: TextStyle(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                fontWeight: FontWeight.w900,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 1),
            Icon(
              cellIcon,
              size: 10,
              color: isRest ? const Color(0xFFB388FF) : (isCardioOnly ? const Color(0xFFB9F6CA) : Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCalendarLegend() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildLegendItem("Treino", widget.accentColor, Icons.fitness_center_rounded),
          _buildLegendItem("Cardio", const Color(0xFF00E676), Icons.directions_run_rounded),
          _buildLegendItem("Descanso", const Color(0xFF7C4DFF), Icons.bedtime_rounded),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: color.withOpacity(0.2),
            shape: BoxShape.circle,
            border: Border.all(color: color.withOpacity(0.6), width: 1),
          ),
          child: Icon(icon, color: color, size: 11),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)).withOpacity(0.87), fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _buildCalendarView(List<WorkoutLog> history, TrackerProvider provider) {
    final logsByDay = _groupHistoryByDay(history);
    
    final selectedDayLogs = _selectedDay != null
        ? (logsByDay[DateTime.utc(_selectedDay!.year, _selectedDay!.month, _selectedDay!.day)] ?? [])
        : <WorkoutLog>[];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 136, left: 16, right: 16, top: 8),
      children: [
        _buildCalendarLegend(),
        GlassCard(
          padding: const EdgeInsets.all(12),
          borderColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
          borderRadius: 20,
          child: TableCalendar<WorkoutLog>(
            firstDay: DateTime.utc(2020, 1, 1),
            lastDay: DateTime.utc(2030, 12, 31),
            focusedDay: _focusedDay,
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            onDaySelected: (selectedDay, focusedDay) {
              setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              });
            },
            eventLoader: (day) {
              return logsByDay[DateTime.utc(day.year, day.month, day.day)] ?? [];
            },
            calendarBuilders: CalendarBuilders(
              defaultBuilder: (context, day, focusedDay) {
                final logs = logsByDay[DateTime.utc(day.year, day.month, day.day)] ?? [];
                return _buildPremiumCalendarCell(context, day, logs, widget.accentColor);
              },
              selectedBuilder: (context, day, focusedDay) {
                final logs = logsByDay[DateTime.utc(day.year, day.month, day.day)] ?? [];
                return _buildPremiumCalendarCell(context, day, logs, widget.accentColor, isSelected: true);
              },
              todayBuilder: (context, day, focusedDay) {
                final logs = logsByDay[DateTime.utc(day.year, day.month, day.day)] ?? [];
                return _buildPremiumCalendarCell(context, day, logs, widget.accentColor, isToday: true);
              },
              outsideBuilder: (context, day, focusedDay) {
                return _buildPremiumCalendarCell(context, day, [], widget.accentColor, isOutside: true);
              },
            ),
            calendarStyle: CalendarStyle(
              outsideDaysVisible: true,
              defaultTextStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E))),
              weekendTextStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43))),
            ),
            headerStyle: HeaderStyle(
              titleCentered: true,
              titleTextStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 16, fontWeight: FontWeight.bold),
              formatButtonVisible: false,
              leftChevronIcon: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.chevron_left, color: widget.accentColor, size: 20),
              ),
              rightChevronIcon: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.chevron_right, color: widget.accentColor, size: 20),
              ),
            ),
            daysOfWeekStyle: DaysOfWeekStyle(
              weekdayStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF48484A)), fontSize: 11, fontWeight: FontWeight.bold),
              weekendStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (_selectedDay != null) ...[
          _buildSelectedDayDetailSection(context, _selectedDay!, selectedDayLogs, provider),
        ],
      ],
    );
  }

  void _markDayAsRest(BuildContext context, TrackerProvider provider, DateTime date) {
    final restLog = WorkoutLog(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: 'Dia de Descanso',
      date: date.toIso8601String(),
      duration: 0,
      completedSets: 0,
      totalSets: 0,
      totalWeight: 0,
      rpe: 0,
      notes: 'Descanso registrado no calendário.',
      exercises: [],
    );
    provider.addManualWorkoutLog(restLog);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Dia de descanso registrado! 💤'),
        backgroundColor: const Color(0xFF7C4DFF),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Widget _buildSelectedDayDetailSection(
      BuildContext context, DateTime selectedDay, List<WorkoutLog> logs, TrackerProvider provider) {
    if (logs.isEmpty) {
      return GlassCard(
        padding: const EdgeInsets.all(20),
        borderColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.06),
        borderRadius: 18,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.event_available_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), size: 30),
            ),
            const SizedBox(height: 10),
            Text(
              _formatDayHeader(selectedDay),
              style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 4),
            Text(
              "Nenhum treino ou descanso registrado nesta data.",
              style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 12),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      _openAddManualLogDialog(context, provider, date: selectedDay);
                    },
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text("Registrar Treino"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.accentColor.withOpacity(0.2),
                      foregroundColor: widget.accentColor,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: widget.accentColor.withOpacity(0.4)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      _markDayAsRest(context, provider, selectedDay);
                    },
                    icon: const Icon(Icons.bedtime_rounded, size: 16),
                    label: const Text("Marcar Descanso"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF7C4DFF).withOpacity(0.2),
                      foregroundColor: const Color(0xFFB388FF),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: const Color(0xFF7C4DFF).withOpacity(0.4)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    int totalVolume = 0;
    int totalDurationMinutes = 0;
    int? avgHeartRate;
    int? totalCalories;

    for (final log in logs) {
      totalVolume += log.totalWeight.toInt();
      totalDurationMinutes += (log.duration ~/ 60);
      if (log.avgHeartRate != null) avgHeartRate = log.avgHeartRate;
      if (log.activeCalories != null) totalCalories = (totalCalories ?? 0) + log.activeCalories!;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassCard(
          padding: const EdgeInsets.all(16),
          borderColor: widget.accentColor.withOpacity(0.2),
          borderRadius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _formatDayHeader(selectedDay),
                      style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: widget.accentColor.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: widget.accentColor.withOpacity(0.3)),
                    ),
                    child: Text(
                      "${logs.length} ${logs.length == 1 ? 'treino' : 'treinos'}",
                      style: TextStyle(color: widget.accentColor, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildCalendarMiniStat("⏱️ Tempo", "${totalDurationMinutes}m"),
                  if (totalVolume > 0)
                    _buildCalendarMiniStat("🏋️ Volume", "${totalVolume}kg"),
                  if (avgHeartRate != null)
                    _buildCalendarMiniStat("❤️ Média", "${avgHeartRate}bpm"),
                  if (totalCalories != null)
                    _buildCalendarMiniStat("🔥 Calorias", "${totalCalories}kcal"),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...logs.map((log) => _buildLogCard(log, provider)),
      ],
    );
  }

  Widget _buildCalendarMiniStat(String label, String value) {
    return Column(
      children: [
        Text(label, style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 10, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 12, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildLogCard(WorkoutLog log, TrackerProvider provider) {
    if (log.name == 'Dia de Descanso' || log.notes.contains('Descanso registrado')) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        child: GlassCard(
          padding: const EdgeInsets.all(16),
          borderColor: const Color(0xFF7C4DFF).withOpacity(0.3),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF7C4DFF).withOpacity(0.2),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF7C4DFF).withOpacity(0.5)),
                ),
                child: const Icon(Icons.bedtime_rounded, color: Color(0xFFB388FF), size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Dia de Descanso 💤",
                      style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatLogDate(log.date),
                      style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _confirmDeleteLog(context, provider, log),
                icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                tooltip: "Excluir descanso",
              ),
            ],
          ),
        ),
      );
    }

    final isExpanded = _expandedLogIds.contains(log.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        borderColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.04),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabeçalho básico (título e data)
            GestureDetector(
              onTap: () {
                setState(() {
                  if (isExpanded) {
                    _expandedLogIds.remove(log.id);
                  } else {
                    _expandedLogIds.add(log.id);
                  }
                });
              },
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          log.name,
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Icon(
                        isExpanded ? Icons.expand_less : Icons.expand_more,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)),
                        size: 20,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        _formatLogDate(log.date),
                        style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 11),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        "${(log.duration ~/ 60)} min",
                        style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 11),
                      ),
                      if (!log.exercises.every((e) => e.muscle.toLowerCase().contains('cardio') || (e.performedCardios != null && e.performedCardios!.any((c) => c != null)))) ...[
                        const SizedBox(width: 8),
                        Text(
                          "Volume: ${log.totalWeight.toStringAsFixed(0)}kg",
                          style: TextStyle(color: widget.accentColor.withOpacity(0.8), fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                      if (log.avgHeartRate != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          "❤️ ${log.avgHeartRate} bpm",
                          style: const TextStyle(color: Colors.redAccent, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                      if (log.activeCalories != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          "🔥 ${log.activeCalories} kcal",
                          style: const TextStyle(color: Colors.orangeAccent, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),

            // Detalhes expandidos
            if (isExpanded) ...[
              Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : const Color(0x0F000000)), height: 20),
              // Métricas gerais (RPE, Séries, Exercícios)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildMetricItem("Esforço (RPE)", "${log.rpe}/10"),
                  _buildMetricItem("Séries Concl.", "${log.completedSets}/${log.totalSets}"),
                  _buildMetricItem("Exercícios", "${log.exercises.length}"),
                ],
              ),
              if (log.avgHeartRate != null || log.activeCalories != null) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (log.avgHeartRate != null)
                      _buildMetricItem("Média Cardíaca", "${log.avgHeartRate} bpm")
                    else
                      const SizedBox(width: 80),
                    if (log.activeCalories != null)
                      _buildMetricItem("Calorias Ativas", "${log.activeCalories} kcal")
                    else
                      const SizedBox(width: 80),
                    const SizedBox(width: 80), // Alinhador para manter 3 colunas
                  ],
                ),
              ],
              if (log.recovery != null && log.recovery!.pain.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text("Dores: ", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 11)),
                    Wrap(
                      spacing: 4,
                      children: log.recovery!.pain.map((p) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          p,
                          style: const TextStyle(color: Colors.redAccent, fontSize: 9, fontWeight: FontWeight.bold),
                        ),
                      )).toList(),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),

              // Lista de exercícios concluídos
              Text(
                "Exercícios Realizados (${log.exercises.length})",
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Column(
                children: log.exercises.map((ex) {
                  final done = ex.completedSets;
                  final hasActualCardios = ex.performedCardios != null && ex.performedCardios!.any((c) => c != null);
                  final nameLower = ex.name.toLowerCase();
                  final muscleLower = ex.muscle.toLowerCase();
                  final execLower = (ex.executionType ?? '').toLowerCase();
                  final isCardio = muscleLower.contains('cardio') || 
                                   execLower.contains('cardio') || 
                                   nameLower.contains('cardio') || 
                                   nameLower.contains('corrida') || 
                                   nameLower.contains('esteira') || 
                                   nameLower.contains('bicicleta') || 
                                   nameLower.contains('bike') || 
                                   nameLower.contains('elíptico') || 
                                   nameLower.contains('caminhada') || 
                                   hasActualCardios;
                  
                  String subtitle = "";
                  if (isCardio) {
                    final doneCardios = (ex.performedCardios ?? []).where((c) => c != null).toList();
                    if (doneCardios.isNotEmpty) {
                      subtitle = doneCardios.map((c) {
                        double d = c!.distanceKm;
                        if (d == 0.0 && ex.weight > 0.0) {
                          d = ex.weight;
                        }
                        int t = c.durationSeconds ~/ 60;
                        if (t == 0 && ex.reps > 0) {
                          t = ex.reps;
                        }
                        if (d > 0 && t > 0) {
                            final pace = t / d;
                            final m = pace.floor();
                            final s = ((pace - m) * 60).round();
                            return "${d.toStringAsFixed(1)}km em ${t}m (Pace: $m:${s.toString().padLeft(2, '0')})";
                        } else if (d > 0) {
                            return "${d.toStringAsFixed(1)}km";
                        } else if (t > 0) {
                            return "${t}m";
                        }
                        return "${d.toStringAsFixed(1)}km em ${t}m";
                      }).join('\n');
                    } else {
                        double d = ex.weight;
                        int t = ex.reps;
                        if (d > 0 && t > 0) {
                            final pace = t / d;
                            final m = pace.floor();
                            final s = ((pace - m) * 60).round();
                            subtitle = "${d.toStringAsFixed(1)}km em ${t}min (Pace: $m:${s.toString().padLeft(2, '0')})";
                        } else if (d > 0) {
                            subtitle = "${d.toStringAsFixed(1)}km";
                        } else if (t > 0) {
                            subtitle = "${t}min";
                        } else {
                            subtitle = "Cardio concluído";
                        }
                    }
                  } else {
                    subtitle = "${ex.sets} séries x ${ex.reps} reps @ ${ex.weight.toStringAsFixed(1).replaceAll('.0', '')}kg";
                    if (ex.rpe > 0) {
                      subtitle += " • RPE ${ex.rpe}";
                    }
                  }

                  final failedSets = <String>[];
                  if (ex.failureReport != null) {
                    for (int i = 0; i < ex.failureReport!.length; i++) {
                      if (ex.failureReport![i]) {
                        final rep = (ex.failureReps != null && ex.failureReps!.length > i) ? ex.failureReps![i] : null;
                        failedSets.add("S${i+1}${rep != null ? ' (Rep $rep)' : ''}");
                      }
                    }
                  }

                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.02),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ex.name,
                                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 2),
                              RichText(
                                text: TextSpan(
                                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 11),
                                  children: [
                                    TextSpan(text: subtitle),
                                    if (failedSets.isNotEmpty) ...[
                                      const TextSpan(text: " • "),
                                      TextSpan(
                                        text: "Falha: ${failedSets.join(', ')}",
                                        style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: widget.accentColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            "FEITO $done",
                            style: TextStyle(color: widget.accentColor, fontSize: 9, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),

              if (log.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("Notas da Sessão:", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 10, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(
                        log.notes,
                        style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), fontSize: 12, height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Excluir registro
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () {
                    _confirmDeleteLog(context, provider, log);
                  },
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 16),
                  label: const Text("Excluir Registro", style: TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMetricItem(String label, String val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 10, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(val, style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 13, fontWeight: FontWeight.w800)),
      ],
    );
  }

  String _formatLogDate(String isoString) {
    try {
      final date = DateTime.parse(isoString).toLocal();
      return "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}";
    } catch (e) {
      return isoString;
    }
  }

  void _confirmDeleteLog(BuildContext context, TrackerProvider provider, WorkoutLog log) {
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
                "Excluir Log de Treino?",
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontWeight: FontWeight.w800, fontSize: 16),
              ),
              const SizedBox(height: 12),
              Text(
                "Deseja realmente deletar este registro de treino do seu histórico?",
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    child: Text("Cancelar", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(dialogCtx);
                      provider.deleteWorkoutLog(log.id);
                    },
                    child: const Text("Excluir", style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openAddManualLogDialog(BuildContext context, TrackerProvider provider, {DateTime? date}) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.4),
      isScrollControlled: true,
      builder: (context) => ManualWorkoutLogSheet(provider: provider, initialDate: date),
    );
  }
}

// ==========================================
// FORMULÁRIO DE LOG MANUAL (SHEET)
// ==========================================
class ManualWorkoutLogSheet extends StatefulWidget {
  final TrackerProvider provider;
  final DateTime? initialDate;
  const ManualWorkoutLogSheet({super.key, required this.provider, this.initialDate});

  @override
  State<ManualWorkoutLogSheet> createState() => _ManualWorkoutLogSheetState();
}

class _ManualWorkoutLogSheetState extends State<ManualWorkoutLogSheet> {
  final _formKey = GlobalKey<FormState>();
  late DateTime _selectedDate;
  LibraryExercise? _selectedExercise;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.initialDate ?? DateTime.now();
  }
  
  int _setsCount = 3;
  int _repsCount = 10;
  double _weightVal = 0.0;
  int _rpe = 8;
  final _notesCtrl = TextEditingController();

  List<bool> _setsCompleted = List.filled(3, true);
  List<double> _setsWeights = List.filled(3, 0.0);
  List<int> _setsReps = List.filled(3, 10);
  List<bool> _setsFailures = List.filled(3, false);
  List<int?> _setsFailureReps = List.filled(3, null);

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  void _updateSetsLists(int newCount) {
    if (newCount <= 0) return;
    setState(() {
      _setsCount = newCount;
      _setsCompleted = List.generate(newCount, (i) => i < _setsCompleted.length ? _setsCompleted[i] : true);
      _setsWeights = List.generate(newCount, (i) => i < _setsWeights.length ? _setsWeights[i] : _weightVal);
      _setsReps = List.generate(newCount, (i) => i < _setsReps.length ? _setsReps[i] : _repsCount);
      _setsFailures = List.generate(newCount, (i) => i < _setsFailures.length ? _setsFailures[i] : false);
      _setsFailureReps = List.generate(newCount, (i) => i < _setsFailureReps.length ? _setsFailureReps[i] : null);
    });
  }

  Future<void> _pickDate() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: ColorScheme.dark(
            primary: ThemeUtils.getColor(widget.provider.currentProfile.colorAccent),
            surface: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white),
          ),
        ),
        child: child!,
      ),
    );
    if (pickedDate != null) {
      if (!mounted) return;
      final pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_selectedDate),
        builder: (context, child) => Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: ColorScheme.dark(
              primary: ThemeUtils.getColor(widget.provider.currentProfile.colorAccent),
              surface: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white),
            ),
          ),
          child: child!,
        ),
      );
      if (pickedTime != null) {
        setState(() {
          _selectedDate = DateTime(pickedDate.year, pickedDate.month, pickedDate.day, pickedTime.hour, pickedTime.minute);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = widget.provider.state!.library;
    final sortedLibrary = List<LibraryExercise>.from(library)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final accentColor = ThemeUtils.getColor(widget.provider.currentProfile.colorAccent);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: BoxDecoration(
            color: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white).withOpacity(0.65),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08)),
          ),
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 8,
            bottom: MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : const Color(0xFFC7C7CC)), borderRadius: BorderRadius.circular(2)),
                  margin: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Registrar Exercício Externo",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E))),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), size: 22),
                    onPressed: () => Navigator.pop(context),
                    style: IconButton.styleFrom(
                      backgroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                      padding: const EdgeInsets.all(6),
                      minimumSize: const Size(36, 36),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Data/Hora
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text("Data e Hora", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), fontSize: 13)),
                      Text(
                        "${_selectedDate.day.toString().padLeft(2, '0')}/${_selectedDate.month.toString().padLeft(2, '0')}/${_selectedDate.year} ${_selectedDate.hour.toString().padLeft(2, '0')}:${_selectedDate.minute.toString().padLeft(2, '0')}",
                        style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Exercício Dropdown
              Text("Exercício da Biblioteca", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 11)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<LibraryExercise>(
                    value: _selectedExercise,
                    hint: Text("Selecione um exercício...", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : const Color(0xFFAEAEB2)), fontSize: 13)),
                    dropdownColor: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white),
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 13),
                    isExpanded: true,
                    onChanged: (val) {
                      setState(() {
                        _selectedExercise = val;
                        if (val != null) {
                          _repsCount = val.measurementType == MeasurementType.time ? 45 : 10;
                          _updateSetsLists(_setsCount);
                        }
                      });
                    },
                    items: sortedLibrary
                        .map((ex) => DropdownMenuItem(
                              value: ex,
                              child: Text("${ex.name} (${ex.muscle})"),
                            ))
                        .toList(),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (_selectedExercise != null) ...[
                // Config Gerais
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("Séries", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 10)),
                          const SizedBox(height: 4),
                          TextFormField(
                            initialValue: _setsCount.toString(),
                            keyboardType: TextInputType.number,
                            style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 13, fontWeight: FontWeight.bold),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                            ),
                            onChanged: (val) {
                              final count = int.tryParse(val) ?? 3;
                              _updateSetsLists(count);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _selectedExercise!.measurementType == MeasurementType.time ? "Tempo (s)" : "Reps Padrão",
                            style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 10),
                          ),
                          const SizedBox(height: 4),
                          TextFormField(
                            initialValue: _repsCount.toString(),
                            keyboardType: TextInputType.number,
                            style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 13, fontWeight: FontWeight.bold),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                            ),
                            onChanged: (val) {
                              final reps = int.tryParse(val) ?? 10;
                              setState(() {
                                _repsCount = reps;
                                for (int i = 0; i < _setsReps.length; i++) {
                                  _setsReps[i] = reps;
                                }
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (!_selectedExercise!.isCardio)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Carga Padrão (kg)", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 10)),
                            const SizedBox(height: 4),
                            TextFormField(
                              initialValue: _weightVal.toString(),
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 13, fontWeight: FontWeight.bold),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                              ),
                              onChanged: (val) {
                                final w = double.tryParse(val) ?? 0.0;
                                setState(() {
                                  _weightVal = w;
                                  for (int i = 0; i < _setsWeights.length; i++) {
                                    _setsWeights[i] = w;
                                  }
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // Lista de Séries Customizadas
                Text("Detalhamento por Série:", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 8),
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _setsCount,
                  itemBuilder: (context, idx) {
                    final isCardio = _selectedExercise!.isCardio;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.02),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.06)),
                      ),
                      child: Row(
                        children: [
                          Text("S${idx + 1}", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), fontSize: 12, fontWeight: FontWeight.bold)),
                          const SizedBox(width: 8),
                          
                          // Input Reps / Tempo
                          Expanded(
                            child: TextFormField(
                              initialValue: _setsReps[idx].toString(),
                              keyboardType: TextInputType.number,
                              style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 12),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.04),
                                isDense: true,
                                contentPadding: const EdgeInsets.all(6),
                                labelText: isCardio ? "Minutos" : (_selectedExercise!.measurementType == MeasurementType.time ? "Segs" : "Reps"),
                                labelStyle: const TextStyle(fontSize: 10),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
                              ),
                              onChanged: (val) {
                                final r = int.tryParse(val) ?? 10;
                                _setsReps[idx] = r;
                              },
                            ),
                          ),
                          const SizedBox(width: 6),

                          // Input Carga (Musculação) ou Distância (Cardio)
                          Expanded(
                            child: TextFormField(
                              initialValue: isCardio ? "0.0" : _setsWeights[idx].toString(),
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 12),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.04),
                                isDense: true,
                                contentPadding: const EdgeInsets.all(6),
                                labelText: isCardio ? "Km" : "Carga",
                                labelStyle: const TextStyle(fontSize: 10),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
                              ),
                              onChanged: (val) {
                                final w = double.tryParse(val) ?? 0.0;
                                _setsWeights[idx] = w;
                              },
                            ),
                          ),
                          const SizedBox(width: 6),

                          // Falha (apenas musculação)
                          if (!isCardio) ...[
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  _setsFailures[idx] = !_setsFailures[idx];
                                  if (!_setsFailures[idx]) {
                                    _setsFailureReps[idx] = null;
                                  }
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                decoration: BoxDecoration(
                                  color: _setsFailures[idx] ? Colors.redAccent.withOpacity(0.15) : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.02),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: _setsFailures[idx] ? Colors.redAccent : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08)),
                                ),
                                child: Text(
                                  "Falha",
                                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)), fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            if (_setsFailures[idx]) ...[
                              const SizedBox(width: 4),
                              Container(
                                width: 28,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: TextFormField(
                                  initialValue: _setsFailureReps[idx]?.toString() ?? "",
                                  keyboardType: TextInputType.number,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 11, fontWeight: FontWeight.bold),
                                  decoration: InputDecoration(
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.zero,
                                    isDense: true,
                                    hintText: "-",
                                    hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : const Color(0xFFC7C7CC))),
                                  ),
                                  onChanged: (val) {
                                    _setsFailureReps[idx] = int.tryParse(val);
                                  },
                                ),
                              ),
                            ],
                          ],
                          const SizedBox(width: 4),

                          // Checkbox Concluída
                          Checkbox(
                            value: _setsCompleted[idx],
                            activeColor: accentColor,
                            onChanged: (val) {
                              setState(() {
                                _setsCompleted[idx] = val ?? true;
                              });
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),

                // RPE e Notas
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("Esforço (RPE 1-10)", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 11)),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<int>(
                                value: _rpe,
                                dropdownColor: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white),
                                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 14),
                                isExpanded: true,
                                onChanged: (val) {
                                  if (val != null) setState(() => _rpe = val);
                                },
                                items: List.generate(10, (i) => i + 1)
                                    .map((v) => DropdownMenuItem(value: v, child: Text("$v / 10")))
                                    .toList(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), fontSize: 13),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                    hintText: "Observações / Notas do Treino (opcional)",
                    hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : const Color(0xFFAEAEB2)), fontSize: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 20),

                // Botão Salvar
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                    onPressed: () {
                      if (_formKey.currentState!.validate() && _selectedExercise != null) {
                        final isCardio = _selectedExercise!.isCardio;
                        final completedCount = _setsCompleted.where((s) => s).length;
                        if (completedCount == 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text("Marque pelo menos uma série como concluída!"),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                          return;
                        }

                        // Construir as sub-séries feitas
                        List<PerformedCardio?>? cardios;
                        if (isCardio) {
                          cardios = [];
                          for (int i = 0; i < _setsCount; i++) {
                            if (_setsCompleted[i]) {
                              cardios.add(PerformedCardio(
                                distanceKm: _setsWeights[i],
                                durationSeconds: _setsReps[i] * 60,
                              ));
                            } else {
                              cardios.add(null);
                            }
                          }
                        }

                        double totalWeight = 0.0;
                        int repsVal = 0;
                        double weightVal = 0.0;
                        int sumReps = 0;
                        double sumWeight = 0.0;
                        int countSets = 0;

                        for (int i = 0; i < _setsCount; i++) {
                          if (_setsCompleted[i]) {
                            countSets++;
                            sumReps += _setsReps[i];
                            sumWeight += _setsWeights[i];
                            if (!isCardio) {
                              totalWeight += _setsWeights[i] * _setsReps[i];
                            }
                          }
                        }

                        if (countSets > 0) {
                          repsVal = sumReps ~/ countSets;
                          weightVal = sumWeight / countSets;
                        }

                        final logExercise = LogExercise(
                          name: _selectedExercise!.name,
                          muscle: _selectedExercise!.muscle,
                          sets: _setsCount,
                          completedSets: completedCount,
                          reps: repsVal,
                          weight: weightVal,
                          performedCardios: cardios,
                          rpe: _rpe,
                          failureReport: _setsFailures,
                          failureReps: _setsFailureReps,
                          executionType: _selectedExercise!.executionType,
                        );

                        final manualLog = WorkoutLog(
                          id: "manual-${DateTime.now().millisecondsSinceEpoch}",
                          name: "${_selectedExercise!.name} (Externo)",
                          date: _selectedDate.toUtc().toIso8601String(),
                          duration: isCardio ? (sumReps * 60) : 1800, // 30 mins para musculação por padrão
                          completedSets: completedCount,
                          totalSets: _setsCount,
                          totalWeight: totalWeight,
                          rpe: _rpe,
                          notes: _notesCtrl.text.trim(),
                          exercises: [logExercise],
                        );

                        widget.provider.addManualWorkoutLog(manualLog);
                        Navigator.pop(context);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text("Registrar no Histórico", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                  ),
                ),
              ] else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Text(
                      "Selecione um exercício acima para configurar as séries.",
                      style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : const Color(0xFFC7C7CC)), fontSize: 12, fontStyle: FontStyle.italic),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  ),
);
  }
}


// ==========================================
// 3. MEDIDAS TAB
// ==========================================
class MedidasTab extends StatefulWidget {
  final Color accentColor;
  const MedidasTab({super.key, required this.accentColor});

  @override
  State<MedidasTab> createState() => _MedidasTabState();
}

class _MedidasTabState extends State<MedidasTab> {
  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<TrackerProvider>(context);
    final state = provider.state;

    if (state == null) {
      return const Center(
          child: CircularProgressIndicator(color: Colors.white));
    }

    final measurements = List<BodyMeasurement>.from(state.medidas)
      ..sort((a, b) => b.date.compareTo(a.date)); // Mais recente primeiro

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = isDark ? Colors.white54 : const Color(0xFF6E6E73);
    final fabIconColor = widget.accentColor.computeLuminance() > 0.5
        ? Colors.black
        : Colors.white;

    final latest = measurements.isNotEmpty ? measurements.first : null;
    int? daysSinceLast;
    if (latest != null) {
      final dt = DateTime.tryParse(latest.date);
      if (dt != null) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final lastDay = DateTime(dt.year, dt.month, dt.day);
        daysSinceLast = today.difference(lastDay).inDays;
      }
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 92.0),
        child: FloatingActionButton(
          onPressed: () =>
              _openAddMeasurementDialog(context, provider, latest),
          backgroundColor: widget.accentColor,
          mini: true,
          child: Icon(Icons.add, color: fabIconColor),
        ),
      ),
      body: measurements.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: GlassCard(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.straighten_rounded,
                          size: 36,
                          color: widget.accentColor.withOpacity(0.85)),
                      const SizedBox(height: 12),
                      Text(
                        "Nenhuma medida registrada ainda",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Acompanhe sua evolução de peso, gordura corporal e circunferências com nosso guia passo a passo.",
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => MeasurementGuideSheet.show(
                              context,
                              accentColor: widget.accentColor,
                            ),
                            icon: Icon(Icons.menu_book_rounded,
                                size: 15, color: widget.accentColor),
                            label: Text(
                              "Como Medir",
                              style: TextStyle(
                                color: widget.accentColor,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                  color: widget.accentColor.withOpacity(0.45)),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton.icon(
                            onPressed: () => _openAddMeasurementDialog(
                                context, provider, null),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text(
                              "Registrar",
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: widget.accentColor,
                              foregroundColor: fabIconColor,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(
                  left: 16, right: 16, top: 12, bottom: 136),
              children: [
                // Topo: Guia de Medição + lembrete de atualização
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          MeasurementGuideSheet.show(
                            context,
                            accentColor: widget.accentColor,
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: widget.accentColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: widget.accentColor.withOpacity(0.32),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.straighten_rounded,
                                  size: 18, color: widget.accentColor),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "Guia de Medição",
                                      style: TextStyle(
                                        color: textPrimary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    Text(
                                      "Onde passar a fita, cintura vs. abdômen e postura",
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          TextStyle(color: muted, fontSize: 10),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded,
                                  size: 18, color: widget.accentColor),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                if (daysSinceLast != null && daysSinceLast >= 14) ...[
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: () =>
                        _openAddMeasurementDialog(context, provider, latest),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(isDark ? 0.14 : 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: Colors.amber.withOpacity(0.38)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.schedule_rounded,
                              size: 16,
                              color: isDark
                                  ? Colors.amberAccent
                                  : const Color(0xFFB45309)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Última medição há $daysSinceLast dias — boa hora para atualizar!",
                              style: TextStyle(
                                color: isDark
                                    ? Colors.amberAccent
                                    : const Color(0xFF92400E),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // Gráfico de Evolução
                if (measurements.length >= 2) ...[
                  const SizedBox(height: 12),
                  MeasurementEvolutionChart(
                    measurements: measurements,
                    accentColor: widget.accentColor,
                  ),
                ],

                // Card de Proporções & Simetria (da medição mais recente)
                if (latest != null) ...[
                  Builder(builder: (context) {
                    final insights = _buildProportionsAndSymmetryCard(
                        latest, isDark, textPrimary, muted);
                    if (insights == null) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: insights,
                    );
                  }),
                ],

                const SizedBox(height: 14),
                Text(
                  "HISTÓRICO DE MEDIÇÕES",
                  style: TextStyle(
                    color: muted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 8),

                // Lista de registros (ocultando campos zerados)
                ...measurements.asMap().entries.map((entry) {
                  final index = entry.key;
                  final m = entry.value;
                  final prevM = index + 1 < measurements.length
                      ? measurements[index + 1]
                      : null;

                  final cells = <Widget>[];
                  if (m.peso > 0) {
                    cells.add(_buildMeasurementCell("Peso", "${m.peso} kg",
                        delta: _computeDelta(m.peso, prevM?.peso, "kg")));
                  }
                  if (m.gordura > 0) {
                    cells.add(_buildMeasurementCell(
                        "Gordura", "${m.gordura}%",
                        delta: _computeDelta(m.gordura, prevM?.gordura, "%"),
                        lowerIsBetter: true));
                  }
                  if (m.pescoco > 0) {
                    cells.add(_buildMeasurementCell(
                        "Pescoço", "${m.pescoco} cm",
                        delta: _computeDelta(m.pescoco, prevM?.pescoco, "cm")));
                  }
                  if (m.ombros > 0) {
                    cells.add(_buildMeasurementCell(
                        "Ombros", "${m.ombros} cm",
                        delta: _computeDelta(m.ombros, prevM?.ombros, "cm")));
                  }
                  if (m.peito > 0) {
                    cells.add(_buildMeasurementCell("Peito", "${m.peito} cm",
                        delta: _computeDelta(m.peito, prevM?.peito, "cm")));
                  }
                  if (m.cintura > 0) {
                    cells.add(_buildMeasurementCell(
                        "Cintura", "${m.cintura} cm",
                        delta: _computeDelta(m.cintura, prevM?.cintura, "cm"),
                        lowerIsBetter: true));
                  }
                  if (m.abdomen > 0) {
                    cells.add(_buildMeasurementCell(
                        "Abdômen", "${m.abdomen} cm",
                        delta: _computeDelta(m.abdomen, prevM?.abdomen, "cm"),
                        lowerIsBetter: true));
                  }
                  if (m.quadril > 0) {
                    cells.add(_buildMeasurementCell(
                        "Quadril", "${m.quadril} cm",
                        delta: _computeDelta(m.quadril, prevM?.quadril, "cm")));
                  }
                  String fmt(double v) => v % 1 == 0
                      ? v.toInt().toString()
                      : v.toStringAsFixed(1);

                  if (m.bracoDir > 0 || m.bracoEsq > 0) {
                    final curr = m.bracoDir > 0 ? m.bracoDir : m.bracoEsq;
                    final prev = prevM == null
                        ? null
                        : (prevM.bracoDir > 0 ? prevM.bracoDir : prevM.bracoEsq);
                    cells.add(_buildMeasurementCell(
                        "Braço D/E", "${fmt(m.bracoDir)}/${fmt(m.bracoEsq)} cm",
                        delta: _computeDelta(curr, prev, "cm")));
                  }
                  if (m.coxaDir > 0 || m.coxaEsq > 0) {
                    final curr = m.coxaDir > 0 ? m.coxaDir : m.coxaEsq;
                    final prev = prevM == null
                        ? null
                        : (prevM.coxaDir > 0 ? prevM.coxaDir : prevM.coxaEsq);
                    cells.add(_buildMeasurementCell(
                        "Coxa D/E", "${fmt(m.coxaDir)}/${fmt(m.coxaEsq)} cm",
                        delta: _computeDelta(curr, prev, "cm")));
                  }
                  if (m.panturrilhaDir > 0 || m.panturrilhaEsq > 0) {
                    final curr = m.panturrilhaDir > 0
                        ? m.panturrilhaDir
                        : m.panturrilhaEsq;
                    final prev = prevM == null
                        ? null
                        : (prevM.panturrilhaDir > 0
                            ? prevM.panturrilhaDir
                            : prevM.panturrilhaEsq);
                    cells.add(_buildMeasurementCell("Pant. D/E",
                        "${fmt(m.panturrilhaDir)}/${fmt(m.panturrilhaEsq)} cm",
                        delta: _computeDelta(curr, prev, "cm")));
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: GlassCard(
                      padding: const EdgeInsets.all(14),
                      borderColor: (isDark ? Colors.white : Colors.black)
                          .withOpacity(0.05),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _formatMedidaDate(m.date),
                                style: TextStyle(
                                    color: textPrimary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: Icon(Icons.edit_outlined,
                                        color: widget.accentColor, size: 16),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () {
                                      _openEditMeasurementDialog(
                                          context, provider, m, prevM);
                                    },
                                  ),
                                  const SizedBox(width: 12),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.redAccent, size: 16),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () async {
                                      final confirm = await showDialog<bool>(
                                        context: context,
                                        builder: (dCtx) => AlertDialog(
                                          backgroundColor: isDark
                                              ? const Color(0xFF1C1C1E)
                                              : Colors.white,
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(16)),
                                          title: Text(
                                            "Excluir medição?",
                                            style: TextStyle(
                                              color: textPrimary,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                          content: Text(
                                            "Deseja remover o registro de ${_formatMedidaDate(m.date)}?",
                                            style: TextStyle(
                                                color: muted, fontSize: 13),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dCtx, false),
                                              child: const Text("Cancelar"),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dCtx, true),
                                              child: const Text(
                                                "Excluir",
                                                style: TextStyle(
                                                    color: Colors.redAccent,
                                                    fontWeight:
                                                        FontWeight.w800),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (confirm == true) {
                                        provider.deleteMeasurement(m.id);
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (cells.isEmpty)
                            Text(
                              "Nenhum valor preenchido.",
                              style: TextStyle(
                                  color: muted,
                                  fontSize: 11.5,
                                  fontStyle: FontStyle.italic),
                            )
                          else
                            LayoutBuilder(
                              builder: (ctx, constraints) {
                                final colWidth =
                                    (constraints.maxWidth - 16) / 3;
                                return Wrap(
                                  spacing: 8,
                                  runSpacing: 10,
                                  children: cells
                                      .map((cell) => SizedBox(
                                            width: colWidth,
                                            child: cell,
                                          ))
                                      .toList(),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
    );
  }

  Widget? _buildProportionsAndSymmetryCard(
    BodyMeasurement m,
    bool isDark,
    Color textPrimary,
    Color muted,
  ) {
    final chips = <Widget>[];
    final greenColor = isDark ? Colors.greenAccent : const Color(0xFF1E8E3E);

    Widget pill(String label, String value, Color color) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(isDark ? 0.14 : 0.10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.32)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "$label: ",
              style: TextStyle(
                  color: muted, fontSize: 10.5, fontWeight: FontWeight.w700),
            ),
            Text(
              value,
              style: TextStyle(
                  color: color, fontSize: 11, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      );
    }

    // Relação Cintura/Quadril (RCQ)
    if (m.cintura > 0 && m.quadril > 0) {
      final rcq = m.cintura / m.quadril;
      chips.add(pill(
        "Cintura/Quadril",
        rcq.toStringAsFixed(2),
        rcq <= 0.90 ? greenColor : Colors.orangeAccent,
      ));
    }

    // V-Taper (Ombros / Cintura)
    if (m.ombros > 0 && m.cintura > 0) {
      final vtaper = m.ombros / m.cintura;
      chips.add(pill(
        "Ombros/Cintura",
        "${vtaper.toStringAsFixed(2)}x",
        widget.accentColor,
      ));
    }

    // Simetria Bilateral (Braço, Coxa, Panturrilha)
    void checkSymmetry(String name, double dir, double esq) {
      if (dir <= 0 || esq <= 0) return;
      final diff = dir - esq;
      if (diff.abs() >= 0.5) {
        final side = diff > 0 ? "Dir" : "Esq";
        chips.add(pill(
          name,
          "$side +${diff.abs().toStringAsFixed(1)} cm",
          Colors.orangeAccent,
        ));
      }
    }

    checkSymmetry("Braço", m.bracoDir, m.bracoEsq);
    checkSymmetry("Coxa", m.coxaDir, m.coxaEsq);
    checkSymmetry("Pant.", m.panturrilhaDir, m.panturrilhaEsq);

    final bool hasAnyBilateral = (m.bracoDir > 0 && m.bracoEsq > 0) ||
        (m.coxaDir > 0 && m.coxaEsq > 0) ||
        (m.panturrilhaDir > 0 && m.panturrilhaEsq > 0);
    final bool hasAsymmetry =
        ((m.bracoDir > 0 && m.bracoEsq > 0) &&
                (m.bracoDir - m.bracoEsq).abs() >= 0.5) ||
            ((m.coxaDir > 0 && m.coxaEsq > 0) &&
                (m.coxaDir - m.coxaEsq).abs() >= 0.5) ||
            ((m.panturrilhaDir > 0 && m.panturrilhaEsq > 0) &&
                (m.panturrilhaDir - m.panturrilhaEsq).abs() >= 0.5);

    if (hasAnyBilateral && !hasAsymmetry) {
      chips.add(pill("Simetria", "Equilibrada ✓", greenColor));
    }

    if (chips.isEmpty) return null;

    return GlassCard(
      padding: const EdgeInsets.all(12),
      borderColor: (isDark ? Colors.white : Colors.black).withOpacity(0.06),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.balance_rounded,
                  size: 16, color: widget.accentColor),
              const SizedBox(width: 6),
              Text(
                "Proporções & Simetria",
                style: TextStyle(
                  color: textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: chips,
          ),
        ],
      ),
    );
  }

  double? _computeDelta(Object? currVal, Object? prevVal, String unit) {
    if (currVal == null || prevVal == null) return null;
    final c = double.tryParse(currVal.toString().replaceAll(',', '.'));
    final p = double.tryParse(prevVal.toString().replaceAll(',', '.'));
    if (c == null || p == null || c == 0 || p == 0) return null;
    final diff = c - p;
    if (diff.abs() < 0.05) return null;
    return diff;
  }

  Widget _buildMeasurementCell(String label, String val,
      {double? delta, bool lowerIsBetter = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color? deltaColor;
    String? deltaText;
    if (delta != null) {
      final isPositive = delta > 0;
      final isGood = lowerIsBetter ? !isPositive : isPositive;
      deltaColor = isGood
          ? (isDark ? Colors.greenAccent : const Color(0xFF1E8E3E))
          : Colors.orangeAccent;
      final sign = isPositive ? "+" : "";
      deltaText = "$sign${delta.toStringAsFixed(1)}";
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: TextStyle(
                color: (isDark ? Colors.white38 : const Color(0xFF8E8E93)),
                fontSize: 9,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 1),
        Text(val,
            style: TextStyle(
                color: (isDark ? Colors.white : const Color(0xFF1C1C1E)),
                fontSize: 11,
                fontWeight: FontWeight.bold)),
        if (deltaText != null)
          Text(
            deltaText,
            style: TextStyle(
                color: deltaColor, fontSize: 9, fontWeight: FontWeight.w800),
          ),
      ],
    );
  }

  String _formatMedidaDate(String dateStr) {
    try {
      final parts = dateStr.split('-');
      if (parts.length == 3) {
        return "${parts[2]}/${parts[1]}/${parts[0]}";
      }
      return dateStr;
    } catch (e) {
      return dateStr;
    }
  }

  void _openAddMeasurementDialog(BuildContext context, TrackerProvider provider,
      BodyMeasurement? lastRef) {
    MeasurementFormSheet.show(
      context,
      accentColor: widget.accentColor,
      lastReference: lastRef,
      onSave: (m) {
        provider.addMeasurement(m);
        if (mounted) setState(() {});
      },
    );
  }

  void _openEditMeasurementDialog(
      BuildContext context,
      TrackerProvider provider,
      BodyMeasurement measurement,
      BodyMeasurement? prevRef) {
    MeasurementFormSheet.show(
      context,
      accentColor: widget.accentColor,
      existing: measurement,
      lastReference: prevRef,
      onSave: (m) {
        provider.updateMeasurement(m);
        if (mounted) setState(() {});
      },
    );
  }
}
