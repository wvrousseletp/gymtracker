import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../models/enums.dart';
import '../models/exercise.dart';
import '../models/routine.dart';
import '../providers/workout_provider.dart';

class _FreeWorkoutDraftItem {
  final LibraryExercise exercise;
  int sets;
  String? supersetId;

  _FreeWorkoutDraftItem({
    required this.exercise,
    required this.sets,
  });
}

class FreeWorkoutSheet extends StatefulWidget {
  final WorkoutProvider provider;
  final Color accentColor;
  final void Function(Routine routine) onStart;

  const FreeWorkoutSheet({
    super.key,
    required this.provider,
    required this.accentColor,
    required this.onStart,
  });

  static void show(
    BuildContext context, {
    required WorkoutProvider provider,
    required Color accentColor,
    required void Function(Routine routine) onStart,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FreeWorkoutSheet(
        provider: provider,
        accentColor: accentColor,
        onStart: onStart,
      ),
    );
  }

  @override
  State<FreeWorkoutSheet> createState() => _FreeWorkoutSheetState();
}

class _FreeWorkoutSheetState extends State<FreeWorkoutSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _templateNameCtrl = TextEditingController();

  String _query = '';
  String _selectedMuscle = 'Todos';
  int _step = 0; // 0 = Escolher exercícios, 1 = Séries, Bi-set & Modelo
  bool _saveAsTemplate = false;
  String? _errorMsg;

  final List<_FreeWorkoutDraftItem> _selectedItems = [];

  @override
  void dispose() {
    _searchCtrl.dispose();
    _templateNameCtrl.dispose();
    super.dispose();
  }

  bool _isCardioExercise(LibraryExercise ex) {
    return (ex.measurementType == MeasurementType.cardio ||
            ex.measurementType == MeasurementType.distance) &&
        ex.measurementType != MeasurementType.time;
  }

  int _indexOfExercise(String id) =>
      _selectedItems.indexWhere((item) => item.exercise.id == id);

  void _toggleExercise(LibraryExercise ex) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() {
      _errorMsg = null;
      final idx = _indexOfExercise(ex.id);
      if (idx != -1) {
        _removeAt(idx);
      } else {
        _selectedItems.add(
          _FreeWorkoutDraftItem(
            exercise: ex,
            sets: _isCardioExercise(ex) ? 1 : 3,
          ),
        );
      }
    });
  }

  void _removeAt(int idx) {
    _selectedItems.removeAt(idx);
    _cleanupOrphanSupersets();
    if (_selectedItems.isEmpty && _step == 1) {
      _step = 0;
    }
  }

  void _cleanupOrphanSupersets() {
    final counts = <String, int>{};
    for (final item in _selectedItems) {
      final sid = item.supersetId;
      if (sid != null && sid.isNotEmpty) {
        counts[sid] = (counts[sid] ?? 0) + 1;
      }
    }
    for (final item in _selectedItems) {
      final sid = item.supersetId;
      if (sid != null && (counts[sid] ?? 0) < 2) {
        item.supersetId = null;
      }
    }
  }

  bool _areLinked(int i, int j) {
    if (i < 0 || j >= _selectedItems.length) return false;
    final a = _selectedItems[i].supersetId;
    final b = _selectedItems[j].supersetId;
    return a != null && a.isNotEmpty && a == b;
  }

  void _toggleBisetBetween(int i) {
    if (i < 0 || i + 1 >= _selectedItems.length) return;
    HapticFeedback.selectionClick();
    setState(() {
      final cur = _selectedItems[i];
      final next = _selectedItems[i + 1];
      if (_areLinked(i, i + 1)) {
        final sid = cur.supersetId;
        cur.supersetId = null;
        if (next.supersetId == sid) {
          // só limpa o próximo se não estiver ligado ao i+2
          final linkedAfter = i + 2 < _selectedItems.length &&
              _selectedItems[i + 2].supersetId == sid;
          if (!linkedAfter) {
            next.supersetId = null;
          }
        }
        _cleanupOrphanSupersets();
      } else {
        final newId = (cur.supersetId != null && cur.supersetId!.isNotEmpty)
            ? cur.supersetId!
            : (next.supersetId != null && next.supersetId!.isNotEmpty)
                ? next.supersetId!
                : "sup-${const Uuid().v4()}";
        cur.supersetId = newId;
        next.supersetId = newId;
      }
    });
  }

  void _moveItem(int oldIdx, int newIdx) {
    if (newIdx < 0 || newIdx >= _selectedItems.length) return;
    HapticFeedback.selectionClick();
    setState(() {
      final item = _selectedItems.removeAt(oldIdx);
      _selectedItems.insert(newIdx, item);
      // Reorganiza supersetIds se itens conectados deixarem de ser adjacentes
      for (int i = 0; i < _selectedItems.length; i++) {
        final sid = _selectedItems[i].supersetId;
        if (sid == null) continue;
        final adjLeft = i > 0 && _selectedItems[i - 1].supersetId == sid;
        final adjRight = i + 1 < _selectedItems.length &&
            _selectedItems[i + 1].supersetId == sid;
        if (!adjLeft && !adjRight) {
          _selectedItems[i].supersetId = null;
        }
      }
      _cleanupOrphanSupersets();
    });
  }

  String _defaultTemplateName() {
    if (_selectedItems.isEmpty) return "Treino Livre";
    if (_selectedItems.length == 1) {
      return _selectedItems.first.exercise.name;
    }
    final muscles = _selectedItems
        .map((e) => e.exercise.muscle.trim())
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList();
    if (muscles.length == 1) {
      return "Treino de ${muscles.first}";
    }
    return "Treino Livre (${_selectedItems.length} exerc.)";
  }

  void _startConfigured() {
    if (_selectedItems.isEmpty) return;

    final routineExercises = _selectedItems.map((item) {
      final isCardio = _isCardioExercise(item.exercise);
      final hasSuperset =
          item.supersetId != null && item.supersetId!.isNotEmpty;
      return RoutineExercise(
        id: "e-free-${const Uuid().v4()}",
        exerciseId: item.exercise.id,
        sets: item.sets,
        reps: isCardio ? 30 : 10,
        rest: 60,
        weight: 0.0,
        isCardio: isCardio,
        supersetId: item.supersetId,
        supersetNoRest: hasSuperset,
      );
    }).toList();

    String workoutName;
    if (_saveAsTemplate) {
      final typed = _templateNameCtrl.text.trim();
      if (typed.isEmpty) {
        setState(() {
          _errorMsg = "Informe um nome para salvar o novo modelo.";
        });
        return;
      }
      widget.provider.addRoutine(typed, 60, routineExercises);
      workoutName = typed;
    } else {
      workoutName = _selectedItems.length == 1
          ? "${_selectedItems.first.exercise.name} (Livre)"
          : "Treino Livre";
    }

    final routine = Routine(
      id: "free-${const Uuid().v4()}",
      name: workoutName,
      defaultRest: 60,
      isDynamicExercise: !_saveAsTemplate && _selectedItems.length == 1,
      exercises: routineExercises,
    );

    Navigator.pop(context);
    widget.onStart(routine);
  }

  void _startEmpty() {
    final emptyRoutine = Routine(
      id: "free-${const Uuid().v4()}",
      name: "Treino Livre",
      defaultRest: 60,
      exercises: [],
    );
    Navigator.pop(context);
    widget.onStart(emptyRoutine);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF141416) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = isDark ? Colors.white54 : const Color(0xFF6E6E73);
    final subtleBg = (isDark ? Colors.white : Colors.black).withOpacity(0.05);
    final subtleBorder =
        (isDark ? Colors.white : Colors.black).withOpacity(0.08);
    final btnFg = widget.accentColor.computeLuminance() > 0.5
        ? Colors.black
        : Colors.white;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.88,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: subtleBorder)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.white : Colors.black)
                        .withOpacity(0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 6),
                child: Row(
                  children: [
                    Icon(Icons.fitness_center_rounded,
                        color: widget.accentColor, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Treino Livre",
                            style: TextStyle(
                              color: textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            _step == 0
                                ? "Selecione 1 ou mais exercícios"
                                : "Defina séries, bi-sets e salve como modelo",
                            style: TextStyle(color: muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: muted),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Seletor de etapas
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: subtleBorder),
                  ),
                  child: Row(
                    children: [
                      _stepTab(
                        label: "1. Exercícios (${_selectedItems.length})",
                        selected: _step == 0,
                        btnFg: btnFg,
                        muted: muted,
                        onTap: () => setState(() {
                          _step = 0;
                          _errorMsg = null;
                        }),
                      ),
                      _stepTab(
                        label: "2. Séries & Bi-set",
                        selected: _step == 1,
                        btnFg: btnFg,
                        muted: muted,
                        enabled: _selectedItems.isNotEmpty,
                        onTap: () {
                          if (_selectedItems.isEmpty) return;
                          setState(() {
                            _step = 1;
                            _errorMsg = null;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              if (_errorMsg != null) ...[
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.orangeAccent.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: Colors.orangeAccent.withOpacity(0.45)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded,
                            size: 15, color: Colors.orangeAccent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMsg!,
                            style: TextStyle(
                              color: textPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],

              Expanded(
                child: _step == 0
                    ? _buildExercisePickerStep(
                        textPrimary, muted, subtleBg, subtleBorder, btnFg)
                    : _buildConfigureStep(
                        isDark, textPrimary, muted, subtleBg, subtleBorder),
              ),

              // Rodapé de ação
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: BoxDecoration(
                  color: sheetBg,
                  border: Border(top: BorderSide(color: subtleBorder)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_step == 0) ...[
                      Row(
                        children: [
                          if (_selectedItems.isNotEmpty) ...[
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _step = 1;
                                    _errorMsg = null;
                                  });
                                },
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(46),
                                  side: BorderSide(
                                      color:
                                          widget.accentColor.withOpacity(0.5)),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: Text(
                                  "Séries / Bi-set",
                                  style: TextStyle(
                                    color: widget.accentColor,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            flex: 2,
                            child: SizedBox(
                              height: 46,
                              child: ElevatedButton(
                                onPressed: _selectedItems.isNotEmpty
                                    ? _startConfigured
                                    : null,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: widget.accentColor,
                                  foregroundColor: btnFg,
                                  disabledBackgroundColor: subtleBg,
                                  disabledForegroundColor: muted,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  elevation: 0,
                                ),
                                child: Text(
                                  _selectedItems.isEmpty
                                      ? "Selecione exercícios"
                                      : "Iniciar (${_selectedItems.length} exerc.)",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: _startConfigured,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: widget.accentColor,
                            foregroundColor: btnFg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          child: Text(
                            _saveAsTemplate
                                ? "Salvar Modelo e Iniciar"
                                : "Iniciar Treino (${_selectedItems.length} exerc.)",
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: _startEmpty,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        "Ou iniciar treino vazio (sem exercícios)",
                        style: TextStyle(
                          color: muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stepTab({
    required String label,
    required bool selected,
    required Color btnFg,
    required Color muted,
    required VoidCallback onTap,
    bool enabled = true,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onTap();
              }
            : null,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.4,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? widget.accentColor : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? btnFg : muted,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExercisePickerStep(
    Color textPrimary,
    Color muted,
    Color subtleBg,
    Color subtleBorder,
    Color btnFg,
  ) {
    final library = widget.provider.library;
    final musclesSet = <String>{'Todos'};
    for (final ex in library) {
      if (ex.muscle.trim().isNotEmpty) {
        musclesSet.add(ex.muscle.trim());
      }
    }
    final muscles = musclesSet.toList();

    final filtered = library.where((ex) {
      final matchesMuscle =
          _selectedMuscle == 'Todos' || ex.muscle.trim() == _selectedMuscle;
      final q = _query.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          ex.name.toLowerCase().contains(q) ||
          ex.muscle.toLowerCase().contains(q);
      return matchesMuscle && matchesQuery;
    }).toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _query = v),
            style: TextStyle(color: textPrimary, fontSize: 14),
            decoration: InputDecoration(
              hintText: "Buscar exercício...",
              hintStyle: TextStyle(color: muted, fontSize: 13.5),
              prefixIcon: Icon(Icons.search_rounded, color: muted, size: 20),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.clear_rounded, color: muted, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: subtleBg,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 32,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: muscles.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (_, idx) {
              final m = muscles[idx];
              final selected = m == _selectedMuscle;
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedMuscle = m);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? widget.accentColor.withOpacity(0.18)
                        : subtleBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? widget.accentColor : subtleBorder,
                    ),
                  ),
                  child: Text(
                    m,
                    style: TextStyle(
                      color: selected ? widget.accentColor : muted,
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    "Nenhum exercício encontrado.",
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                )
              : ListView.separated(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final ex = filtered[idx];
                    final selIndex = _indexOfExercise(ex.id);
                    final isSelected = selIndex != -1;
                    return GestureDetector(
                      onTap: () => _toggleExercise(ex),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? widget.accentColor.withOpacity(0.14)
                              : subtleBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color:
                                isSelected ? widget.accentColor : subtleBorder,
                            width: isSelected ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ex.name,
                                    style: TextStyle(
                                      color: textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w900
                                          : FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    ex.muscle,
                                    style:
                                        TextStyle(color: muted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              Container(
                                width: 24,
                                height: 24,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: widget.accentColor,
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  "${selIndex + 1}",
                                  style: TextStyle(
                                    color: btnFg,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              )
                            else
                              Icon(Icons.add_circle_outline_rounded,
                                  color: muted.withOpacity(0.55), size: 22),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildConfigureStep(
    bool isDark,
    Color textPrimary,
    Color muted,
    Color subtleBg,
    Color subtleBorder,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        ...List.generate(_selectedItems.length, (i) {
          final item = _selectedItems[i];
          final linkedPrev = _areLinked(i - 1, i);
          final linkedNext = _areLinked(i, i + 1);
          final inBiset = linkedPrev || linkedNext;

          return Column(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: inBiset
                      ? widget.accentColor.withOpacity(0.08)
                      : subtleBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: inBiset
                        ? widget.accentColor.withOpacity(0.55)
                        : subtleBorder,
                    width: inBiset ? 1.4 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: widget.accentColor.withOpacity(0.16),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            "${i + 1}",
                            style: TextStyle(
                              color: widget.accentColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.exercise.name,
                                style: TextStyle(
                                  color: textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Row(
                                children: [
                                  Text(
                                    item.exercise.muscle,
                                    style:
                                        TextStyle(color: muted, fontSize: 11),
                                  ),
                                  if (inBiset) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 1.5),
                                      decoration: BoxDecoration(
                                        color: widget.accentColor
                                            .withOpacity(0.18),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        "BI-SET",
                                        style: TextStyle(
                                          color: widget.accentColor,
                                          fontSize: 9,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (i > 0)
                          IconButton(
                            icon: Icon(Icons.arrow_upward_rounded,
                                size: 17, color: muted),
                            padding: const EdgeInsets.all(4),
                            constraints: const BoxConstraints(),
                            onPressed: () => _moveItem(i, i - 1),
                          ),
                        if (i < _selectedItems.length - 1)
                          IconButton(
                            icon: Icon(Icons.arrow_downward_rounded,
                                size: 17, color: muted),
                            padding: const EdgeInsets.all(4),
                            constraints: const BoxConstraints(),
                            onPressed: () => _moveItem(i, i + 1),
                          ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 18, color: Colors.redAccent),
                          padding: const EdgeInsets.all(4),
                          constraints: const BoxConstraints(),
                          onPressed: () => setState(() => _removeAt(i)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          "Séries:",
                          style: TextStyle(
                            color: muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 10),
                        _stepBtn(
                          icon: Icons.remove_rounded,
                          subtleBg: subtleBg,
                          subtleBorder: subtleBorder,
                          textPrimary: textPrimary,
                          onTap: item.sets > 1
                              ? () {
                                  HapticFeedback.selectionClick();
                                  setState(() => item.sets--);
                                }
                              : null,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            "${item.sets}",
                            style: TextStyle(
                              color: textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        _stepBtn(
                          icon: Icons.add_rounded,
                          subtleBg: subtleBg,
                          subtleBorder: subtleBorder,
                          textPrimary: textPrimary,
                          onTap: item.sets < 20
                              ? () {
                                  HapticFeedback.selectionClick();
                                  setState(() => item.sets++);
                                }
                              : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (i < _selectedItems.length - 1)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: GestureDetector(
                    onTap: () => _toggleBisetBetween(i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: linkedNext
                            ? widget.accentColor.withOpacity(0.18)
                            : subtleBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: linkedNext
                              ? widget.accentColor
                              : subtleBorder,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            linkedNext
                                ? Icons.link_rounded
                                : Icons.add_link_rounded,
                            size: 14,
                            color: linkedNext ? widget.accentColor : muted,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            linkedNext
                                ? "Bi-set ativo (sem descanso)"
                                : "Combinar em Bi-set",
                            style: TextStyle(
                              color: linkedNext ? widget.accentColor : muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(height: 8),
            ],
          );
        }),

        const SizedBox(height: 8),
        // Opção: Gerar novo modelo a partir deste treino livre
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _saveAsTemplate
                ? widget.accentColor.withOpacity(0.08)
                : subtleBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _saveAsTemplate
                  ? widget.accentColor.withOpacity(0.45)
                  : subtleBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.bookmark_add_rounded,
                      size: 18,
                      color: _saveAsTemplate ? widget.accentColor : muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Gerar novo modelo com este treino",
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: _saveAsTemplate,
                    activeColor: widget.accentColor,
                    onChanged: (val) {
                      setState(() {
                        _saveAsTemplate = val;
                        _errorMsg = null;
                        if (val && _templateNameCtrl.text.trim().isEmpty) {
                          _templateNameCtrl.text = _defaultTemplateName();
                        }
                      });
                    },
                  ),
                ],
              ),
              if (_saveAsTemplate) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _templateNameCtrl,
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    labelText: "Nome do novo modelo",
                    labelStyle: TextStyle(color: muted, fontSize: 12),
                    filled: true,
                    fillColor:
                        (isDark ? Colors.black : Colors.white).withOpacity(0.35),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: subtleBorder),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _stepBtn({
    required IconData icon,
    required Color subtleBg,
    required Color subtleBorder,
    required Color textPrimary,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap != null ? 1.0 : 0.35,
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: subtleBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: subtleBorder),
          ),
          child: Icon(icon, size: 16, color: textPrimary),
        ),
      ),
    );
  }
}
