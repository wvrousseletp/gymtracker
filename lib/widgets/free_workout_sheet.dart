import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../models/enums.dart';
import '../models/exercise.dart';
import '../models/routine.dart';
import '../providers/workout_provider.dart';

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
  String _query = '';
  String _selectedMuscle = 'Todos';
  LibraryExercise? _selectedExercise;
  int _selectedSets = 3;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _isCardioExercise(LibraryExercise ex) {
    return (ex.measurementType == MeasurementType.cardio ||
            ex.measurementType == MeasurementType.distance) &&
        ex.measurementType != MeasurementType.time;
  }

  void _startSelected() {
    final ex = _selectedExercise;
    if (ex == null) return;
    final isCardio = _isCardioExercise(ex);
    final routine = Routine(
      id: "free-${const Uuid().v4()}",
      name: "${ex.name} (Livre)",
      defaultRest: 60,
      isDynamicExercise: true,
      exercises: [
        RoutineExercise(
          id: "e-free-${const Uuid().v4()}",
          exerciseId: ex.id,
          sets: _selectedSets,
          reps: isCardio ? 30 : 10,
          rest: 60,
          weight: 0.0,
          isCardio: isCardio,
        ),
      ],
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

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.85,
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
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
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
                            "Escolha 1 exercício e a quantidade de séries",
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

              // Busca
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                            icon: Icon(Icons.clear_rounded,
                                color: muted, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: subtleBg,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),

              // Filtro por grupo muscular
              SizedBox(
                height: 34,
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
                            color: selected
                                ? widget.accentColor
                                : subtleBorder,
                          ),
                        ),
                        child: Text(
                          m,
                          style: TextStyle(
                            color: selected ? widget.accentColor : muted,
                            fontSize: 11.5,
                            fontWeight: selected
                                ? FontWeight.w900
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),

              // Lista de exercícios
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          "Nenhum exercício encontrado.",
                          style: TextStyle(color: muted, fontSize: 13),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (_, idx) {
                          final ex = filtered[idx];
                          final isSelected = _selectedExercise?.id == ex.id;
                          return GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _selectedExercise = ex;
                                if (_isCardioExercise(ex)) {
                                  _selectedSets = 1;
                                } else if (_selectedSets < 1) {
                                  _selectedSets = 3;
                                }
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 11),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? widget.accentColor.withOpacity(0.14)
                                    : subtleBg,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? widget.accentColor
                                      : subtleBorder,
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                          style: TextStyle(
                                              color: muted, fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(Icons.check_circle_rounded,
                                        color: widget.accentColor, size: 20)
                                  else
                                    Icon(Icons.radio_button_unchecked_rounded,
                                        color: muted.withOpacity(0.4),
                                        size: 20),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),

              // Painel inferior: Seletor de séries + Iniciar
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: BoxDecoration(
                  color: sheetBg,
                  border: Border(top: BorderSide(color: subtleBorder)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_selectedExercise != null) ...[
                      Row(
                        children: [
                          Text(
                            "Séries:",
                            style: TextStyle(
                              color: textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 10),
                          // Atalhos rápidos 1..5
                          ...List.generate(5, (i) {
                            final n = i + 1;
                            final sel = _selectedSets == n;
                            return Padding(
                              padding: const EdgeInsets.only(right: 5),
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _selectedSets = n);
                                },
                                child: Container(
                                  width: 30,
                                  height: 30,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: sel
                                        ? widget.accentColor
                                        : subtleBg,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: sel
                                          ? widget.accentColor
                                          : subtleBorder,
                                    ),
                                  ),
                                  child: Text(
                                    "$n",
                                    style: TextStyle(
                                      color: sel ? btnFg : textPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                          const Spacer(),
                          // Botões - / + para qualquer quantidade (1..20)
                          _stepBtn(
                            icon: Icons.remove_rounded,
                            subtleBg: subtleBg,
                            subtleBorder: subtleBorder,
                            textPrimary: textPrimary,
                            onTap: _selectedSets > 1
                                ? () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _selectedSets--);
                                  }
                                : null,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              "$_selectedSets",
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          _stepBtn(
                            icon: Icons.add_rounded,
                            subtleBg: subtleBg,
                            subtleBorder: subtleBorder,
                            textPrimary: textPrimary,
                            onTap: _selectedSets < 20
                                ? () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _selectedSets++);
                                  }
                                : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed:
                            _selectedExercise != null ? _startSelected : null,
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
                          _selectedExercise != null
                              ? "Iniciar (${_selectedSets}x ${_selectedExercise!.name})"
                              : "Selecione um exercício acima",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: _startEmpty,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        "Ou iniciar treino vazio (adicionar exercícios depois)",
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
