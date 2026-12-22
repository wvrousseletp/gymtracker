// ignore_for_file: prefer_const_constructors, use_build_context_synchronously, use_key_in_widget_constructors
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/routine_sharing_utils.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../providers/workout_provider.dart';
import '../utils/workout_starter.dart';
import '../providers/profile_provider.dart';
import '../models/exercise.dart';
import '../models/routine.dart';
import '../models/workout_log.dart';
import '../widgets/glass_card.dart';
import '../widgets/profile_avatar.dart';

import 'planner_screen.dart';
import 'exercise_hub_screen.dart';

String _getMeasurementTypeLabelStatic(MeasurementType type) {
  switch (type) {
    case MeasurementType.cardio:
      return 'Cardio (distância + tempo)';
    case MeasurementType.distance:
      return 'Distância';
    case MeasurementType.time:
      return 'Isometria';
    case MeasurementType.reps:
      return 'Repetições';
  }
}

class RoutinesScreen extends StatefulWidget {
  const RoutinesScreen({super.key});

  @override
  State<RoutinesScreen> createState() => _RoutinesScreenState();
}

class _RoutinesScreenState extends State<RoutinesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = context.select<ProfileProvider, Color>(
      (p) => ThemeUtils.getAdaptiveColor(
        p.currentProfile.colorAccent,
        isDark: isDark,
      ),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Container(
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
                Tab(height: 36, text: "Agenda"),
                Tab(height: 36, text: "Modelos"),
                Tab(height: 36, text: "Biblioteca"),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                const PlannerScreen(),
                RoutinesTab(accentColor: accentColor),
                LibraryTab(accentColor: accentColor),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Color _routineCategoryColor(String category, {required bool isDark}) {
  const darkPalette = [
    Color(0xFF38BDF8), // sky
    Color(0xFFA78BFA), // violet
    Color(0xFF34D399), // emerald
    Color(0xFFFB923C), // orange
    Color(0xFFF472B6), // pink
    Color(0xFFFACC15), // yellow
    Color(0xFF2DD4BF), // teal
  ];
  const lightPalette = [
    Color(0xFF0284C7),
    Color(0xFF7C3AED),
    Color(0xFF059669),
    Color(0xFFEA580C),
    Color(0xFFDB2777),
    Color(0xFFCA8A04),
    Color(0xFF0D9488),
  ];
  final hash = category.toLowerCase().codeUnits.fold<int>(0, (a, b) => a + b);
  final palette = isDark ? darkPalette : lightPalette;
  return palette[hash % palette.length];
}

// ==========================================
// 1. ROTINAS TAB
// ==========================================
class RoutinesTab extends StatefulWidget {
  final Color accentColor;
  const RoutinesTab({super.key, required this.accentColor});

  @override
  State<RoutinesTab> createState() => _RoutinesTabState();
}

class _RoutinesTabState extends State<RoutinesTab> {
  static const String _uncategorizedKey = '__sem_categoria__';

  /// null = Todos | _uncategorizedKey = Sem categoria | nome da categoria
  String? _selectedCategory;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _normalize(String input) {
    const withDiacritics = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
    const withoutDiacritics = 'aaaaaeeeeiiiiooooouuuucn';
    var res = input.toLowerCase();
    for (int i = 0; i < withDiacritics.length; i++) {
      res = res.replaceAll(withDiacritics[i], withoutDiacritics[i]);
    }
    return res;
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = widget.accentColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.select<WorkoutProvider, WorkoutProvider>((p) => p);
    final routines =
        context.select<WorkoutProvider, List<Routine>>((p) => p.routines);
    // Rebuild cards when library exercises, categories, or history change too.
    context.select<WorkoutProvider, List<LibraryExercise>>((p) => p.library);
    context.select<WorkoutProvider, List<String>>((p) => p.routineCategories);
    final history =
        context.select<WorkoutProvider, List<WorkoutLog>>((p) => p.history);

    final Map<String, DateTime> lastDoneByName = {};
    for (final log in history) {
      if (log.isRestDayLog) continue;
      final dt = DateTime.tryParse(log.date)?.toLocal();
      if (dt == null) continue;
      final key = log.name.trim().toLowerCase();
      if (key.isEmpty) continue;
      final prev = lastDoneByName[key];
      if (prev == null || dt.isAfter(prev)) {
        lastDoneByName[key] = dt;
      }
    }

    final categories = provider.allRoutineCategories;
    final uncategorizedCount = routines
        .where((r) => r.category == null || r.category!.trim().isEmpty)
        .length;

    // Se a categoria selecionada não existir mais, volta para "Todos"
    final String? effectiveCategory = (_selectedCategory != null &&
            _selectedCategory != _uncategorizedKey &&
            !categories.any(
                (c) => c.toLowerCase() == _selectedCategory!.toLowerCase()))
        ? null
        : _selectedCategory;

    final normalizedQuery = _normalize(_searchQuery.trim());
    final libById = {for (final l in provider.library) l.id: l};

    final filteredRoutines = routines.where((r) {
      if (effectiveCategory == _uncategorizedKey) {
        if (r.category != null && r.category!.trim().isNotEmpty) return false;
      } else if (effectiveCategory != null) {
        if ((r.category ?? '').trim().toLowerCase() !=
            effectiveCategory.toLowerCase()) {
          return false;
        }
      }
      if (normalizedQuery.isNotEmpty) {
        final matchesName = _normalize(r.name).contains(normalizedQuery);
        final matchesCat = r.category != null &&
            _normalize(r.category!).contains(normalizedQuery);
        final matchesEx = r.exercises.any((re) {
          final lib = libById[re.exerciseId];
          if (lib == null) return false;
          return _normalize(lib.name).contains(normalizedQuery) ||
              _normalize(lib.muscle).contains(normalizedQuery);
        });
        if (!matchesName && !matchesCat && !matchesEx) return false;
      }
      return true;
    }).toList();

    final rowCount = (filteredRoutines.length / 2).ceil();
    final initialCatForNew = (effectiveCategory != null &&
            effectiveCategory != _uncategorizedKey)
        ? effectiveCategory
        : null;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 92.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FloatingActionButton(
              heroTag: "importRoutineFAB",
              onPressed: () =>
                  _showImportRoutineDialog(context, provider, accentColor),
              backgroundColor:
                  isDark ? const Color(0xFF2C2C2E) : Colors.white,
              mini: true,
              child: Icon(
                Icons.download_rounded,
                color: isDark ? Colors.white : const Color(0xFF1C1C1E),
              ),
            ),
            const SizedBox(height: 12),
            FloatingActionButton(
              heroTag: "addRoutineFAB",
              onPressed: () {
                _openRoutineForm(
                  context,
                  provider,
                  null,
                  initialCategory: initialCatForNew,
                );
              },
              backgroundColor: accentColor,
              mini: true,
              child: Icon(
                Icons.add,
                color: accentColor.computeLuminance() > 0.5
                    ? Colors.black
                    : Colors.white,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Busca rápida
          if (routines.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  color: (isDark ? Colors.white : Colors.black)
                      .withOpacity(0.04),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: (isDark ? Colors.white : Colors.black)
                        .withOpacity(0.08),
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val),
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                    fontSize: 13,
                  ),
                  decoration: InputDecoration(
                    hintText: "Buscar modelo, músculo ou categoria...",
                    hintStyle: TextStyle(
                      color:
                          isDark ? Colors.white38 : const Color(0xFF8E8E93),
                      fontSize: 12.5,
                    ),
                    prefixIcon: Icon(
                      Icons.search,
                      color:
                          isDark ? Colors.white54 : const Color(0xFF6E6E73),
                      size: 18,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.close,
                              color: isDark
                                  ? Colors.white54
                                  : const Color(0xFF6E6E73),
                              size: 16,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ),

          // Barra horizontal de Categorias
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: [
                _buildCategoryFilterChip(
                  label: "Todos",
                  count: routines.length,
                  isSelected: effectiveCategory == null,
                  color: accentColor,
                  isDark: isDark,
                  onTap: () => setState(() => _selectedCategory = null),
                ),
                ...categories.map((cat) {
                  final count = routines
                      .where((r) =>
                          (r.category ?? '').trim().toLowerCase() ==
                          cat.toLowerCase())
                      .length;
                  final catColor =
                      _routineCategoryColor(cat, isDark: isDark);
                  final isSelected = effectiveCategory != null &&
                      effectiveCategory != _uncategorizedKey &&
                      effectiveCategory.toLowerCase() == cat.toLowerCase();
                  return _buildCategoryFilterChip(
                    label: cat,
                    count: count,
                    isSelected: isSelected,
                    color: catColor,
                    isDark: isDark,
                    showDot: true,
                    onTap: () => setState(() => _selectedCategory = cat),
                  );
                }),
                if (categories.isNotEmpty && uncategorizedCount > 0)
                  _buildCategoryFilterChip(
                    label: "Sem categoria",
                    count: uncategorizedCount,
                    isSelected: effectiveCategory == _uncategorizedKey,
                    color: isDark ? Colors.white70 : const Color(0xFF6E6E73),
                    isDark: isDark,
                    onTap: () =>
                        setState(() => _selectedCategory = _uncategorizedKey),
                  ),
                // Botão + Categoria
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _showCreateCategoryDialog(
                    context,
                    provider,
                    accentColor,
                    onCreated: (name) {
                      if (mounted) {
                        setState(() => _selectedCategory = name);
                      }
                    },
                  ),
                  child: Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(isDark ? 0.12 : 0.10),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: accentColor.withOpacity(0.4),
                        width: 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_rounded, size: 14, color: accentColor),
                        const SizedBox(width: 3),
                        Text(
                          "Categoria",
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
                // Botão Gerenciar Categorias
                if (categories.isNotEmpty)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _showManageCategoriesSheet(
                        context, provider, accentColor),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.white : Colors.black)
                            .withOpacity(0.05),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.10),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.tune_rounded,
                        size: 15,
                        color:
                            isDark ? Colors.white70 : const Color(0xFF48484A),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Grade de 2 colunas
          Expanded(
            child: routines.isEmpty
                ? Center(
                    child: Text(
                      "Nenhuma rotina criada.\nToque no botão + para adicionar.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark
                            ? Colors.white38
                            : const Color(0xFF8E8E93),
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  )
                : filteredRoutines.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.folder_open_rounded,
                                size: 34,
                                color: isDark
                                    ? Colors.white24
                                    : const Color(0xFFC7C7CC),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                "Nenhum modelo encontrado neste filtro.",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.white54
                                      : const Color(0xFF6E6E73),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextButton(
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {
                                    _searchQuery = '';
                                    _selectedCategory = null;
                                  });
                                },
                                child: Text(
                                  "Mostrar todos os modelos",
                                  style: TextStyle(
                                    color: accentColor,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        addAutomaticKeepAlives: false,
                        addRepaintBoundaries: false,
                        padding: const EdgeInsets.only(
                            left: 14, right: 14, top: 8, bottom: 136),
                        itemCount: rowCount,
                        itemBuilder: (context, rowIdx) {
                          final leftIdx = rowIdx * 2;
                          final rightIdx = leftIdx + 1;
                          final leftRoutine = filteredRoutines[leftIdx];
                          final rightRoutine =
                              rightIdx < filteredRoutines.length
                                  ? filteredRoutines[rightIdx]
                                  : null;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _buildRoutineCard(
                                      context,
                                      provider,
                                      leftRoutine,
                                      libById,
                                      lastDone: lastDoneByName[
                                          leftRoutine.name.trim().toLowerCase()],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: rightRoutine != null
                                        ? _buildRoutineCard(
                                            context,
                                            provider,
                                            rightRoutine,
                                            libById,
                                            lastDone: lastDoneByName[rightRoutine
                                                .name
                                                .trim()
                                                .toLowerCase()],
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryFilterChip({
    required String label,
    required int count,
    required bool isSelected,
    required Color color,
    required bool isDark,
    bool showDot = false,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withOpacity(isDark ? 0.22 : 0.14)
              : (isDark ? Colors.white : Colors.black).withOpacity(0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? color
                : (isDark ? Colors.white : Colors.black).withOpacity(0.08),
            width: isSelected ? 1.3 : 1.0,
          ),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDot) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              "$label ($count)",
              style: TextStyle(
                color: isSelected
                    ? color
                    : (isDark ? Colors.white70 : const Color(0xFF3C3C43)),
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatLastDone(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final doneDay = DateTime(dt.year, dt.month, dt.day);
    final diffDays = today.difference(doneDay).inDays;
    if (diffDays <= 0) return "Feito hoje";
    if (diffDays == 1) return "Feito ontem";
    if (diffDays < 7) return "Há $diffDays dias";
    final weeks = (diffDays / 7).floor();
    if (weeks < 5) return weeks == 1 ? "Há 1 sem." : "Há $weeks sem.";
    final months = (diffDays / 30).floor();
    return months == 1 ? "Há 1 mês" : "Há $months meses";
  }

  Widget _buildRoutineCard(
    BuildContext context,
    WorkoutProvider provider,
    Routine routine,
    Map<String, LibraryExercise> libById, {
    DateTime? lastDone,
  }) {
    final accentColor = widget.accentColor;

    // Calcular estimativa de tempo total do treino
    int totalSets = 0;
    int totalRestSec = 0;
    for (final ex in routine.exercises) {
      totalSets += ex.sets;
      final r = (ex.rest > 0) ? ex.rest : routine.defaultRest;
      totalRestSec += (ex.sets * r);
    }
    final totalSec = totalRestSec + (totalSets * 45); // ~45s por série
    final estimatedMins = (totalSec / 60).round().clamp(10, 180);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final mutedColor = isDark ? Colors.white54 : const Color(0xFF6E6E73);
    final resolvedExercises = routine.exercises.map((ex) {
      return libById[ex.exerciseId] ??
          LibraryExercise(
              id: '',
              name: 'Deletado',
              muscle: 'Desconhecido',
              measurementType: MeasurementType.reps);
    }).toList();
    final uniqueMuscles = resolvedExercises
        .map((e) => e.muscle)
        .where((m) => m.isNotEmpty && m != 'Desconhecido')
        .toSet()
        .toList();

    final hasCategory =
        routine.category != null && routine.category!.trim().isNotEmpty;
    final categoryColor = hasCategory
        ? _routineCategoryColor(routine.category!, isDark: isDark)
        : accentColor;
    final btnTextColor =
        accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openRoutineForm(context, provider, routine),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF18181C) : Colors.white,
          gradient: isDark
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    categoryColor.withOpacity(0.13),
                    const Color(0xFF141417),
                  ],
                )
              : null,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark
                ? categoryColor.withOpacity(0.24)
                : Colors.black.withOpacity(0.07),
            width: isDark ? 1.2 : 1.0,
          ),
          boxShadow: isDark
              ? [
                  BoxShadow(
                    color: categoryColor.withOpacity(0.04),
                    blurRadius: 10,
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.045),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Topo: Selo da Categoria + Ação Duplicar
              Row(
                children: [
                  Expanded(
                    child: hasCategory
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: categoryColor
                                    .withOpacity(isDark ? 0.18 : 0.12),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: categoryColor.withOpacity(0.35),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                routine.category!.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: categoryColor,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                          )
                        : Text(
                            "MODELO",
                            style: TextStyle(
                              color: mutedColor.withOpacity(0.7),
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                  ),
                  const SizedBox(width: 4),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      final clonedExercises = routine.exercises
                          .map((e) => RoutineExercise(
                                id: "e-${const Uuid().v4()}",
                                exerciseId: e.exerciseId,
                                sets: e.sets,
                                reps: e.reps,
                                rest: e.rest,
                                weight: e.weight,
                                weightsPerSet: e.weightsPerSet != null
                                    ? List.from(e.weightsPerSet!)
                                    : null,
                                repsPerSet: e.repsPerSet != null
                                    ? List.from(e.repsPerSet!)
                                    : null,
                                setTypes: e.setTypes != null
                                    ? List.from(e.setTypes!)
                                    : null,
                                rirPerSet: e.rirPerSet != null
                                    ? List.from(e.rirPerSet!)
                                    : null,
                                isCardio: e.isCardio,
                                allowCardioSets: e.allowCardioSets,
                                supersetId: e.supersetId,
                                supersetNoRest: e.supersetNoRest,
                                isUnilateral: e.isUnilateral,
                              ))
                          .toList();

                      provider.addRoutine(
                        "${routine.name} (Cópia)",
                        routine.defaultRest,
                        clonedExercises,
                        executionType: routine.executionType,
                        circuitCycles: routine.circuitCycles,
                        category: routine.category,
                      );

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            "Rotina '${routine.name} (Cópia)' criada!",
                            style: TextStyle(color: textColor),
                          ),
                          backgroundColor: isDark
                              ? const Color(0xFF1C1C1E)
                              : Colors.white,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.copy_rounded,
                        color: mutedColor,
                        size: 16,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // Nome da Rotina
              Text(
                routine.name.toUpperCase(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 5),

              // Todas as métricas mantidas de forma limpa para 2 colunas
              Text(
                "${routine.exercises.length} exerc. • $totalSets sér.",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor.withOpacity(0.68),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                "~$estimatedMins min • ${routine.defaultRest}s desc.",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: mutedColor,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (lastDone != null) ...[
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(
                      Icons.history_rounded,
                      size: 11,
                      color: categoryColor.withOpacity(0.85),
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        _formatLastDone(lastDone),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: categoryColor.withOpacity(0.9),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              // Tags de músculos
              if (uniqueMuscles.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    ...uniqueMuscles.take(2).map((muscle) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: accentColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          muscle.toUpperCase(),
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                          ),
                        ),
                      );
                    }),
                    if (uniqueMuscles.length > 2)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.06),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          "+${uniqueMuscles.length - 2}",
                          style: TextStyle(
                            color: mutedColor,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ],

              const SizedBox(height: 7),
              // Prévia dos exercícios
              Text(
                resolvedExercises.isEmpty
                    ? "Nenhum exercício."
                    : resolvedExercises.map((e) => e.name).join(" • "),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor.withOpacity(0.5),
                  fontSize: 10.5,
                  height: 1.25,
                  fontWeight: FontWeight.w500,
                  fontStyle: resolvedExercises.isEmpty
                      ? FontStyle.italic
                      : FontStyle.normal,
                ),
              ),

              const Spacer(),
              const SizedBox(height: 10),

              // Botão Iniciar compacto e reformulado
              SizedBox(
                width: double.infinity,
                height: 36,
                child: ElevatedButton.icon(
                  onPressed: () {
                    HapticFeedback.mediumImpact();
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
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Treino '${routine.name}' iniciado!"),
                        backgroundColor: accentColor,
                      ),
                    );
                  },
                  icon: Icon(Icons.play_arrow_rounded,
                      color: btnTextColor, size: 18),
                  label: Text(
                    "Iniciar",
                    style: TextStyle(
                      color: btnTextColor,
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                      letterSpacing: 0.3,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accentColor,
                    foregroundColor: btnTextColor,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCreateCategoryDialog(
    BuildContext context,
    WorkoutProvider provider,
    Color accentColor, {
    void Function(String name)? onCreated,
  }) {
    final ctrl = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: (isDark ? Colors.white : Colors.black).withOpacity(0.08),
          ),
        ),
        title: Text(
          "Nova Categoria",
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF1C1C1E),
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF1C1C1E),
          ),
          decoration: InputDecoration(
            hintText: "Ex: Hipertrofia, Casa, Viagem...",
            hintStyle: TextStyle(
              color: isDark ? Colors.white30 : const Color(0xFFAEAEB2),
            ),
            filled: true,
            fillColor: (isDark ? Colors.white : Colors.black).withOpacity(0.05),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
          onSubmitted: (_) {
            final created = provider.addRoutineCategory(ctrl.text);
            if (created != null) {
              Navigator.pop(dCtx);
              onCreated?.call(created);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: Text(
              "Cancelar",
              style: TextStyle(
                color: isDark ? Colors.white54 : const Color(0xFF6E6E73),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              final created = provider.addRoutineCategory(ctrl.text);
              if (created != null) {
                Navigator.pop(dCtx);
                onCreated?.call(created);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: accentColor,
              foregroundColor: accentColor.computeLuminance() > 0.5
                  ? Colors.black
                  : Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              elevation: 0,
            ),
            child: const Text("Criar",
                style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }

  void _showManageCategoriesSheet(
    BuildContext context,
    WorkoutProvider provider,
    Color accentColor,
  ) {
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
            final cats = provider.allRoutineCategories;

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
                          Icon(Icons.folder_special_rounded,
                              color: accentColor, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Gerenciar Categorias",
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetCtx),
                            icon: Icon(Icons.close_rounded,
                                color: muted, size: 20),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Arraste para ordenar as abas, ou crie, renomeie e remova categorias. Excluir não apaga seus modelos.",
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      if (cats.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            "Nenhuma categoria criada ainda.",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: muted, fontStyle: FontStyle.italic),
                          ),
                        )
                      else
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight:
                                MediaQuery.of(ctx).size.height * 0.42,
                          ),
                          child: ReorderableListView.builder(
                            shrinkWrap: true,
                            buildDefaultDragHandles: false,
                            itemCount: cats.length,
                            onReorder: (oldIndex, newIndex) {
                              HapticFeedback.selectionClick();
                              provider.reorderRoutineCategories(
                                  oldIndex, newIndex);
                              setSheetState(() {});
                            },
                            itemBuilder: (_, i) {
                              final cat = cats[i];
                              final catColor = _routineCategoryColor(cat,
                                  isDark: isDark);
                              final count = provider.routines
                                  .where((r) =>
                                      (r.category ?? '')
                                          .trim()
                                          .toLowerCase() ==
                                      cat.toLowerCase())
                                  .length;
                              return Container(
                                key: ValueKey("cat_${cat.toLowerCase()}"),
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: (isDark ? Colors.white : Colors.black)
                                      .withOpacity(0.04),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color:
                                        (isDark ? Colors.white : Colors.black)
                                            .withOpacity(0.07),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    ReorderableDragStartListener(
                                      index: i,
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
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: catColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            cat,
                                            style: TextStyle(
                                              color: textPrimary,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          Text(
                                            "$count ${count == 1 ? 'modelo' : 'modelos'}",
                                            style: TextStyle(
                                                color: muted, fontSize: 11),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: "Renomear",
                                      icon: Icon(Icons.edit_outlined,
                                          color: muted, size: 18),
                                      onPressed: () {
                                        final renameCtrl =
                                            TextEditingController(text: cat);
                                        showDialog(
                                          context: ctx,
                                          builder: (rCtx) => AlertDialog(
                                            backgroundColor: isDark
                                                ? const Color(0xFF1C1C1E)
                                                : Colors.white,
                                            title: Text(
                                              "Renomear categoria",
                                              style: TextStyle(
                                                color: textPrimary,
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            content: TextField(
                                              controller: renameCtrl,
                                              autofocus: true,
                                              textCapitalization:
                                                  TextCapitalization.words,
                                              style: TextStyle(
                                                  color: textPrimary),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(rCtx),
                                                child: Text("Cancelar",
                                                    style: TextStyle(
                                                        color: muted)),
                                              ),
                                              TextButton(
                                                onPressed: () {
                                                  final newName =
                                                      renameCtrl.text.trim();
                                                  if (provider
                                                      .renameRoutineCategory(
                                                          cat, newName)) {
                                                    if (_selectedCategory
                                                            ?.toLowerCase() ==
                                                        cat.toLowerCase()) {
                                                      setState(() =>
                                                          _selectedCategory =
                                                              newName);
                                                    }
                                                    setSheetState(() {});
                                                    Navigator.pop(rCtx);
                                                  }
                                                },
                                                child: Text(
                                                  "Salvar",
                                                  style: TextStyle(
                                                    color: accentColor,
                                                    fontWeight:
                                                        FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                    IconButton(
                                      tooltip: "Excluir",
                                      icon: const Icon(Icons.delete_outline,
                                          color: Colors.redAccent, size: 18),
                                      onPressed: () {
                                        provider.deleteRoutineCategory(cat);
                                        if (_selectedCategory?.toLowerCase() ==
                                            cat.toLowerCase()) {
                                          setState(
                                              () => _selectedCategory = null);
                                        }
                                        setSheetState(() {});
                                      },
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: () {
                          _showCreateCategoryDialog(
                            ctx,
                            provider,
                            accentColor,
                            onCreated: (_) => setSheetState(() {}),
                          );
                        },
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text(
                          "Nova Categoria",
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accentColor,
                          foregroundColor: accentColor.computeLuminance() > 0.5
                              ? Colors.black
                              : Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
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

  void _openRoutineForm(
    BuildContext context,
    WorkoutProvider provider,
    Routine? existing, {
    String? initialCategory,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(0.4),
      isScrollControlled: true,
      enableDrag: false,
      isDismissible: false,
      // Own ScaffoldMessenger so feedback (e.g. "código copiado", validation
      // errors) shows on top of the sheet instead of hidden behind it.
      builder: (context) => ScaffoldMessenger(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          resizeToAvoidBottomInset: false,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: RoutineFormSheet(
              provider: provider,
              existing: existing,
              initialCategory: initialCategory,
            ),
          ),
        ),
      ),
    );
  }

  void _showImportRoutineDialog(
      BuildContext context, WorkoutProvider provider, Color accentColor) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        child: GlassCard(
          useBlur: true,
          borderColor: (Theme.of(context).brightness == Brightness.dark
                  ? Colors.white
                  : Colors.black)
              .withOpacity(0.08),
          borderRadius: 20,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "Importar Rotina",
                style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark
                        ? Colors.white
                        : Color(0xFF1C1C1E)),
                    fontWeight: FontWeight.w800,
                    fontSize: 18),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: controller,
                style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark
                        ? Colors.white
                        : Color(0xFF1C1C1E))),
                decoration: InputDecoration(
                  hintText: "Cole o código da rotina aqui",
                  hintStyle: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark
                          ? Colors.white30
                          : const Color(0xFFAEAEB2))),
                  filled: true,
                  fillColor: (Theme.of(context).brightness == Brightness.dark
                          ? Colors.white
                          : Colors.black)
                      .withOpacity(0.05),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    child: Text("Cancelar",
                        style: TextStyle(
                            color: (Theme.of(context).brightness ==
                                    Brightness.dark
                                ? Colors.white54
                                : Color(0xFF6E6E73)),
                            fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () async {
                      final code = controller.text.trim();
                      if (code.isEmpty) return;

                      final sharedData =
                          RoutineSharingUtils.decodeRoutine(code);
                      if (sharedData != null) {
                        final routine = sharedData.routine;
                        final updatedExercises = <RoutineExercise>[];

                        for (final re in routine.exercises) {
                          final def = sharedData.exerciseDefinitions
                              .where((d) => d.id == re.exerciseId)
                              .firstOrNull;
                          String targetId = re.exerciseId;

                          final existingInLib = provider.library
                              .where((l) =>
                                  l.id == re.exerciseId ||
                                  (def != null &&
                                      l.name.trim().toLowerCase() ==
                                          def.name.trim().toLowerCase()))
                              .firstOrNull;

                          if (existingInLib != null) {
                            targetId = existingInLib.id;
                          } else if (def != null) {
                            provider.addLibraryExercise(
                              def.name,
                              def.muscle,
                              measurementTypeToString(def.measurementType),
                              def.notes,
                              def.executionType,
                            );
                            targetId = provider.library.last.id;
                          }

                          updatedExercises.add(RoutineExercise(
                            id: re.id,
                            exerciseId: targetId,
                            sets: re.sets,
                            reps: re.reps,
                            rest: re.rest,
                            weight: re.weight,
                            weightsPerSet: re.weightsPerSet,
                            repsPerSet: re.repsPerSet,
                            setTypes: re.setTypes,
                            rirPerSet: re.rirPerSet,
                            isCardio: re.isCardio,
                            allowCardioSets: re.allowCardioSets,
                            supersetId: re.supersetId,
                            supersetNoRest: re.supersetNoRest,
                            isUnilateral: re.isUnilateral,
                          ));
                        }

                        provider.addRoutine(
                          routine.name,
                          routine.defaultRest,
                          updatedExercises,
                          executionType: routine.executionType,
                          circuitCycles: routine.circuitCycles,
                          category: routine.category,
                        );
                        Navigator.pop(dialogCtx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                  "Rotina '${routine.name}' importada com sucesso!"),
                              backgroundColor: accentColor,
                            ),
                          );
                        }
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text("Código inválido."),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text("Importar",
                        style: TextStyle(fontWeight: FontWeight.w900)),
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

// FORMULÁRIO DE ROTINA (SHEET)
class RoutineFormSheet extends StatefulWidget {
  final WorkoutProvider provider;
  final Routine? existing;
  final String? initialCategory;

  const RoutineFormSheet({
    super.key,
    required this.provider,
    this.existing,
    this.initialCategory,
  });

  @override
  State<RoutineFormSheet> createState() => _RoutineFormSheetState();
}

class _RoutineFormSheetState extends State<RoutineFormSheet> {

RoutineExercise _cloneEx(RoutineExercise ex, String? newSupersetId) {
  return newSupersetId == null
      ? ex.copyWith(clearSupersetId: true)
      : ex.copyWith(supersetId: newSupersetId);
}

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _restController = TextEditingController(text: "60");
  final _scrollController = ScrollController();

  List<RoutineExercise> _exercises = [];
  final Set<String> _expandedExerciseIds = {};
  RoutineExecutionType _executionType = RoutineExecutionType.standard;
  int _circuitCycles = 3;
  String? _selectedCategory;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      _nameController.text = widget.existing!.name;
      _restController.text = widget.existing!.defaultRest.toString();
      final seenIds = <String>{};
      _exercises = widget.existing!.exercises.map((e) {
        if (e.id.isEmpty || !seenIds.add(e.id)) {
          final freshId = "e-${const Uuid().v4()}";
          seenIds.add(freshId);
          return RoutineExercise(
            id: freshId,
            exerciseId: e.exerciseId,
            sets: e.sets,
            reps: e.reps,
            rest: e.rest,
            weight: e.weight,
            weightsPerSet:
                e.weightsPerSet != null ? List.from(e.weightsPerSet!) : null,
            repsPerSet: e.repsPerSet != null ? List.from(e.repsPerSet!) : null,
            setTypes: e.setTypes != null ? List.from(e.setTypes!) : null,
            rirPerSet: e.rirPerSet != null ? List.from(e.rirPerSet!) : null,
            isCardio: e.isCardio,
            allowCardioSets: e.allowCardioSets,
            supersetId: e.supersetId,
            supersetNoRest: e.supersetNoRest,
            isUnilateral: e.isUnilateral,
          );
        }
        return e;
      }).toList();
      _executionType = widget.existing!.executionType;
      _circuitCycles = widget.existing!.circuitCycles;
      _selectedCategory = widget.existing!.category;
    } else {
      _selectedCategory = widget.initialCategory;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _restController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final library = widget.provider.library;
    final accentColor = ThemeUtils.getAdaptiveColor(
        Provider.of<ProfileProvider>(context, listen: false)
            .currentProfile
            .colorAccent,
        isDark: isDark);

    // Ordena biblioteca de exercícios para seleção
    final sortedLibrary = List<LibraryExercise>.from(library)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            height: MediaQuery.of(context).size.height * 0.88,
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xff0d0d0f).withOpacity(0.92)
                  : Colors.white.withOpacity(0.96),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(
                  color: (isDark ? Colors.white : Colors.black)
                      .withOpacity(0.08),
                  width: 1.5),
            ),
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 8,
              bottom: MediaQuery.of(context).viewInsets.bottom > 0
                  ? MediaQuery.of(context).viewInsets.bottom + 12
                  : MediaQuery.of(context).padding.bottom + 20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      widget.existing == null ? "Nova Rotina" : "Editar Rotina",
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                          letterSpacing: -0.3),
                    ),
                    Row(
                      children: [
                        if (widget.existing != null)
                          IconButton(
                            icon: const Icon(Icons.share_outlined,
                                color: Colors.blueAccent, size: 20),
                            onPressed: () {
                              final encoded = RoutineSharingUtils.encodeRoutine(widget.existing!, widget.provider.library);
                              Clipboard.setData(ClipboardData(text: encoded));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Código da rotina copiado!"),
                                  backgroundColor: Colors.blueAccent,
                                ),
                              );
                            },
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.blueAccent.withOpacity(0.1),
                              padding: const EdgeInsets.all(6),
                            ),
                          ),
                        if (widget.existing != null) const SizedBox(width: 8),
                        if (widget.existing != null)
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.redAccent, size: 20),
                            onPressed: () {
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          "Excluir Rotina?",
                                          style: TextStyle(
                                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                                              fontWeight: FontWeight.w800,
                                              fontSize: 16),
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          "Tem certeza que deseja excluir '${widget.existing!.name}'?",
                                          style: TextStyle(
                                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Color(0xFF3C3C43)),
                                              fontSize: 13,
                                              height: 1.4),
                                        ),
                                        const SizedBox(height: 20),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dialogCtx),
                                              child: Text("Cancelar",
                                                  style: TextStyle(
                                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Color(0xFF6E6E73)),
                                                      fontWeight:
                                                          FontWeight.bold)),
                                            ),
                                            const SizedBox(width: 8),
                                            ElevatedButton(
                                              onPressed: () {
                                                widget.provider.deleteRoutine(
                                                    widget.existing!.id);
                                                Navigator.pop(dialogCtx);
                                                Navigator.pop(
                                                    context); // Close the sheet
                                              },
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    Colors.redAccent,
                                                foregroundColor: Colors.white,
                                                shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12)),
                                              ),
                                              child: const Text("Excluir",
                                                  style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold)),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                            style: IconButton.styleFrom(
                              backgroundColor:
                                  Colors.redAccent.withOpacity(0.1),
                              padding: const EdgeInsets.all(6),
                            ),
                          ),
                        if (widget.existing != null) const SizedBox(width: 8),
                        IconButton(
                          icon: Icon(Icons.close_rounded,
                              color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                              size: 22),
                          onPressed: () => Navigator.pop(context),
                          style: IconButton.styleFrom(
                            backgroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                            padding: const EdgeInsets.all(6),
                            minimumSize: const Size(36, 36),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                Expanded(
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Form(
                          key: _formKey,
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  controller: _nameController,
                                  style: TextStyle(
                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600),
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.06),
                                    labelText: "Nome da Rotina",
                                    labelStyle: TextStyle(
                                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)).withOpacity(0.4),
                                        fontSize: 12),
                                    floatingLabelStyle: TextStyle(
                                        color: accentColor,
                                        fontWeight: FontWeight.w800),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      borderSide: BorderSide.none,
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      borderSide: BorderSide(
                                          color: accentColor, width: 1.5),
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 14),
                                  ),
                                  validator: (value) =>
                                      (value == null || value.trim().isEmpty)
                                          ? "Obrigatório"
                                          : null,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  controller: _restController,
                                  keyboardType: TextInputType.number,
                                  style: TextStyle(
                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600),
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.06),
                                    labelText: "Descanso (s)",
                                    labelStyle: TextStyle(
                                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)).withOpacity(0.4),
                                        fontSize: 12),
                                    floatingLabelStyle: TextStyle(
                                        color: accentColor,
                                        fontWeight: FontWeight.w800),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      borderSide: BorderSide.none,
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      borderSide: BorderSide(
                                          color: accentColor, width: 1.5),
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 14),
                                  ),
                                  validator: (value) => (value == null ||
                                          int.tryParse(value) == null)
                                      ? "Inválido"
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Seletor de Categoria
                        Builder(builder: (context) {
                          final categories =
                              widget.provider.allRoutineCategories;
                          final muted = isDark
                              ? Colors.white60
                              : const Color(0xFF6E6E73);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Categoria",
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.white70
                                      : const Color(0xFF3C3C43),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.1,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() => _selectedCategory = null);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: _selectedCategory == null
                                            ? accentColor.withOpacity(0.18)
                                            : (isDark
                                                    ? Colors.white
                                                    : Colors.black)
                                                .withOpacity(0.05),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: _selectedCategory == null
                                              ? accentColor
                                              : (isDark
                                                      ? Colors.white
                                                      : Colors.black)
                                                  .withOpacity(0.08),
                                        ),
                                      ),
                                      child: Text(
                                        "Sem categoria",
                                        style: TextStyle(
                                          color: _selectedCategory == null
                                              ? accentColor
                                              : muted,
                                          fontSize: 11,
                                          fontWeight: _selectedCategory == null
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                  ...categories.map((cat) {
                                    final selected =
                                        _selectedCategory?.toLowerCase() ==
                                            cat.toLowerCase();
                                    final catColor = _routineCategoryColor(cat,
                                        isDark: isDark);
                                    return GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        setState(() => _selectedCategory = cat);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? catColor.withOpacity(
                                                  isDark ? 0.22 : 0.14)
                                              : (isDark
                                                      ? Colors.white
                                                      : Colors.black)
                                                  .withOpacity(0.05),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: selected
                                                ? catColor
                                                : (isDark
                                                        ? Colors.white
                                                        : Colors.black)
                                                    .withOpacity(0.08),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 6,
                                              height: 6,
                                              decoration: BoxDecoration(
                                                color: catColor,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              cat,
                                              style: TextStyle(
                                                color: selected
                                                    ? catColor
                                                    : muted,
                                                fontSize: 11,
                                                fontWeight: selected
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      final ctrl = TextEditingController();
                                      showDialog(
                                        context: context,
                                        builder: (dCtx) => AlertDialog(
                                          backgroundColor: isDark
                                              ? const Color(0xFF1C1C1E)
                                              : Colors.white,
                                          title: Text(
                                            "Nova Categoria",
                                            style: TextStyle(
                                              color: isDark
                                                  ? Colors.white
                                                  : const Color(0xFF1C1C1E),
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          content: TextField(
                                            controller: ctrl,
                                            autofocus: true,
                                            textCapitalization:
                                                TextCapitalization.words,
                                            style: TextStyle(
                                              color: isDark
                                                  ? Colors.white
                                                  : const Color(0xFF1C1C1E),
                                            ),
                                            decoration: InputDecoration(
                                              hintText:
                                                  "Ex: Hipertrofia, Casa...",
                                              hintStyle: TextStyle(
                                                color: isDark
                                                    ? Colors.white30
                                                    : const Color(0xFFAEAEB2),
                                              ),
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dCtx),
                                              child: Text("Cancelar",
                                                  style:
                                                      TextStyle(color: muted)),
                                            ),
                                            TextButton(
                                              onPressed: () {
                                                final created = widget.provider
                                                    .addRoutineCategory(
                                                        ctrl.text);
                                                if (created != null) {
                                                  setState(() =>
                                                      _selectedCategory =
                                                          created);
                                                  Navigator.pop(dCtx);
                                                }
                                              },
                                              child: Text(
                                                "Criar",
                                                style: TextStyle(
                                                  color: accentColor,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: accentColor.withOpacity(0.10),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                            color:
                                                accentColor.withOpacity(0.35)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.add_rounded,
                                              size: 13, color: accentColor),
                                          const SizedBox(width: 3),
                                          Text(
                                            "Nova",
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
                                ],
                              ),
                            ],
                          );
                        }),
                        const SizedBox(height: 14),
                        // Type Selection
                        Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _executionType = RoutineExecutionType.standard);
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  decoration: BoxDecoration(
                                    color: _executionType == RoutineExecutionType.standard ? accentColor.withOpacity(0.2) : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: _executionType == RoutineExecutionType.standard ? accentColor : Colors.transparent,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      "Padrão",
                                      style: TextStyle(
                                        color: _executionType == RoutineExecutionType.standard ? accentColor : (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _executionType = RoutineExecutionType.circuit);
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  decoration: BoxDecoration(
                                    color: _executionType == RoutineExecutionType.circuit ? accentColor.withOpacity(0.2) : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: _executionType == RoutineExecutionType.circuit ? accentColor : Colors.transparent,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      "Ciclo",
                                      style: TextStyle(
                                        color: _executionType == RoutineExecutionType.circuit ? accentColor : (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_executionType == RoutineExecutionType.circuit) ...[
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                "Quantidade de Ciclos",
                                style: TextStyle(
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Color(0xFF3C3C43)),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2),
                              ),
                              Row(
                                children: [
                                  IconButton(
                                    onPressed: () {
                                      if (_circuitCycles > 1) {
                                        setState(() => _circuitCycles--);
                                      }
                                    },
                                    icon: Icon(Icons.remove_circle_outline, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73))),
                                  ),
                                  Text(
                                    _circuitCycles.toString(),
                                    style: TextStyle(
                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () {
                                      setState(() => _circuitCycles++);
                                    },
                                    icon: Icon(Icons.add_circle_outline, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73))),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Exercícios",
                              style: TextStyle(
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Color(0xFF3C3C43)),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2),
                            ),
                            if (_exercises.isNotEmpty)
                              Text(
                                "${_exercises.length} ${_exercises.length == 1 ? 'exercício' : 'exercícios'}",
                                style: TextStyle(
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)).withOpacity(0.4),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Lista de exercícios adicionados na rotina
                        if (_exercises.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 40),
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.fitness_center,
                                      size: 36,
                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)).withOpacity(0.15)),
                                  const SizedBox(height: 8),
                                  Text(
                                    "Nenhum exercício adicionado ainda.\nToque no botão abaixo para adicionar.",
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)).withOpacity(0.35),
                                        fontSize: 12,
                                        height: 1.4,
                                        fontStyle: FontStyle.italic),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          ReorderableListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            buildDefaultDragHandles: false,
                            itemCount: _exercises.length,
                            onReorder: (oldIndex, newIndex) {
                              setState(() {
                                if (newIndex > oldIndex) newIndex -= 1;
                                final item = _exercises.removeAt(oldIndex);
                                _exercises.insert(newIndex, item);
                              });
                            },
                            itemBuilder: (context, idx) {
                              final ex = _exercises[idx];
                              final ref = library.firstWhere(
                                (l) => l.id == ex.exerciseId,
                                orElse: () => LibraryExercise(
                                    id: '',
                                    name: 'Deletado',
                                    muscle: '',
                                    measurementType: MeasurementType.reps),
                              );
                              final isCardio = ref.measurementType ==
                                      MeasurementType.cardio ||
                                  ref.measurementType ==
                                      MeasurementType.distance;
                              final isExpanded =
                                  _expandedExerciseIds.contains(ex.id);
                              final hasSuperset = ex.supersetId != null &&
                                  ex.supersetId!.isNotEmpty;
                              final textPrimary = isDark
                                  ? Colors.white
                                  : const Color(0xFF1C1C1E);
                              final textMuted = isDark
                                  ? Colors.white54
                                  : const Color(0xFF6E6E73);

                              final weightStr = ex.weight > 0
                                  ? ' • ${ex.weight % 1 == 0 ? ex.weight.toInt() : ex.weight} kg'
                                  : '';
                              final summaryText = isCardio
                                  ? (ex.allowCardioSets
                                      ? '${ex.sets} × ${ex.reps} min • ${ex.rest}s'
                                      : '${ex.reps > 0 ? ex.reps : 30} min')
                                  : (ref.measurementType == MeasurementType.time
                                      ? '${ex.sets} × ${ex.reps}s • ${ex.rest}s'
                                      : '${ex.sets} × ${ex.reps}$weightStr • ${ex.rest}s');

                              final cardWidget = Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withOpacity(0.03)
                                      : Colors.black.withOpacity(0.025),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: hasSuperset
                                        ? accentColor.withOpacity(0.45)
                                        : accentColor.withOpacity(0.12),
                                    width: hasSuperset ? 1.5 : 1.0,
                                  ),
                                ),
                                child: IntrinsicHeight(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (hasSuperset)
                                        Container(
                                          width: 4,
                                          decoration: BoxDecoration(
                                            color: accentColor,
                                            borderRadius:
                                                const BorderRadius.horizontal(
                                              left: Radius.circular(18),
                                            ),
                                          ),
                                        ),
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.all(14),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  ReorderableDragStartListener(
                                                    index: idx,
                                                    child: Padding(
                                                      padding: const EdgeInsets
                                                          .fromLTRB(0, 6, 8, 6),
                                                      child: Icon(
                                                        Icons
                                                            .drag_indicator_rounded,
                                                        color: textMuted,
                                                        size: 20,
                                                      ),
                                                    ),
                                                  ),
                                                  Expanded(
                                                    child: GestureDetector(
                                                      behavior:
                                                          HitTestBehavior.opaque,
                                                      onTap: () {
                                                        HapticFeedback
                                                            .selectionClick();
                                                        setState(() {
                                                          if (isExpanded) {
                                                            _expandedExerciseIds
                                                                .remove(ex.id);
                                                          } else {
                                                            _expandedExerciseIds
                                                                .add(ex.id);
                                                          }
                                                        });
                                                      },
                                                      child: Padding(
                                                        padding: const EdgeInsets
                                                            .symmetric(
                                                            vertical: 2),
                                                        child: Row(
                                                          children: [
                                                            Expanded(
                                                              child: Column(
                                                                crossAxisAlignment:
                                                                    CrossAxisAlignment
                                                                        .start,
                                                                children: [
                                                                  Row(
                                                                    children: [
                                                                      Flexible(
                                                                        child:
                                                                            Text(
                                                                          ref.name,
                                                                          style:
                                                                              TextStyle(
                                                                            color:
                                                                                textPrimary,
                                                                            fontWeight:
                                                                                FontWeight.w800,
                                                                            fontSize:
                                                                                14,
                                                                            letterSpacing:
                                                                                -0.1,
                                                                          ),
                                                                          maxLines:
                                                                              1,
                                                                          overflow:
                                                                              TextOverflow.ellipsis,
                                                                        ),
                                                                      ),
                                                                      if (hasSuperset) ...[
                                                                        const SizedBox(
                                                                            width:
                                                                                6),
                                                                        Container(
                                                                          padding: const EdgeInsets
                                                                              .symmetric(
                                                                              horizontal:
                                                                                  6,
                                                                              vertical:
                                                                                  2),
                                                                          decoration:
                                                                              BoxDecoration(
                                                                            color: accentColor
                                                                                .withOpacity(0.16),
                                                                            borderRadius:
                                                                                BorderRadius.circular(6),
                                                                          ),
                                                                          child:
                                                                              Text(
                                                                            "SUPERSET",
                                                                            style:
                                                                                TextStyle(
                                                                              color: accentColor,
                                                                              fontSize: 9,
                                                                              fontWeight: FontWeight.w900,
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ],
                                                                    ],
                                                                  ),
                                                                  const SizedBox(
                                                                      height: 3),
                                                                  Text(
                                                                    "${ref.muscle} • $summaryText",
                                                                    style:
                                                                        TextStyle(
                                                                      color:
                                                                          textMuted,
                                                                      fontSize:
                                                                          11.5,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w500,
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                                width: 4),
                                                            Icon(
                                                              isExpanded
                                                                  ? Icons
                                                                      .expand_less
                                                                  : Icons
                                                                      .expand_more,
                                                              color: textMuted,
                                                              size: 20,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  if ((!isCardio ||
                                                          ex.allowCardioSets) &&
                                                      _executionType !=
                                                          RoutineExecutionType
                                                              .circuit) ...[
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      decoration: BoxDecoration(
                                                        color: isDark
                                                            ? Colors.white
                                                                .withOpacity(
                                                                    0.06)
                                                            : Colors.black
                                                                .withOpacity(
                                                                    0.06),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          GestureDetector(
                                                            behavior:
                                                                HitTestBehavior
                                                                    .opaque,
                                                            onTap: ex.sets > 1
                                                                ? () {
                                                                    HapticFeedback
                                                                        .selectionClick();
                                                                    _updateExerciseField(
                                                                        idx,
                                                                        sets: ex.sets -
                                                                            1);
                                                                  }
                                                                : null,
                                                            child: Padding(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                      horizontal:
                                                                          8,
                                                                      vertical:
                                                                          8),
                                                              child: Icon(
                                                                Icons.remove,
                                                                size: 15,
                                                                color: ex.sets >
                                                                        1
                                                                    ? textPrimary
                                                                    : textMuted
                                                                        .withOpacity(
                                                                            0.35),
                                                              ),
                                                            ),
                                                          ),
                                                          Text(
                                                            "${ex.sets}s",
                                                            style: TextStyle(
                                                              color: textPrimary,
                                                              fontSize: 12,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                          ),
                                                          GestureDetector(
                                                            behavior:
                                                                HitTestBehavior
                                                                    .opaque,
                                                            onTap: () {
                                                              HapticFeedback
                                                                  .selectionClick();
                                                              _updateExerciseField(
                                                                  idx,
                                                                  sets: ex.sets +
                                                                      1);
                                                            },
                                                            child: Padding(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                      horizontal:
                                                                          8,
                                                                      vertical:
                                                                          8),
                                                              child: Icon(
                                                                Icons.add,
                                                                size: 15,
                                                                color:
                                                                    textPrimary,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                  const SizedBox(width: 6),
                                                  GestureDetector(
                                                    behavior:
                                                        HitTestBehavior.opaque,
                                                    onTap: () {
                                                      HapticFeedback
                                                          .selectionClick();
                                                      setState(() {
                                                        _expandedExerciseIds
                                                            .remove(ex.id);
                                                        _exercises
                                                            .removeAt(idx);
                                                      });
                                                    },
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.all(
                                                              7),
                                                      decoration: BoxDecoration(
                                                        color: Colors.redAccent
                                                            .withOpacity(0.12),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(9),
                                                      ),
                                                      child: const Icon(
                                                        Icons.close_rounded,
                                                        color: Colors.redAccent,
                                                        size: 16,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (isExpanded) ...[
                                                const SizedBox(height: 12),
                                                // Cardio mode toggle
                                                if (isCardio) ...[
                                                  Row(
                                                    children: [
                                                      Expanded(
                                                        child: GestureDetector(
                                                          behavior:
                                                              HitTestBehavior
                                                                  .opaque,
                                                          onTap: () {
                                                            HapticFeedback
                                                                .selectionClick();
                                                            setState(() {
                                                              _exercises[idx] =
                                                                  _exercises[idx].copyWith(
                                                                sets: 1,
                                                                isCardio: true,
                                                                allowCardioSets: false,
                                                              );
                                                            });
                                                          },
                                                          child: Container(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                                    vertical:
                                                                        10),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: !ex
                                                                      .allowCardioSets
                                                                  ? accentColor
                                                                      .withOpacity(
                                                                          0.15)
                                                                  : (isDark
                                                                          ? Colors.white
                                                                          : Colors.black)
                                                                      .withOpacity(
                                                                          0.04),
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          8),
                                                              border:
                                                                  Border.all(
                                                                color: !ex
                                                                        .allowCardioSets
                                                                    ? accentColor
                                                                        .withOpacity(
                                                                            0.5)
                                                                    : (isDark
                                                                            ? Colors.white
                                                                            : Colors.black)
                                                                        .withOpacity(
                                                                            0.08),
                                                              ),
                                                            ),
                                                            child: Text(
                                                              "Sessão Única",
                                                              textAlign:
                                                                  TextAlign
                                                                      .center,
                                                              style: TextStyle(
                                                                color: !ex
                                                                        .allowCardioSets
                                                                    ? accentColor
                                                                    : textMuted,
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Expanded(
                                                        child: GestureDetector(
                                                          behavior:
                                                              HitTestBehavior
                                                                  .opaque,
                                                          onTap: () {
                                                            HapticFeedback
                                                                .selectionClick();
                                                            setState(() {
                                                              _exercises[idx] =
                                                                  _exercises[idx].copyWith(
                                                                sets: ex.sets > 1 ? ex.sets : 3,
                                                                isCardio: true,
                                                                allowCardioSets: true,
                                                              );
                                                            });
                                                          },
                                                          child: Container(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                                    vertical:
                                                                        10),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: ex
                                                                      .allowCardioSets
                                                                  ? accentColor
                                                                      .withOpacity(
                                                                          0.15)
                                                                  : (isDark
                                                                          ? Colors.white
                                                                          : Colors.black)
                                                                      .withOpacity(
                                                                          0.04),
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          8),
                                                              border:
                                                                  Border.all(
                                                                color: ex
                                                                        .allowCardioSets
                                                                    ? accentColor
                                                                        .withOpacity(
                                                                            0.5)
                                                                    : (isDark
                                                                            ? Colors.white
                                                                            : Colors.black)
                                                                        .withOpacity(
                                                                            0.08),
                                                              ),
                                                            ),
                                                            child: Text(
                                                              "Múltiplas Séries (HIIT)",
                                                              textAlign:
                                                                  TextAlign
                                                                      .center,
                                                              style: TextStyle(
                                                                color: ex
                                                                        .allowCardioSets
                                                                    ? accentColor
                                                                    : textMuted,
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 8),
                                                ],
                                                Row(
                                                  children: [
                                                    if ((!isCardio ||
                                                            ex
                                                                .allowCardioSets) &&
                                                        _executionType !=
                                                            RoutineExecutionType
                                                                .circuit)
                                                      Expanded(
                                                        child: _buildInputRow(
                                                          label: "Séries",
                                                          value: ex.sets
                                                              .toString(),
                                                          onChanged: (val) {
                                                            _updateExerciseField(
                                                                idx,
                                                                sets: int.tryParse(
                                                                        val) ??
                                                                    0);
                                                          },
                                                        ),
                                                      ),
                                                    if ((!isCardio ||
                                                            ex
                                                                .allowCardioSets) &&
                                                        _executionType !=
                                                            RoutineExecutionType
                                                                .circuit)
                                                      const SizedBox(width: 8),
                                                    Expanded(
                                                      child: _buildInputRow(
                                                        label: isCardio
                                                            ? "Minutos"
                                                            : (ref.measurementType ==
                                                                    MeasurementType
                                                                        .time
                                                                ? "Segundos"
                                                                : "Reps"),
                                                        value:
                                                            ex.reps.toString(),
                                                        onChanged: (val) {
                                                          _updateExerciseField(
                                                              idx,
                                                              reps: int.tryParse(
                                                                      val) ??
                                                                  0);
                                                        },
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    if (!isCardio) ...[
                                                      Expanded(
                                                        child: _buildInputRow(
                                                          label: "Carga (kg)",
                                                          value: ex.weight %
                                                                      1 ==
                                                                  0
                                                              ? ex.weight
                                                                  .toInt()
                                                                  .toString()
                                                              : ex.weight
                                                                  .toString(),
                                                          onChanged: (val) {
                                                            _updateExerciseField(
                                                                idx,
                                                                weight: double
                                                                        .tryParse(
                                                                            val) ??
                                                                    0.0);
                                                          },
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                    ],
                                                    Expanded(
                                                      child: _buildInputRow(
                                                        label: "Desc. (s)",
                                                        value:
                                                            ex.rest.toString(),
                                                        onChanged: (val) {
                                                          _updateExerciseField(
                                                              idx,
                                                              rest: int.tryParse(
                                                                      val) ??
                                                                  0);
                                                        },
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                if (!isCardio &&
                                                    ex.sets > 0 &&
                                                    _executionType !=
                                                        RoutineExecutionType
                                                            .circuit) ...[
                                                  const SizedBox(height: 10),
                                                  Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .center,
                                                    children: [
                                                      Text(
                                                        "Aquec.:",
                                                        style: TextStyle(
                                                          color: isDark
                                                              ? Colors.white54
                                                              : const Color(
                                                                  0xFF6E6E73),
                                                          fontSize: 10.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Expanded(
                                                        child: Wrap(
                                                          spacing: 6,
                                                          runSpacing: 6,
                                                          children:
                                                              List.generate(
                                                                  ex.sets,
                                                                  (sIdx) {
                                                            final currentType = (ex
                                                                            .setTypes !=
                                                                        null &&
                                                                    sIdx <
                                                                        ex.setTypes!
                                                                            .length)
                                                                ? ex.setTypes![
                                                                        sIdx]
                                                                    .toUpperCase()
                                                                : 'N';
                                                            final isWarmup =
                                                                currentType ==
                                                                    'W';
                                                            final warmupColor =
                                                                isDark
                                                                    ? Colors
                                                                        .amberAccent
                                                                    : const Color(
                                                                        0xFFD97706);
                                                            return GestureDetector(
                                                              onTap: () =>
                                                                  _toggleWarmupSet(
                                                                      idx,
                                                                      sIdx),
                                                              child:
                                                                  AnimatedContainer(
                                                                duration: const Duration(
                                                                    milliseconds:
                                                                        150),
                                                                padding:
                                                                    const EdgeInsets
                                                                        .symmetric(
                                                                        horizontal:
                                                                            9,
                                                                        vertical:
                                                                            4),
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: isWarmup
                                                                      ? warmupColor
                                                                          .withOpacity(
                                                                              0.18)
                                                                      : (isDark
                                                                              ? Colors.white
                                                                              : Colors.black)
                                                                          .withOpacity(
                                                                              0.05),
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              8),
                                                                  border: Border
                                                                      .all(
                                                                    color: isWarmup
                                                                        ? warmupColor
                                                                            .withOpacity(0.65)
                                                                        : (isDark
                                                                                ? Colors.white
                                                                                : Colors.black)
                                                                            .withOpacity(0.10),
                                                                    width: isWarmup
                                                                        ? 1.2
                                                                        : 1.0,
                                                                  ),
                                                                ),
                                                                child: Text(
                                                                  isWarmup
                                                                      ? "A${sIdx + 1}"
                                                                      : "${sIdx + 1}",
                                                                  style:
                                                                      TextStyle(
                                                                    color: isWarmup
                                                                        ? warmupColor
                                                                        : (isDark
                                                                            ? Colors.white70
                                                                            : const Color(0xFF3C3C43)),
                                                                    fontSize:
                                                                        11,
                                                                    fontWeight: isWarmup
                                                                        ? FontWeight
                                                                            .w900
                                                                        : FontWeight
                                                                            .w700,
                                                                  ),
                                                                ),
                                                              ),
                                                            );
                                                          }),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );

                              Widget linkButton = const SizedBox.shrink();
                              if (idx < _exercises.length - 1) {
                                final isLinked = ex.supersetId != null &&
                                    ex.supersetId ==
                                        _exercises[idx + 1].supersetId;
                                final isNoRest = isLinked &&
                                    (ex.supersetNoRest ||
                                        _exercises[idx + 1].supersetNoRest);
                                linkButton = Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Center(
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      alignment: WrapAlignment.center,
                                      children: [
                                        GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            setState(() {
                                              if (isLinked) {
                                                _exercises[idx] = _cloneEx(
                                                    _exercises[idx], null);
                                                _exercises[idx + 1] = _cloneEx(
                                                    _exercises[idx + 1], null);
                                              } else {
                                                final newId = ex.supersetId ??
                                                    "super-${DateTime.now().millisecondsSinceEpoch}";
                                                _exercises[idx] = _cloneEx(
                                                    _exercises[idx], newId);
                                                _exercises[idx + 1] = _cloneEx(
                                                    _exercises[idx + 1], newId);
                                              }
                                            });
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: isLinked
                                                  ? accentColor.withOpacity(0.14)
                                                  : (isDark
                                                          ? Colors.white
                                                          : Colors.black)
                                                      .withOpacity(0.04),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: isLinked
                                                    ? accentColor
                                                        .withOpacity(0.45)
                                                    : (isDark
                                                            ? Colors.white
                                                            : Colors.black)
                                                        .withOpacity(0.08),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  isLinked
                                                      ? Icons.link
                                                      : Icons.link_off,
                                                  color: isLinked
                                                      ? accentColor
                                                      : textMuted,
                                                  size: 15,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  isLinked
                                                      ? "Bi-set conectado"
                                                      : "Conectar bi-set",
                                                  style: TextStyle(
                                                    color: isLinked
                                                        ? accentColor
                                                        : textMuted,
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (isLinked)
                                          GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              setState(() {
                                                final nextVal = !isNoRest;
                                                final supId = ex.supersetId;
                                                for (int i = 0;
                                                    i < _exercises.length;
                                                    i++) {
                                                  if (_exercises[i]
                                                          .supersetId ==
                                                      supId) {
                                                    _exercises[i] =
                                                        _exercises[i].copyWith(
                                                            supersetNoRest:
                                                                nextVal);
                                                  }
                                                }
                                              });
                                            },
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 5),
                                              decoration: BoxDecoration(
                                                color: isNoRest
                                                    ? Colors.orange
                                                        .withOpacity(0.18)
                                                    : (isDark
                                                            ? Colors.white
                                                            : Colors.black)
                                                        .withOpacity(0.04),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: isNoRest
                                                      ? Colors.orange
                                                          .withOpacity(0.55)
                                                      : (isDark
                                                              ? Colors.white
                                                              : Colors.black)
                                                          .withOpacity(0.08),
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    isNoRest
                                                        ? Icons.bolt_rounded
                                                        : Icons.timer_outlined,
                                                    color: isNoRest
                                                        ? Colors.orange
                                                        : textMuted,
                                                    size: 14,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    isNoRest
                                                        ? "Sem descanso"
                                                        : "Descanso na rodada",
                                                    style: TextStyle(
                                                      color: isNoRest
                                                          ? Colors.orange
                                                          : textMuted,
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              }

                              return Column(
                                key: ValueKey(ex.id),
                                children: [
                                  cardWidget,
                                  linkButton,
                                ],
                              );
                            },
                          ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: ElevatedButton.icon(
                            icon: Icon(Icons.add_circle_outline,
                                color: isDark ? Colors.black : Colors.white,
                                size: 18),
                            label: Text(
                              "ADICIONAR EXERCÍCIOS",
                              style: TextStyle(
                                  color: isDark ? Colors.black : Colors.white,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5,
                                  fontSize: 12),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accentColor,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                            onPressed: () {
                              _addExercisePicker(sortedLibrary);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Botão de Confirmação
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () async {
                      FocusScope.of(context).unfocus();
                      if (!_formKey.currentState!.validate()) {
                        if (_scrollController.hasClients) {
                          _scrollController.animateTo(
                            0,
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                          );
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                "Preencha o nome da rotina e o tempo de descanso!"),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                        return;
                      }
                      {
                        if (_exercises.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  "Adicione pelo menos um exercício à rotina!"),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                          return;
                        }

                        // Se for ciclo, garantir que todos os exercícios tenham pelo menos 1 série por ciclo
                        if (_executionType == RoutineExecutionType.circuit) {
                          _exercises = _exercises.map((e) {
                            if (e.sets <= 0) {
                              return e.copyWith(
                                sets: 1,
                                reps: e.reps > 0 ? e.reps : 10,
                              );
                            }
                            return e;
                          }).toList();
                        }

                        // Validar se há exercícios com 0 séries ou reps
                        bool anyInvalid = false;
                        for (var ex in _exercises) {
                          // For cardio with single session, sets can be 1 and reps can be 0
                          if (ex.isCardio && !ex.allowCardioSets) {
                            if (ex.sets <= 0) {
                              anyInvalid = true;
                              break;
                            }
                          } else {
                            // For traditional exercises or cardio with sets
                            if (ex.sets <= 0 || ex.reps <= 0) {
                              anyInvalid = true;
                              break;
                            }
                          }
                        }
                        if (anyInvalid) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  "Todas as séries e repetições/tempo devem ser maiores que zero!"),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                          return;
                        }

                        // Avisar sobre exercícios de força sem peso configurado
                        final missingWeight = _exercises
                            .where((e) => !e.isCardio && e.weight <= 0)
                            .toList();
                        if (missingWeight.isNotEmpty) {
                          String exName(RoutineExercise e) =>
                              widget.provider.library
                                      .where((l) => l.id == e.exerciseId)
                                      .firstOrNull
                                      ?.name ??
                                  e.exerciseId;
                          final shown = missingWeight
                              .take(3)
                              .map(exName)
                              .join(', ');
                          final extra = missingWeight.length > 3
                              ? ' +${missingWeight.length - 3}'
                              : '';
                          final useLast = await showDialog<bool>(
                            context: context,
                            builder: (dctx) => AlertDialog(
                              backgroundColor: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white),
                              title: Text("Exercícios sem peso",
                                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)))),
                              content: Text(
                                "$shown$extra está(ão) sem peso definido. "
                                "Quer usar o último peso realizado?",
                                style: TextStyle(
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Color(0xFF3C3C43)), fontSize: 13),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dctx),
                                  child: Text("Cancelar",
                                      style:
                                          TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Color(0xFF6E6E73)))),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dctx, false),
                                  child: const Text("Salvar assim mesmo",
                                      style:
                                          TextStyle(color: Colors.orange)),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dctx, true),
                                  child: Text("Usar último peso",
                                      style: TextStyle(color: accentColor)),
                                ),
                              ],
                            ),
                          );
                          if (useLast == null) return;
                          if (useLast) {
                            _exercises = _exercises.map((e) {
                              if (e.isCardio || e.weight > 0) return e;
                              final libEx = widget.provider.library
                                  .where((l) => l.id == e.exerciseId)
                                  .firstOrNull;
                              final perf = libEx != null
                                  ? widget.provider
                                      .getLastPerformance(libEx.name)
                                  : null;
                              if (perf == null || perf.weight <= 0) {
                                return e;
                              }
                              return RoutineExercise(
                                id: e.id,
                                exerciseId: e.exerciseId,
                                sets: e.sets,
                                reps: e.reps,
                                rest: e.rest,
                                weight: perf.weight,
                                weightsPerSet: e.weightsPerSet,
                                repsPerSet: e.repsPerSet,
                                setTypes: e.setTypes,
                                rirPerSet: e.rirPerSet,
                                isCardio: e.isCardio,
                                allowCardioSets: e.allowCardioSets,
                                supersetId: e.supersetId,
                                supersetNoRest: e.supersetNoRest,
                                isUnilateral: e.isUnilateral,
                              );
                            }).toList();
                          }
                        }

                        final name = _nameController.text.trim();
                        final rest = int.parse(_restController.text.trim());

                        if (widget.existing == null) {
                          widget.provider.addRoutine(
                            name,
                            rest,
                            _exercises,
                            executionType: _executionType,
                            circuitCycles: _circuitCycles,
                            category: _selectedCategory,
                          );
                        } else {
                          final updated = widget.existing!.copyWith(
                            name: name,
                            defaultRest: rest,
                            exercises: _exercises,
                            executionType: _executionType,
                            circuitCycles: _circuitCycles,
                            category: _selectedCategory,
                            clearCategory: _selectedCategory == null,
                          );
                          widget.provider.updateRoutine(updated);
                        }
                        Navigator.pop(context);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      elevation: 0,
                    ),
                    child: Text(
                      widget.existing == null
                          ? "Criar Rotina"
                          : "Salvar Alterações",
                      style: TextStyle(
                          color: accentColor.computeLuminance() > 0.5
                              ? Colors.black
                              : Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 14),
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

  Widget _buildInputRow(
      {required String label,
      required String value,
      required ValueChanged<String> onChanged}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Color(0xFF8E8E93)),
                fontSize: 10,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Container(
          height: 38,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.10)),
          ),
          child: _SyncedNumberField(
            key: ValueKey(label),
            value: value,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  void _updateExerciseField(int index,
      {int? sets, int? reps, double? weight, int? rest}) {
    final cur = _exercises[index];
    final newSets = sets ?? cur.sets;
    final shouldResize = sets != null && newSets > 0;

    List<T>? resize<T>(List<T>? source, T fill) {
      if (source == null || !shouldResize || source.length == newSets) {
        return source;
      }
      final List<T> l = source;
      return List<T>.generate(newSets,
          (i) => i < l.length ? l[i] : (l.isNotEmpty ? l.last : fill));
    }

    setState(() {
      _exercises[index] = cur.copyWith(
        sets: newSets,
        reps: reps,
        weight: weight,
        rest: rest,
        // Editing the general weight/reps applies it to every set.
        clearWeightsPerSet: weight != null,
        clearRepsPerSet: reps != null,
        weightsPerSet: weight == null ? resize<double>(cur.weightsPerSet, cur.weight) : null,
        repsPerSet: reps == null ? resize<int>(cur.repsPerSet, cur.reps) : null,
        setTypes: shouldResize && cur.setTypes != null
            ? List<String>.generate(newSets,
                (i) => i < cur.setTypes!.length ? cur.setTypes![i] : 'N')
            : null,
        rirPerSet: shouldResize && cur.rirPerSet != null
            ? List<int?>.generate(newSets,
                (i) => i < cur.rirPerSet!.length ? cur.rirPerSet![i] : null)
            : null,
      );
    });
  }

  void _toggleWarmupSet(int exIdx, int setIdx) {
    final cur = _exercises[exIdx];
    if (cur.sets <= 0 || setIdx < 0 || setIdx >= cur.sets) return;
    HapticFeedback.selectionClick();
    final updatedTypes = List<String>.generate(
      cur.sets,
      (i) => (cur.setTypes != null && i < cur.setTypes!.length)
          ? cur.setTypes![i]
          : 'N',
    );
    updatedTypes[setIdx] =
        updatedTypes[setIdx].toUpperCase() == 'W' ? 'N' : 'W';
    setState(() {
      _exercises[exIdx] = cur.copyWith(setTypes: updatedTypes);
    });
  }

  void _addExercisePicker(List<LibraryExercise> library) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = ThemeUtils.getAdaptiveColor(
        widget.provider.currentProfile?.colorAccent ?? 'Peito',
        isDark: isDark);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ExerciseSelectionSheet(
        library: library,
        accentColor: accentColor,
        onSave: (selectedExercises) {
          setState(() {
            for (final ex in selectedExercises) {
              final isCardioEx = ex.measurementType == MeasurementType.cardio ||
                  ex.measurementType == MeasurementType.distance;
              final perf = !isCardioEx
                  ? widget.provider.getLastPerformance(ex.name)
                  : null;
              final defaultReps = isCardioEx
                  ? 0
                  : (perf != null && perf.reps > 0
                      ? perf.reps
                      : (ex.measurementType == MeasurementType.time ? 45 : 10));
              final defaultWeight =
                  (!isCardioEx && perf != null && perf.weight > 0)
                      ? perf.weight
                      : 0.0;
              _exercises.add(RoutineExercise(
                id: "e-${const Uuid().v4()}",
                exerciseId: ex.id,
                sets: isCardioEx ? 1 : 3,
                reps: defaultReps,
                rest: int.tryParse(_restController.text.trim()) ?? 60,
                weight: defaultWeight,
                isCardio: isCardioEx,
                allowCardioSets: false,
              ));
            }
          });
          Future.delayed(const Duration(milliseconds: 300), () {
            if (_scrollController.hasClients) {
              _scrollController.animateTo(
                _scrollController.position.maxScrollExtent,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
              );
            }
          });
        },
      ),
    );
  }
}

class ExerciseSelectionSheet extends StatefulWidget {
  final List<LibraryExercise> library;
  final Color accentColor;
  final void Function(List<LibraryExercise>) onSave;

  const ExerciseSelectionSheet({
    required this.library,
    required this.accentColor,
    required this.onSave,
  });

  @override
  State<ExerciseSelectionSheet> createState() =>
      ExerciseSelectionSheetState();
}

class ExerciseSelectionSheetState extends State<ExerciseSelectionSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final Set<String> _activeFilters = {};
  final Set<LibraryExercise> _selectedExercises = {};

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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final normalizedQuery = _normalizeSearch(_searchQuery);
    final checkIconColor = widget.accentColor.computeLuminance() > 0.5
        ? Colors.black
        : Colors.white;

    // Agrupar por músculo e filtrar
    final Map<String, List<LibraryExercise>> grouped = {};
    for (final ex in widget.library) {
      if (normalizedQuery.isNotEmpty &&
          !_normalizeSearch(ex.name).contains(normalizedQuery) &&
          !_normalizeSearch(ex.muscle).contains(normalizedQuery)) {
        continue;
      }
      grouped.putIfAbsent(ex.muscle, () => []).add(ex);
    }

    final sortedMuscles = grouped.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final allMusclesForChips = widget.library
        .map((e) => e.muscle)
        .toSet()
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141414) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(
            color: (isDark ? Colors.white : Colors.black).withOpacity(0.05)),
      ),
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 20),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: (isDark ? Colors.white : Colors.black).withOpacity(0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Selecionar Exercícios",
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded,
                      color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                      size: 22),
                  onPressed: () => Navigator.pop(context),
                  style: IconButton.styleFrom(
                    backgroundColor: (isDark ? Colors.white : Colors.black)
                        .withOpacity(0.08),
                    padding: const EdgeInsets.all(6),
                    minimumSize: const Size(36, 36),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Search bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color:
                    (isDark ? Colors.white : Colors.black).withOpacity(0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: (isDark ? Colors.white : Colors.black)
                        .withOpacity(0.08)),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
                style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                    fontSize: 16),
                decoration: InputDecoration(
                  hintText: "Buscar exercício ou músculo...",
                  hintStyle: TextStyle(
                      color: (isDark ? Colors.white : const Color(0xFF1C1C1E))
                          .withOpacity(0.35)),
                  border: InputBorder.none,
                  icon: Icon(Icons.search,
                      color: (isDark ? Colors.white : const Color(0xFF1C1C1E))
                          .withOpacity(0.35),
                      size: 20),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.close_rounded,
                              color: (isDark
                                      ? Colors.white
                                      : const Color(0xFF1C1C1E))
                                  .withOpacity(0.5),
                              size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Muscle filters
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: allMusclesForChips.map((muscle) {
                final isSelected = _activeFilters.contains(muscle);
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        if (isSelected) {
                          _activeFilters.remove(muscle);
                        } else {
                          _activeFilters.add(muscle);
                        }
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? widget.accentColor.withOpacity(0.15)
                            : (isDark ? Colors.white : Colors.black)
                                .withOpacity(0.04),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected
                              ? widget.accentColor.withOpacity(0.5)
                              : (isDark ? Colors.white : Colors.black)
                                  .withOpacity(0.08),
                          width: 1.2,
                        ),
                      ),
                      child: Text(
                        muscle.toUpperCase(),
                        style: TextStyle(
                          color: isSelected
                              ? widget.accentColor
                              : (isDark
                                  ? Colors.white60
                                  : const Color(0xFF48484A)),
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 16),

          Divider(
              color: isDark ? Colors.white10 : const Color(0x0F000000),
              height: 1),

          // List
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              physics: const BouncingScrollPhysics(),
              itemCount: sortedMuscles
                  .where((m) =>
                      _activeFilters.isEmpty || _activeFilters.contains(m))
                  .length,
              itemBuilder: (context, mIdx) {
                final filteredMuscles = sortedMuscles
                    .where((m) =>
                        _activeFilters.isEmpty || _activeFilters.contains(m))
                    .toList();
                final muscle = filteredMuscles[mIdx];
                final exs = grouped[muscle]!;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 12),
                      child: Text(
                        muscle.toUpperCase(),
                        style: TextStyle(
                          color: widget.accentColor.withOpacity(0.85),
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    ...exs.map((ex) {
                      final isSelected = _selectedExercises.contains(ex);
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            if (isSelected) {
                              _selectedExercises.remove(ex);
                            } else {
                              _selectedExercises.add(ex);
                            }
                          });
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? widget.accentColor.withOpacity(0.08)
                                : (isDark ? Colors.white : Colors.black)
                                    .withOpacity(0.02),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected
                                  ? widget.accentColor.withOpacity(0.4)
                                  : (isDark ? Colors.white : Colors.black)
                                      .withOpacity(0.05),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? widget.accentColor
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isSelected
                                        ? widget.accentColor
                                        : (isDark
                                            ? Colors.white38
                                            : const Color(0xFF8E8E93)),
                                    width: 2,
                                  ),
                                ),
                                child: isSelected
                                    ? Icon(Icons.check,
                                        color: checkIconColor, size: 16)
                                    : null,
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Text(
                                  ex.name,
                                  style: TextStyle(
                                    color: isSelected
                                        ? (isDark
                                            ? Colors.white
                                            : const Color(0xFF1C1C1E))
                                        : (isDark
                                            ? Colors.white70
                                            : const Color(0xFF3C3C43)),
                                    fontSize: 16,
                                    fontWeight: isSelected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 16),
                  ],
                );
              },
            ),
          ),

          // Footer button
          if (_selectedExercises.isNotEmpty)
            Container(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF141414) : Colors.white,
                border: Border(
                    top: BorderSide(
                        color: (isDark ? Colors.white : Colors.black)
                            .withOpacity(0.05))),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.5 : 0.08),
                    blurRadius: 20,
                    offset: const Offset(0, -10),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: () {
                      widget.onSave(_selectedExercises.toList());
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.accentColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      "ADICIONAR ${_selectedExercises.length} EXERCÍCIO${_selectedExercises.length > 1 ? 'S' : ''}",
                      style: TextStyle(
                        color: checkIconColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ==========================================
// 2. LIBRARY TAB
// ==========================================
class LibraryTab extends StatefulWidget {
  final Color accentColor;
  const LibraryTab({super.key, required this.accentColor});

  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  String _selectedMuscleFilter = "todos";
  String _libraryStatusFilter = "todos"; // todos | com_pr | nunca_feitos
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> _getMusclesList(List<LibraryExercise> library) {
    final set = <String>{};
    for (var e in library) {
      set.add(e.muscle);
    }
    return ["todos", ...set];
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<WorkoutProvider>(context);
    final library = provider.library;

    // Calcular frequência de treinos e Recorde Pessoal (PR) por exercício
    final Map<String, int> exerciseFrequency = {};
    final Map<String, double> exercisePR = {};
    for (final log in provider.history) {
      for (final ex in log.exercises) {
        if (ex.completedSets > 0) {
          exerciseFrequency[ex.name] = (exerciseFrequency[ex.name] ?? 0) + 1;
        }
        if (ex.completedSets > 0 && ex.weight > 0) {
          final curPR = exercisePR[ex.name] ?? 0.0;
          if (ex.weight > curPR) {
            exercisePR[ex.name] = ex.weight;
          }
        }
      }
    }

    final muscles = _getMusclesList(library);
    final query = _searchQuery.trim().toLowerCase();

    final filteredExs = library.where((e) {
      final matchesMuscle = _selectedMuscleFilter == "todos" || e.muscle == _selectedMuscleFilter;
      final matchesSearch = query.isEmpty || e.name.toLowerCase().contains(query);
      final matchesStatus = _libraryStatusFilter == "todos" ||
          (_libraryStatusFilter == "com_pr" && (exercisePR[e.name] ?? 0) > 0) ||
          (_libraryStatusFilter == "nunca_feitos" && (exerciseFrequency[e.name] ?? 0) == 0);
      return matchesMuscle && matchesSearch && matchesStatus;
    }).toList();

    // Organizar biblioteca: primeiro os mais treinados, depois ordem alfabética
    final sortedExs = List<LibraryExercise>.from(filteredExs)
      ..sort((a, b) {
        final freqA = exerciseFrequency[a.name] ?? 0;
        final freqB = exerciseFrequency[b.name] ?? 0;
        if (freqA != freqB) {
          return freqB.compareTo(freqA);
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    // Agrupar por músculo
    final Map<String, List<LibraryExercise>> groupedExs = {};
    for (final ex in sortedExs) {
      groupedExs.putIfAbsent(ex.muscle, () => []).add(ex);
    }
    final sortedMuscles = groupedExs.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 92.0),
        child: FloatingActionButton(
          onPressed: () {
            _openAddExerciseDialog(context, provider);
          },
          backgroundColor: widget.accentColor,
          mini: true,
          child: Icon(
            Icons.add,
            color: widget.accentColor.computeLuminance() > 0.5
                ? Colors.black
                : Colors.white,
          ),
        ),
      ),
      body: Column(
        children: [
          // Caixa de busca por nome
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Container(
              decoration: BoxDecoration(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.04),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08)),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val;
                  });
                },
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)), fontSize: 13),
                decoration: InputDecoration(
                  hintText: "Buscar exercício por nome...",
                  hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : const Color(0xFF8E8E93)), fontSize: 13),
                  prefixIcon: Icon(Icons.search, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), size: 18),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.close, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = "";
                            });
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),

          // Filtro por Músculo
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: muscles.length,
              itemBuilder: (context, index) {
                final m = muscles[index];
                final isSelected = m == _selectedMuscleFilter;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedMuscleFilter = m;
                    });
                  },
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? widget.accentColor.withOpacity(0.15)
                          : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected
                            ? widget.accentColor
                            : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                        width: 1.2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      m.toUpperCase(),
                      style: TextStyle(
                        color: isSelected ? widget.accentColor : (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Filtro rápido: Todos / Com Recorde / Nunca feitos
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                for (final opt in const [
                  ('todos', 'Todos'),
                  ('com_pr', '🏆 Com Recorde'),
                  ('nunca_feitos', 'Nunca feitos'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () => setState(() => _libraryStatusFilter = opt.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _libraryStatusFilter == opt.$1
                              ? widget.accentColor.withOpacity(0.18)
                              : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.04),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _libraryStatusFilter == opt.$1
                                ? widget.accentColor.withOpacity(0.6)
                                : Colors.transparent,
                          ),
                        ),
                        child: Text(
                          opt.$2,
                          style: TextStyle(
                            color: _libraryStatusFilter == opt.$1
                                ? widget.accentColor
                                : (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Lista de Exercícios
          Expanded(
            child: sortedExs.isEmpty
                ? Center(
                    child: Text(
                      "Nenhum exercício encontrado.",
                      style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Color(0xFF8E8E93)), fontStyle: FontStyle.italic),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(
                        left: 16, right: 16, top: 8, bottom: 136),
                    itemCount: sortedMuscles.length,
                    itemBuilder: (context, mIdx) {
                      final muscle = sortedMuscles[mIdx];
                      final exs = groupedExs[muscle]!;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(
                                top: 16, bottom: 8, left: 4),
                            child: Text(
                              muscle.toUpperCase(),
                              style: TextStyle(
                                color: widget.accentColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ),
                          ...exs.map((ex) {
                            final freq = exerciseFrequency[ex.name] ?? 0;
                            final pr = exercisePR[ex.name] ?? 0.0;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          ExerciseHubScreen(exercise: ex),
                                    ),
                                  );
                                },
                                child: GlassCard(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 10),
                                  borderColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.04),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            runSpacing: 4,
                                            children: [
                                              Text(
                                                ex.name,
                                                style: TextStyle(
                                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                                                    fontSize: 13,
                                                    fontWeight:
                                                        FontWeight.w700),
                                              ),
                                              if (pr > 0) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.amber.withOpacity(0.15),
                                                    borderRadius: BorderRadius.circular(4),
                                                  ),
                                                  child: Text(
                                                    "👑 PR: ${pr.toStringAsFixed(pr.truncateToDouble() == pr ? 0 : 1)} kg",
                                                    style: const TextStyle(
                                                        color: Colors.amber,
                                                        fontSize: 9,
                                                        fontWeight: FontWeight.bold),
                                                  ),
                                                ),
                                              ],
                                              if (freq > 0) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: widget.accentColor
                                                        .withOpacity(0.15),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            4),
                                                  ),
                                                  child: Text(
                                                    "🔥 $freq ${freq == 1 ? 'treino' : 'treinos'}",
                                                    style: TextStyle(
                                                        color: widget.accentColor,
                                                        fontSize: 9,
                                                        fontWeight:
                                                            FontWeight.bold),
                                                  ),
                                                ),
                                              ],
                                              if (ex.measurementType ==
                                                  MeasurementType.time) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.amber
                                                        .withOpacity(0.15),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            4),
                                                  ),
                                                  child: const Text(
                                                    "Isometria",
                                                    style: TextStyle(
                                                        color: Colors.amber,
                                                        fontSize: 9,
                                                        fontWeight:
                                                            FontWeight.bold),
                                                  ),
                                                ),
                                              ],
                                              if (ex.executionType != null &&
                                                  ex.executionType!
                                                      .isNotEmpty) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.blueAccent
                                                        .withOpacity(0.15),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            4),
                                                  ),
                                                  child: Text(
                                                    ex.executionType!,
                                                    style: const TextStyle(
                                                        color:
                                                            Colors.blueAccent,
                                                        fontSize: 9,
                                                        fontWeight:
                                                            FontWeight.bold),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            "${ex.muscle} • ${_getMeasurementTypeLabelStatic(ex.measurementType)}",
                                            style: TextStyle(
                                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Color(0xFF8E8E93)),
                                                fontSize: 11),
                                          ),
                                          if (ex.notes != null &&
                                              ex.notes!.trim().isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              ex.notes!,
                                              style: TextStyle(
                                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Color(0xFFC7C7CC)),
                                                  fontSize: 10,
                                                  fontStyle: FontStyle.italic),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: Icon(Icons.edit_outlined,
                                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Color(0xFF3C3C43)), size: 18),
                                          onPressed: () {
                                            _openAddExerciseDialog(
                                                context, provider,
                                                existing: ex);
                                          },
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline,
                                              color: Colors.redAccent,
                                              size: 18),
                                          onPressed: () {
                                            _confirmDeleteExercise(
                                                context, provider, ex);
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                          }),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteExercise(
      BuildContext context, WorkoutProvider provider, LibraryExercise ex) {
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
                "Excluir Exercício?",
                style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                    fontWeight: FontWeight.w800,
                    fontSize: 16),
              ),
              const SizedBox(height: 12),
              Text(
                "Deseja realmente deletar '${ex.name}' da biblioteca?",
                style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Color(0xFF3C3C43)), fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    child: Text("Cancelar",
                        style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Color(0xFF6E6E73)),
                            fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      provider.deleteLibraryExercise(ex.id);
                      Navigator.pop(dialogCtx);
                    },
                    child: const Text("Excluir",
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

  void _openAddExerciseDialog(BuildContext context, WorkoutProvider provider,
      {LibraryExercise? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? "");
    String category = existing != null
        ? (existing.muscle == "Cardio" ? "Cardio" : "Musculação")
        : "Musculação";
    String muscle = existing != null
        ? (existing.muscle == "Cardio" ? "Peito" : existing.muscle)
        : "Peito";
    String equipment = existing?.executionType ?? "Barra";
    String measurement = existing != null
        ? (existing.measurementType == MeasurementType.time
            ? "Tempo de Isometria"
            : "Repetições")
        : "Repetições";
    if (existing != null && existing.muscle == "Cardio") {
      if (existing.measurementType == MeasurementType.cardio) {
        measurement = "Cardio (distância + tempo)";
      } else if (existing.measurementType == MeasurementType.distance) {
        measurement = "Distância";
      } else if (existing.measurementType == MeasurementType.time) {
        measurement = "Tempo";
      }
    }
    final notesCtrl = TextEditingController(text: existing?.notes ?? "");
    bool isStationary = existing?.isStationary ?? false;
    bool isUnilateral = existing?.isUnilateral ?? false;
    bool nameError = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setState) {
          return Dialog(
            backgroundColor: Colors.transparent,
            child: GlassCard(
              useBlur: true,
              borderColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
              borderRadius: 24,
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: 320,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                              existing == null
                                  ? Icons.add_circle_outline_rounded
                                  : Icons.edit_calendar_rounded,
                              color: widget.accentColor,
                              size: 22),
                          const SizedBox(width: 8),
                          Text(
                            existing == null
                                ? "Novo Exercício"
                                : "Editar Exercício",
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                                fontWeight: FontWeight.w800,
                                fontSize: 16),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Nome
                      TextField(
                        controller: nameCtrl,
                        style:
                            TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)), fontSize: 14),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                          hintText: "Nome do Exercício",
                          errorText: nameError ? "Informe o nome do exercício" : null,
                          hintStyle: TextStyle(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Color(0xFFAEAEB2)), fontSize: 13),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                                color: widget.accentColor.withOpacity(0.5),
                                width: 1.5),
                          ),
                          prefixIcon: Icon(Icons.edit_note_rounded,
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Color(0xFFAEAEB2)), size: 20),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Tipo de Exercício
                      Text("Tipo de Exercício",
                          style: TextStyle(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Color(0xFF6E6E73)),
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  category = "Musculação";
                                  if (muscle == "Cardio") {
                                    muscle = "Peito";
                                  }
                                });
                              },
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: category == "Musculação"
                                      ? widget.accentColor.withOpacity(0.12)
                                      : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: category == "Musculação"
                                        ? widget.accentColor.withOpacity(0.4)
                                        : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    "Musculação 🏋️",
                                    style: TextStyle(
                                      color: category == "Musculação"
                                          ? Colors.white
                                          : (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF48484A)),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  category = "Cardio";
                                  muscle = "Cardio";
                                });
                              },
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: category == "Cardio"
                                      ? widget.accentColor.withOpacity(0.12)
                                      : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: category == "Cardio"
                                        ? widget.accentColor.withOpacity(0.4)
                                        : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    "Cardio 🏃",
                                    style: TextStyle(
                                      color: category == "Cardio"
                                          ? Colors.white
                                          : (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF48484A)),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Agrupamento Muscular (se Musculação)
                      if (category == "Musculação") ...[
                        Text("Agrupamento Muscular",
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Color(0xFF6E6E73)),
                                fontSize: 11,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 2),
                          decoration: BoxDecoration(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: muscle,
                              dropdownColor: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white),
                              style: TextStyle(
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold),
                              isExpanded: true,
                              icon: Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Color(0xFF6E6E73))),
                              onChanged: (val) {
                                if (val != null) setState(() => muscle = val);
                              },
                              // Always include the exercise's current muscle so editing
                              // exercises like "Abdômen" doesn't break the dropdown.
                              items: <String>{
                                "Peito",
                                "Costas",
                                "Pernas",
                                "Ombros",
                                "Bíceps",
                                "Tríceps",
                                "Abdômen",
                                "Core",
                                "Outros",
                                muscle,
                              }
                                  .map((m) => DropdownMenuItem(
                                      value: m, child: Text(m)))
                                  .toList(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Tipo de Equipamento (se Musculação)
                      if (category == "Musculação") ...[
                        Text("Tipo de Equipamento",
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Color(0xFF6E6E73)),
                                fontSize: 11,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 2),
                          decoration: BoxDecoration(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: equipment,
                              dropdownColor: (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white),
                              style: TextStyle(
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold),
                              isExpanded: true,
                              icon: Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Color(0xFF6E6E73))),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => equipment = val);
                                }
                              },
                              items: <String>{"Barra", "Haltere", "Máquina", "Livre", equipment}
                                  .map((m) => DropdownMenuItem(
                                      value: m, child: Text(m)))
                                  .toList(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Tipo de Medição (se Musculação)
                      if (category == "Musculação") ...[
                        Text("Tipo de Medição",
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Color(0xFF6E6E73)),
                                fontSize: 11,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => measurement = "Repetições"),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  decoration: BoxDecoration(
                                    color: measurement == "Repetições"
                                        ? widget.accentColor.withOpacity(0.12)
                                        : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: measurement == "Repetições"
                                          ? widget.accentColor.withOpacity(0.4)
                                          : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      "Repetições",
                                      style: TextStyle(
                                        color: measurement == "Repetições"
                                            ? Colors.white
                                            : (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF48484A)),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(
                                    () => measurement = "Tempo de Isometria"),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  decoration: BoxDecoration(
                                    color: measurement == "Tempo de Isometria"
                                        ? widget.accentColor.withOpacity(0.12)
                                        : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: measurement == "Tempo de Isometria"
                                          ? widget.accentColor.withOpacity(0.4)
                                          : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      "Tempo (s)",
                                      style: TextStyle(
                                        color:
                                            measurement == "Tempo de Isometria"
                                                ? Colors.white
                                                : (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF48484A)),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Tipo de Medição (se Cardio)
                      if (category == "Cardio") ...[
                        Text("Tipo de Medição",
                            style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Color(0xFF6E6E73)),
                                fontSize: 11,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() =>
                                    measurement = "Cardio (distância + tempo)"),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  decoration: BoxDecoration(
                                    color: measurement ==
                                            "Cardio (distância + tempo)"
                                        ? widget.accentColor.withOpacity(0.12)
                                        : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: measurement ==
                                              "Cardio (distância + tempo)"
                                          ? widget.accentColor.withOpacity(0.4)
                                          : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      "Distância + Tempo",
                                      style: TextStyle(
                                        color: measurement ==
                                                "Cardio (distância + tempo)"
                                            ? Colors.white
                                            : (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF48484A)),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => measurement = "Distância"),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  decoration: BoxDecoration(
                                    color: measurement == "Distância"
                                        ? widget.accentColor.withOpacity(0.12)
                                        : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: measurement == "Distância"
                                          ? widget.accentColor.withOpacity(0.4)
                                          : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      "Apenas Distância",
                                      style: TextStyle(
                                        color: measurement == "Distância"
                                            ? Colors.white
                                            : (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF48484A)),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => measurement = "Tempo"),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  decoration: BoxDecoration(
                                    color: measurement == "Tempo"
                                        ? widget.accentColor.withOpacity(0.12)
                                        : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: measurement == "Tempo"
                                          ? widget.accentColor.withOpacity(0.4)
                                          : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08),
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      "Apenas Tempo",
                                      style: TextStyle(
                                        color: measurement == "Tempo"
                                            ? Colors.white
                                            : (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF48484A)),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Exercício Estacionário / Indoor
                      if (category == "Cardio" || measurement == "Tempo de Isometria") ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Estacionário / Indoor",
                                    style: TextStyle(
                                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    "Para bike ergométrica, esteira, etc.",
                                    style: TextStyle(
                                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Color(0xFFAEAEB2)),
                                        fontSize: 10),
                                  ),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              value: isStationary,
                              activeColor: widget.accentColor,
                              onChanged: (val) {
                                setState(() {
                                  isStationary = val;
                                });
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Unilateral (só para Isometria)
                      if (measurement == "Tempo de Isometria") ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Unilateral",
                                    style: TextStyle(
                                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)),
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    "Execução separada para cada lado do corpo.",
                                    style: TextStyle(
                                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Color(0xFFAEAEB2)),
                                        fontSize: 10),
                                  ),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              value: isUnilateral,
                              activeColor: widget.accentColor,
                              onChanged: (val) {
                                setState(() {
                                  isUnilateral = val;
                                });
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Observação
                      TextField(
                        controller: notesCtrl,
                        maxLines: 2,
                        style:
                            TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Color(0xFF1C1C1E)), fontSize: 13),
                        decoration: InputDecoration(
                           filled: true,
                           fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.03),
                           hintText: "Observação (Opcional)",
                           hintStyle: TextStyle(
                               color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Color(0xFFAEAEB2)), fontSize: 12),
                           contentPadding: const EdgeInsets.symmetric(
                               horizontal: 16, vertical: 12),
                           enabledBorder: OutlineInputBorder(
                             borderRadius: BorderRadius.circular(12),
                             borderSide: BorderSide(
                                 color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.08)),
                           ),
                           focusedBorder: OutlineInputBorder(
                             borderRadius: BorderRadius.circular(12),
                             borderSide: BorderSide(
                                 color: widget.accentColor.withOpacity(0.5),
                                 width: 1.5),
                           ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: () => Navigator.pop(dialogCtx),
                              style: TextButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                              ),
                              child: Text("Cancelar",
                                  style: TextStyle(
                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Color(0xFF6E6E73)),
                                      fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () {
                                final name = nameCtrl.text.trim();
                                if (name.isEmpty) {
                                  HapticFeedback.mediumImpact();
                                  setState(() => nameError = true);
                                  return;
                                }
                                {
                                  final isCardioEx = category == "Cardio";
                                  String mType;
                                  if (isCardioEx) {
                                    if (measurement ==
                                        "Cardio (distância + tempo)") {
                                      mType = "cardio";
                                    } else if (measurement == "Distância") {
                                      mType = "distance";
                                    } else if (measurement == "Tempo") {
                                      mType = "time";
                                    } else {
                                      mType = "cardio"; // Default
                                    }
                                  } else {
                                    mType = measurement == "Tempo de Isometria"
                                        ? "time"
                                        : "reps";
                                  }
                                  final execType =
                                      isCardioEx ? "Livre" : equipment;

                                  if (existing == null) {
                                    provider.addLibraryExercise(
                                      name,
                                      isCardioEx ? "Cardio" : muscle,
                                      mType,
                                      notesCtrl.text.trim(),
                                      execType,
                                      isStationary: isStationary,
                                      isUnilateral: measurement == "Tempo de Isometria" ? isUnilateral : false,
                                    );
                                  } else {
                                    provider.updateLibraryExercise(
                                      existing.id,
                                      name,
                                      isCardioEx ? "Cardio" : muscle,
                                      mType,
                                      notesCtrl.text.trim(),
                                      execType,
                                      isStationary: isStationary,
                                      isUnilateral: measurement == "Tempo de Isometria" ? isUnilateral : false,
                                    );
                                  }
                                  Navigator.pop(dialogCtx);
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: widget.accentColor,
                                foregroundColor: Colors.black,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                                elevation: 0,
                              ),
                              child: Text(
                                  existing == null ? "Adicionar" : "Salvar",
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                            ),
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
      ),
    );
  }
}

/// Number input that stays in sync when its value is changed elsewhere
/// (e.g. the -/+ set buttons), without fighting the user while typing.
class _SyncedNumberField extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _SyncedNumberField(
      {super.key, required this.value, required this.onChanged});

  @override
  State<_SyncedNumberField> createState() => _SyncedNumberFieldState();
}

class _SyncedNumberFieldState extends State<_SyncedNumberField> {
  late final TextEditingController _ctrl;
  final FocusNode _focus = FocusNode();

  static String _display(String v) => (v == "0" || v == "0.0") ? "" : v;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _display(widget.value));
  }

  @override
  void didUpdateWidget(covariant _SyncedNumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_focus.hasFocus) return;
    final external = _display(widget.value);
    final typedNum = num.tryParse(_ctrl.text.replaceAll(',', '.')) ?? 0;
    final externalNum = num.tryParse(widget.value) ?? 0;
    if (typedNum != externalNum && _ctrl.text != external) {
      _ctrl.value = TextEditingValue(
        text: external,
        selection: TextSelection.collapsed(offset: external.length),
      );
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TextField(
      controller: _ctrl,
      focusNode: _focus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textAlign: TextAlign.center,
      textAlignVertical: TextAlignVertical.center,
      style: TextStyle(
          color: isDark ? Colors.white : const Color(0xFF1C1C1E),
          fontSize: 13,
          fontWeight: FontWeight.bold),
      decoration: const InputDecoration(
        border: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        isDense: true,
      ),
      onChanged: (v) => widget.onChanged(v.replaceAll(',', '.')),
    );
  }
}
