import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/exercise.dart';
import '../models/planner_state.dart';
import '../models/workout_log.dart';
import '../utils/pr_utils.dart';

class PremiumStrengthSetCard extends StatefulWidget {
  final int setIndex;
  final ActiveExercise ex;
  final LogExercise? ghostSet;
  final PersonalRecord? personalRecord;
  final bool isDone;
  final bool isActive;
  final bool isFailure;
  final Color accentColor;
  final VoidCallback onEditTap;
  final VoidCallback? onEditWeightTap;
  final VoidCallback? onEditRepsTap;
  final VoidCallback onDoneTap;
  final VoidCallback onFailureTap;
  final void Function(double weight, int reps)? onSaveValues;
  final void Function(String type)? onTypeChanged;
  final void Function(int? rir)? onRirChanged;
  final String? customDoneLabel;
  final double? progressionStep;

  const PremiumStrengthSetCard({
    super.key,
    required this.setIndex,
    required this.ex,
    this.ghostSet,
    this.personalRecord,
    required this.isDone,
    required this.isActive,
    required this.isFailure,
    required this.accentColor,
    required this.onEditTap,
    this.onEditWeightTap,
    this.onEditRepsTap,
    required this.onDoneTap,
    required this.onFailureTap,
    this.onSaveValues,
    this.onTypeChanged,
    this.onRirChanged,
    this.customDoneLabel,
    this.progressionStep,
  });

  @override
  State<PremiumStrengthSetCard> createState() => _PremiumStrengthSetCardState();
}

class _PremiumStrengthSetCardState extends State<PremiumStrengthSetCard> {
  Timer? _timerLeft;
  int _elapsedLeft = 0;
  bool _isRunningLeft = false;

  Timer? _timerRight;
  int _elapsedRight = 0;
  bool _isRunningRight = false;

  @override
  void dispose() {
    _timerLeft?.cancel();
    _timerRight?.cancel();
    super.dispose();
  }

  void _toggleTimer(int targetReps, {bool isRight = false}) {
    final isRunning = isRight ? _isRunningRight : _isRunningLeft;
    final timer = isRight ? _timerRight : _timerLeft;

    if (isRunning) {
      timer?.cancel();
      setState(() {
        if (isRight) {
          _isRunningRight = false;
        } else {
          _isRunningLeft = false;
        }
      });
      _saveLocalTime();
    } else {
      setState(() {
        if (isRight) {
          _isRunningRight = true;
        } else {
          _isRunningLeft = true;
        }
      });
      
      final newTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() {
          if (isRight) {
            _elapsedRight++;
          } else {
            _elapsedLeft++;
          }
        });
        _saveLocalTime();
        
        final currentElapsed = isRight ? _elapsedRight : _elapsedLeft;
        if (currentElapsed == targetReps) {
          if (isRight) {
            _timerRight?.cancel();
            setState(() => _isRunningRight = false);
          } else {
            _timerLeft?.cancel();
            setState(() => _isRunningLeft = false);
          }
          
          _playIsometryAlarm();
          
          final bothDone = widget.ex.isUnilateral 
              ? (_elapsedLeft >= targetReps && _elapsedRight >= targetReps)
              : true;
              
          if (bothDone) {
            widget.onDoneTap();
          }
        }
      });
      
      if (isRight) {
        _timerRight = newTimer;
      } else {
        _timerLeft = newTimer;
      }
    }
  }

  void _playIsometryAlarm() async {
    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);
    await Future.delayed(const Duration(milliseconds: 300));
    HapticFeedback.heavyImpact();
  }

  void _resetTimer({bool isRight = false}) {
    setState(() {
      if (isRight) {
        _timerRight?.cancel();
        _elapsedRight = 0;
        _isRunningRight = false;
      } else {
        _timerLeft?.cancel();
        _elapsedLeft = 0;
        _isRunningLeft = false;
      }
    });
    _saveLocalTime();
  }

  void _saveLocalTime() {
    if (widget.onSaveValues != null) {
      final weight = (widget.ex.weightsPerSet != null &&
              widget.setIndex < widget.ex.weightsPerSet!.length)
          ? widget.ex.weightsPerSet![widget.setIndex]
          : widget.ex.weight;
      final elapsed = _elapsedLeft > _elapsedRight ? _elapsedLeft : _elapsedRight;
      widget.onSaveValues!(weight, elapsed > 0 ? elapsed : widget.ex.reps);
    }
  }

  String _formatTime(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Widget _buildTimerRow({required bool isRight, required int targetSeconds}) {
    final elapsed = isRight ? _elapsedRight : _elapsedLeft;
    final isRunning = isRight ? _isRunningRight : _isRunningLeft;
    final progress = targetSeconds > 0 ? elapsed / targetSeconds : 0.0;
    final cappedProgress = progress.clamp(0.0, 1.0);
    
    return Container(
      margin: EdgeInsets.only(bottom: widget.ex.isUnilateral && !isRight ? 8.0 : 0.0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.02),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.06)),
      ),
      child: Row(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 50,
                height: 50,
                child: CircularProgressIndicator(
                  value: cappedProgress,
                  strokeWidth: 3.5,
                  backgroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05),
                  valueColor: AlwaysStoppedAnimation(
                    elapsed >= targetSeconds ? (Theme.of(context).brightness == Brightness.dark ? Colors.greenAccent : const Color(0xFF1E8E3E)) : widget.accentColor,
                  ),
                ),
              ),
              Text(
                _formatTime(elapsed > 0 ? elapsed : targetSeconds),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.ex.isUnilateral 
                    ? (isRight ? "LADO DIREITO" : "LADO ESQUERDO") 
                    : (isRunning ? "CRONÔMETRO ATIVO" : "ISOMETRIA"),
                  style: TextStyle(
                    color: isRunning ? widget.accentColor : (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF48484A)),
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isRunning ? "Tempo sob tensão correndo..." : "Toque para cronometrar a série",
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : const Color(0xFFAEAEB2)), fontSize: 10),
                ),
              ],
            ),
          ),
          Row(
            children: [
              if (elapsed > 0) ...[
                IconButton(
                  onPressed: () => _resetTimer(isRight: isRight),
                  icon: Icon(Icons.refresh_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : const Color(0xFF48484A)), size: 20),
                  tooltip: "Reiniciar",
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(8),
                ),
                const SizedBox(width: 4),
              ],
              IconButton(
                onPressed: () => _toggleTimer(targetSeconds, isRight: isRight),
                icon: Icon(
                  isRunning ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded,
                  color: isRunning ? Colors.orangeAccent : widget.accentColor,
                  size: 36,
                ),
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
              ),
            ],
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentType = (widget.ex.setTypes != null && widget.setIndex < widget.ex.setTypes!.length) ? widget.ex.setTypes![widget.setIndex] : 'N';
    final currentRir = (widget.ex.rirPerSet != null && widget.setIndex < widget.ex.rirPerSet!.length) ? widget.ex.rirPerSet![widget.setIndex] : null;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isWarmup = currentType.toUpperCase() == 'W';

    // Numeração limpa: séries de aquecimento mostram "AQUECIMENTO" (A);
    // séries válidas são numeradas a partir de 1 (ignorando aquecimentos).
    int workingSetNumber = 0;
    int totalWorkingSets = 0;
    for (int i = 0; i < widget.ex.sets; i++) {
      final t = (widget.ex.setTypes != null && i < widget.ex.setTypes!.length)
          ? widget.ex.setTypes![i].toUpperCase()
          : 'N';
      if (t != 'W') {
        totalWorkingSets++;
        if (i <= widget.setIndex) workingSetNumber++;
      }
    }
    if (totalWorkingSets == 0) totalWorkingSets = widget.ex.sets;
    if (workingSetNumber == 0) workingSetNumber = widget.setIndex + 1;

    Color getTypeColor(String type) {
      switch (type) {
        case 'W': return isDark ? Colors.amberAccent : const Color(0xFFD97706);
        case 'D': return isDark ? Colors.purpleAccent : const Color(0xFF7C3AED);
        case 'A': return Colors.redAccent;
        default: return isDark ? Colors.white54 : const Color(0xFF6E6E73);
      }
    }
    String getTypeLabel(String type) {
      switch (type) {
        case 'W': return "Aquecimento";
        case 'D': return "Drop-set";
        case 'A': return "AMRAP";
        default: return "Normal";
      }
    }

    final reps = (widget.ex.repsPerSet != null &&
            widget.setIndex < widget.ex.repsPerSet!.length)
        ? widget.ex.repsPerSet![widget.setIndex]
        : widget.ex.reps;
    final weight = (widget.ex.weightsPerSet != null &&
            widget.setIndex < widget.ex.weightsPerSet!.length)
        ? widget.ex.weightsPerSet![widget.setIndex]
        : widget.ex.weight;
    final isTime = widget.ex.measurementType == MeasurementType.time;
    final weightStr = weight > 0
        ? "${weight.toStringAsFixed(1).replaceAll('.0', '')} kg"
        : "- kg";
    final repsStr = isTime ? "$reps s" : "$reps reps";

    final bool isPrCandidate = isActiveSetPrCandidate(
      ex: widget.ex,
      setIndex: widget.setIndex,
      personalRecord: widget.personalRecord,
      ghostSet: widget.ghostSet,
    );

    final Color activeBorderColor = widget.isFailure
        ? Colors.redAccent.withOpacity(0.75)
        : isWarmup
            ? (isDark ? Colors.amberAccent : const Color(0xFFD97706)).withOpacity(0.7)
            : isPrCandidate
                ? (isDark ? const Color(0xff00e676) : const Color(0xFF1E8E3E)).withOpacity(0.75)
                : widget.accentColor.withOpacity(0.65);

    // ─── 1. SÉRIE ATIVA: HERO CARD (DESTAQUE TOTAL) ───
    if (widget.isActive) {
      final targetSeconds = reps;
      final Color headerPillColor = isWarmup
          ? (isDark ? Colors.amberAccent : const Color(0xFFD97706))
          : widget.accentColor;
      final Color headerPillText = headerPillColor.computeLuminance() > 0.5
          ? Colors.black
          : Colors.white;
      final Color prColor = isDark ? Colors.amberAccent : const Color(0xFFB45309);

      return RepaintBoundary(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
            color: isDark
                ? (isWarmup ? Colors.amber.withOpacity(0.08) : widget.accentColor.withOpacity(0.08))
                : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: activeBorderColor,
              width: 1.8,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? activeBorderColor.withOpacity(0.22)
                    : Colors.black.withOpacity(0.06),
                blurRadius: isDark ? 18 : 16,
                offset: Offset(0, isDark ? 0 : 6),
              )
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header (Série X de Y ou AQUECIMENTO + tipo clicável + PR/Falha)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 5),
                            decoration: BoxDecoration(
                              color: headerPillColor,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              isWarmup
                                  ? "A • AQUECIMENTO"
                                  : "SÉRIE $workingSetNumber DE $totalWorkingSets",
                              style: TextStyle(
                                color: headerPillText,
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          PopupMenuButton<String>(
                            enabled: widget.onTypeChanged != null,
                            position: PopupMenuPosition.under,
                            offset: const Offset(0, 4),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: (isDark ? Colors.white : Colors.black)
                                    .withOpacity(0.1),
                              ),
                            ),
                            color: isDark
                                ? const Color(0xFF222226)
                                : Colors.white,
                            onSelected: (selectedType) {
                              if (widget.onTypeChanged == null) return;
                              HapticFeedback.selectionClick();
                              widget.onTypeChanged!(selectedType);
                            },
                            itemBuilder: (ctx) {
                              const types = ['N', 'W', 'D', 'A'];
                              return types.map((t) {
                                final isSel = currentType == t;
                                final tColor = t == 'N'
                                    ? (isDark
                                        ? Colors.white70
                                        : const Color(0xFF1C1C1E))
                                    : getTypeColor(t);
                                return PopupMenuItem<String>(
                                  value: t,
                                  height: 40,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: t == 'N'
                                              ? (isDark
                                                  ? Colors.white38
                                                  : const Color(0xFF8E8E93))
                                              : tColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          getTypeLabel(t),
                                          style: TextStyle(
                                            color: tColor,
                                            fontSize: 13,
                                            fontWeight: isSel
                                                ? FontWeight.w900
                                                : FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      if (isSel)
                                        Icon(
                                          Icons.check_rounded,
                                          size: 16,
                                          color: widget.accentColor,
                                        ),
                                    ],
                                  ),
                                );
                              }).toList();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: currentType == 'N'
                                    ? (isDark ? Colors.white : Colors.black)
                                        .withOpacity(0.06)
                                    : getTypeColor(currentType)
                                        .withOpacity(0.14),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: currentType == 'N'
                                      ? (isDark ? Colors.white : Colors.black)
                                          .withOpacity(0.1)
                                      : getTypeColor(currentType)
                                          .withOpacity(0.45),
                                ),
                              ),
                              child: Text(
                                currentType == 'N'
                                    ? "NORMAL ▾"
                                    : "${getTypeLabel(currentType).toUpperCase()} ▾",
                                style: TextStyle(
                                  color: currentType == 'N'
                                      ? (isDark
                                          ? Colors.white70
                                          : const Color(0xFF48484A))
                                      : getTypeColor(currentType),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 9.5,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isPrCandidate)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.amber.withOpacity(isDark ? 0.18 : 0.16),
                          border: Border.all(
                              color: prColor.withOpacity(0.55)),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.emoji_events_rounded,
                                color: prColor, size: 13),
                            const SizedBox(width: 4),
                            Text(
                              "NOVO PR",
                              style: TextStyle(
                                color: prColor,
                                fontWeight: FontWeight.w900,
                                fontSize: 10,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (widget.isFailure)
                      Builder(builder: (context) {
                        final int? failRep =
                            widget.setIndex < widget.ex.failureReps.length
                                ? widget.ex.failureReps[widget.setIndex]
                                : null;
                        final String failLabel = (failRep != null && failRep > 0)
                            ? (isTime
                                ? "FALHA • ${failRep}s"
                                : "FALHA • $failRep REPS")
                            : "FALHA";
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withOpacity(0.16),
                            border: Border.all(
                                color: Colors.redAccent.withOpacity(0.55)),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.whatshot,
                                  color: Colors.redAccent, size: 13),
                              const SizedBox(width: 4),
                              Text(
                                failLabel,
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 10,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
                // Post-failure smart hint from previous set
                if (widget.setIndex > 0 &&
                    (widget.setIndex - 1) < widget.ex.failureReport.length &&
                    widget.ex.failureReport[widget.setIndex - 1])
                  Builder(builder: (context) {
                    final prevIdx = widget.setIndex - 1;
                    final int? prevFailRep =
                        prevIdx < widget.ex.failureReps.length
                            ? widget.ex.failureReps[prevIdx]
                            : null;
                    final wList = widget.ex.weightsPerSet;
                    final double prevWeight =
                        (wList != null && prevIdx < wList.length)
                            ? wList[prevIdx]
                            : widget.ex.weight;
                    final String hintText =
                        (prevFailRep != null && prevFailRep > 0)
                            ? (isTime
                                ? "Última série: falha em ${prevFailRep}s"
                                : "Última série: falha na $prevFailRepª rep")
                            : "Última série: houve falha";

                    final bool canSuggestDrop = !isTime &&
                        weight > 0 &&
                        widget.onSaveValues != null &&
                        weight >= prevWeight;
                    final double dropStep = weight >= 20
                        ? (((weight * 0.05) / 2.5).round().clamp(1, 4)) * 2.5
                        : (weight >= 10 ? 2.5 : 1.0);
                    final double suggestedWeight =
                        (weight - dropStep).clamp(0.0, weight);
                    final String dropLabel = dropStep % 1 == 0
                        ? "${dropStep.toInt()} kg"
                        : "${dropStep.toStringAsFixed(1)} kg";

                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.amber.withOpacity(isDark ? 0.12 : 0.14),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color:
                                Colors.amber.withOpacity(isDark ? 0.32 : 0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lightbulb_outline_rounded,
                              size: 14,
                              color: isDark
                                  ? Colors.amberAccent
                                  : const Color(0xFFB45309),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                hintText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.amberAccent
                                      : const Color(0xFF92400E),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (canSuggestDrop) ...[
                              const SizedBox(width: 8),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  widget.onSaveValues!(suggestedWeight, reps);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.amber
                                        .withOpacity(isDark ? 0.22 : 0.24),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: Colors.amber.withOpacity(0.55),
                                    ),
                                  ),
                                  child: Text(
                                    "-$dropLabel",
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.amberAccent
                                          : const Color(0xFF78350F),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  })
                else if (widget.progressionStep != null &&
                    widget.progressionStep! > 0 &&
                    !isWarmup &&
                    !isTime &&
                    weight > 0)
                  Builder(builder: (context) {
                    final step = widget.progressionStep!;
                    final stepLabel = step % 1 == 0
                        ? "${step.toInt()} kg"
                        : "${step.toStringAsFixed(1)} kg";
                    final greenColor =
                        isDark ? Colors.greenAccent : const Color(0xFF15803D);

                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: greenColor.withOpacity(isDark ? 0.12 : 0.10),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: greenColor.withOpacity(isDark ? 0.35 : 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.trending_up_rounded,
                                size: 15, color: greenColor),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                "Pronto para subir +$stepLabel",
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: greenColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (widget.onSaveValues != null) ...[
                              const SizedBox(width: 8),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  widget.onSaveValues!(weight + step, reps);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: greenColor.withOpacity(0.18),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                        color: greenColor.withOpacity(0.5)),
                                  ),
                                  child: Text(
                                    "+$stepLabel",
                                    style: TextStyle(
                                      color: greenColor,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }),

                const SizedBox(height: 14),

                // Reps, Weight (or Bodyweight) and tappable RIR Values
                Builder(builder: (context) {
                  final bool isBodyweight = !isTime &&
                      weight <= 0 &&
                      (widget.ghostSet == null || widget.ghostSet!.weight <= 0);
                  final dividerColor =
                      (isDark ? Colors.white : Colors.black).withOpacity(0.10);

                  void openRirPicker() {
                    if (widget.onRirChanged == null) {
                      widget.onEditTap();
                      return;
                    }
                    HapticFeedback.selectionClick();
                    showModalBottomSheet(
                      context: context,
                      backgroundColor:
                          isDark ? const Color(0xFF1C1C1E) : Colors.white,
                      shape: const RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(20)),
                      ),
                      builder: (ctx) {
                        const options = [
                          (0, "RIR 0", "No limite (+30s descanso)"),
                          (1, "RIR 1", "Quase no limite"),
                          (2, "RIR 2", "Bom esforço"),
                          (3, "RIR 3+", "Série confortável"),
                        ];
                        return SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Center(
                                  child: Container(
                                    width: 36,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: (isDark
                                              ? Colors.white
                                              : Colors.black)
                                          .withOpacity(0.18),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  "Repetições na Reserva (RIR)",
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF1C1C1E),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: options.map((opt) {
                                    final selected = currentRir == opt.$1;
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        widget.onRirChanged!(opt.$1);
                                        Navigator.pop(ctx);
                                      },
                                      child: Container(
                                        width: (MediaQuery.of(ctx).size.width -
                                                40) /
                                            2,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? widget.accentColor
                                                  .withOpacity(0.16)
                                              : (isDark
                                                      ? Colors.white
                                                      : Colors.black)
                                                  .withOpacity(0.05),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: selected
                                                ? widget.accentColor
                                                : (isDark
                                                        ? Colors.white
                                                        : Colors.black)
                                                    .withOpacity(0.08),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              opt.$2,
                                              style: TextStyle(
                                                color: selected
                                                    ? widget.accentColor
                                                    : (isDark
                                                        ? Colors.white
                                                        : const Color(
                                                            0xFF1C1C1E)),
                                                fontSize: 13,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                            Text(
                                              opt.$3,
                                              style: TextStyle(
                                                color: isDark
                                                    ? Colors.white54
                                                    : const Color(0xFF6E6E73),
                                                fontSize: 10,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                                if (currentRir != null) ...[
                                  const SizedBox(height: 8),
                                  TextButton(
                                    onPressed: () {
                                      widget.onRirChanged!(null);
                                      Navigator.pop(ctx);
                                    },
                                    child: Text(
                                      "Limpar RIR",
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white54
                                            : const Color(0xFF6E6E73),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  }

                  double? ghostWeightForSet;
                  int? ghostRepsForSet;
                  if (widget.ghostSet != null) {
                    final g = widget.ghostSet!;
                    if (g.weightsPerSet != null &&
                        g.weightsPerSet!.isNotEmpty) {
                      final idx =
                          widget.setIndex.clamp(0, g.weightsPerSet!.length - 1);
                      ghostWeightForSet = g.weightsPerSet![idx];
                    } else {
                      ghostWeightForSet = g.weight;
                    }
                    if (g.repsPerSet != null && g.repsPerSet!.isNotEmpty) {
                      final idx =
                          widget.setIndex.clamp(0, g.repsPerSet!.length - 1);
                      ghostRepsForSet = g.repsPerSet![idx];
                    } else {
                      ghostRepsForSet = g.reps;
                    }
                  }

                  final double? prevWeight = widget.setIndex > 0
                      ? ((widget.ex.weightsPerSet != null &&
                              widget.setIndex - 1 <
                                  widget.ex.weightsPerSet!.length)
                          ? widget.ex.weightsPerSet![widget.setIndex - 1]
                          : widget.ex.weight)
                      : ghostWeightForSet;
                  final int? prevReps = widget.setIndex > 0
                      ? ((widget.ex.repsPerSet != null &&
                              widget.setIndex - 1 <
                                  widget.ex.repsPerSet!.length)
                          ? widget.ex.repsPerSet![widget.setIndex - 1]
                          : widget.ex.reps)
                      : ghostRepsForSet;

                  final primaryText =
                      isDark ? Colors.white : const Color(0xFF1C1C1E);
                  final mutedText =
                      isDark ? Colors.white54 : const Color(0xFF6E6E73);
                  final weightDisplay = weight > 0
                      ? weight.toStringAsFixed(1).replaceAll('.0', '')
                      : "-";

                  Widget inlineStepBtn(
                    String label,
                    VoidCallback onTap, {
                    bool accented = false,
                  }) {
                    return Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(9),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onTap();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: accented
                                ? widget.accentColor
                                    .withOpacity(isDark ? 0.18 : 0.14)
                                : (isDark ? Colors.white : Colors.black)
                                    .withOpacity(0.06),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: accented
                                  ? widget.accentColor
                                  : (isDark
                                      ? Colors.white70
                                      : const Color(0xFF3C3C43)),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  final showWeightCard = !isTime || weight > 0;

                  return Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── BLOCO 1: CARGA (com destaque visual) ──
                          if (showWeightCard) ...[
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                                decoration: BoxDecoration(
                                  color: widget.accentColor
                                      .withOpacity(isDark ? 0.11 : 0.08),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: widget.accentColor
                                        .withOpacity(isDark ? 0.34 : 0.28),
                                    width: 1.2,
                                  ),
                                ),
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: widget.onEditWeightTap ?? widget.onEditTap,
                                  child: Column(
                                    children: [
                                      InkWell(
                                        onTap: widget.onEditWeightTap ?? widget.onEditTap,
                                        borderRadius: BorderRadius.circular(12),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 2),
                                        child: Column(
                                          children: [
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  isBodyweight
                                                      ? Icons
                                                          .accessibility_new_rounded
                                                      : Icons
                                                          .fitness_center_rounded,
                                                  size: 13,
                                                  color: widget.accentColor,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  isBodyweight
                                                      ? "PESO CORP."
                                                      : "CARGA",
                                                  style: TextStyle(
                                                    color: widget.accentColor,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: 0.9,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            if (isBodyweight)
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 6),
                                                child: Text(
                                                  "Corporal",
                                                  style: TextStyle(
                                                    color: widget.accentColor,
                                                    fontSize: 20,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              )
                                            else
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.baseline,
                                                textBaseline:
                                                    TextBaseline.alphabetic,
                                                children: [
                                                  Text(
                                                    weightDisplay,
                                                    style: TextStyle(
                                                      color: widget.accentColor,
                                                      fontSize: 34,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      height: 1.05,
                                                      fontFeatures: const [
                                                        FontFeature
                                                            .tabularFigures()
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 3),
                                                  Text(
                                                    "kg",
                                                    style: TextStyle(
                                                      color: widget.accentColor
                                                          .withOpacity(0.75),
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            const SizedBox(height: 4),
                                            Text(
                                              (ghostWeightForSet != null &&
                                                      ghostWeightForSet > 0)
                                                  ? "Último: ${ghostWeightForSet.toStringAsFixed(1).replaceAll('.0', '')} kg"
                                                  : (isBodyweight
                                                      ? "Sem carga extra"
                                                      : "Toque p/ digitar"),
                                              style: TextStyle(
                                                color: mutedText.withOpacity(0.8),
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (widget.onSaveValues != null) ...[
                                      const SizedBox(height: 8),
                                      Row(
                                        children: isBodyweight
                                            ? [
                                                inlineStepBtn(
                                                  "+ Adicionar carga",
                                                  () => widget.onSaveValues!(
                                                      5.0, reps),
                                                  accented: true,
                                                ),
                                              ]
                                            : [
                                                inlineStepBtn(
                                                  "−2.5",
                                                  () => widget.onSaveValues!(
                                                    (weight - 2.5)
                                                        .clamp(0.0, 999.0),
                                                    reps,
                                                  ),
                                                  accented: true,
                                                ),
                                                const SizedBox(width: 6),
                                                inlineStepBtn(
                                                  "+2.5",
                                                  () => widget.onSaveValues!(
                                                    (weight + 2.5)
                                                        .clamp(0.0, 999.0),
                                                    reps,
                                                  ),
                                                  accented: true,
                                                ),
                                              ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            ),
                            const SizedBox(width: 10),
                          ],

                          // ── BLOCO 2: REPETIÇÕES / TEMPO (neutro) ──
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                              decoration: BoxDecoration(
                                color: (isDark ? Colors.white : Colors.black)
                                    .withOpacity(0.04),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: (isDark ? Colors.white : Colors.black)
                                      .withOpacity(0.09),
                                  width: 1.1,
                                ),
                              ),
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: widget.onEditRepsTap ?? widget.onEditTap,
                                child: Column(
                                  children: [
                                    InkWell(
                                      onTap: widget.onEditRepsTap ?? widget.onEditTap,
                                      borderRadius: BorderRadius.circular(12),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 2),
                                      child: Column(
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                isTime
                                                    ? Icons.timer_outlined
                                                    : Icons.repeat_rounded,
                                                size: 13,
                                                color: mutedText,
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                isTime ? "TEMPO" : "REPS",
                                                style: TextStyle(
                                                  color: mutedText,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 0.9,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.baseline,
                                            textBaseline:
                                                TextBaseline.alphabetic,
                                            children: [
                                              Text(
                                                "$reps",
                                                style: TextStyle(
                                                  color: primaryText,
                                                  fontSize: 34,
                                                  fontWeight: FontWeight.w900,
                                                  height: 1.05,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures()
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 3),
                                              Text(
                                                isTime ? "s" : "reps",
                                                style: TextStyle(
                                                  color: mutedText,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            (ghostRepsForSet != null &&
                                                    ghostRepsForSet > 0)
                                                ? (isTime
                                                    ? "Último: ${ghostRepsForSet}s"
                                                    : "Último: $ghostRepsForSet reps")
                                                : "Toque p/ digitar",
                                            style: TextStyle(
                                              color: mutedText.withOpacity(0.8),
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (widget.onSaveValues != null) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        inlineStepBtn(
                                          isTime ? "−5s" : "−1",
                                          () {
                                            final delta = isTime ? 5 : 1;
                                            widget.onSaveValues!(weight,
                                                (reps - delta).clamp(1, 999));
                                          },
                                        ),
                                        const SizedBox(width: 6),
                                        inlineStepBtn(
                                          isTime ? "+5s" : "+1",
                                          () {
                                            final delta = isTime ? 5 : 1;
                                            widget.onSaveValues!(weight,
                                                (reps + delta).clamp(1, 999));
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            ),
                          ),
                        ],
                      ),

                      // ── FAIXA COMPACTA: RIR + COPIAR ANTERIOR + EDITAR ──
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            InkWell(
                              onTap: openRirPicker,
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: currentRir != null
                                      ? widget.accentColor
                                          .withOpacity(isDark ? 0.16 : 0.12)
                                      : (isDark ? Colors.white : Colors.black)
                                          .withOpacity(0.05),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: currentRir != null
                                        ? widget.accentColor.withOpacity(0.45)
                                        : dividerColor,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      currentRir != null
                                          ? "RIR $currentRir ▾"
                                          : "RIR: — ▾",
                                      style: TextStyle(
                                        color: currentRir != null
                                            ? widget.accentColor
                                            : mutedText,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Spacer(),
                            if (widget.onSaveValues != null &&
                                prevWeight != null &&
                                prevReps != null &&
                                (prevWeight > 0 || prevReps > 0)) ...[
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  widget.onSaveValues!(prevWeight, prevReps);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: widget.accentColor.withOpacity(0.14),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                        color: widget.accentColor
                                            .withOpacity(0.35)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.content_copy_rounded,
                                          size: 12, color: widget.accentColor),
                                      const SizedBox(width: 4),
                                      Text(
                                        widget.setIndex > 0
                                            ? "Copiar ant."
                                            : "Usar último",
                                        style: TextStyle(
                                          color: widget.accentColor,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            InkWell(
                              onTap: widget.onEditTap,
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 6),
                                decoration: BoxDecoration(
                                  color: (isDark ? Colors.white : Colors.black)
                                      .withOpacity(0.05),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: dividerColor),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.edit_outlined,
                                        size: 13, color: mutedText),
                                    const SizedBox(width: 4),
                                    Text(
                                      "Editar",
                                      style: TextStyle(
                                        color: mutedText,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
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
                  );
                }),
                // ─── CRONÔMETRO INLINE PARA ISOMETRIA ───
                if (isTime) ...[
                  const SizedBox(height: 12),
                  if (widget.ex.isUnilateral) ...[
                    _buildTimerRow(isRight: false, targetSeconds: targetSeconds),
                    _buildTimerRow(isRight: true, targetSeconds: targetSeconds),
                  ] else ...[
                    _buildTimerRow(isRight: false, targetSeconds: targetSeconds),
                  ],
                  const SizedBox(height: 10),
                ],
                // Action Buttons
                Row(
                  children: [
                    // Failure Button
                    Expanded(
                      flex: 1,
                      child: OutlinedButton.icon(
                        onPressed: widget.onFailureTap,
                        icon: Icon(
                          Icons.whatshot,
                          size: 17,
                          color: widget.isFailure
                              ? Colors.white
                              : Colors.redAccent,
                        ),
                        label: Text(
                          "FALHA",
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: widget.isFailure
                                ? Colors.white
                                : Colors.redAccent,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: widget.isFailure
                              ? Colors.redAccent
                              : Colors.redAccent.withOpacity(0.08),
                          side: BorderSide(
                            color: widget.isFailure
                                ? Colors.redAccent
                                : Colors.redAccent.withOpacity(0.45),
                            width: 1.4,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Done Button
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          _timerLeft?.cancel();
                          _timerRight?.cancel();
                          setState(() {
                            _isRunningLeft = false;
                            _isRunningRight = false;
                          });
                          widget.onDoneTap();
                        },
                        icon: Icon(
                          Icons.check_circle_rounded,
                          size: 20,
                          color: headerPillText,
                        ),
                        label: Text(
                          widget.customDoneLabel ??
                              (isWarmup ? "CONCLUIR AQUEC." : "CONCLUIR SÉRIE"),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            color: headerPillText,
                            letterSpacing: 0.4,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: headerPillColor,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: isDark ? 6 : 2,
                          shadowColor: headerPillColor.withOpacity(0.35),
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

    // ─── 2. SÉRIE CONCLUÍDA: LINHA COMPACTA ELEGANTE ───
    if (widget.isDone) {
      final badgeChar = isWarmup ? 'A' : currentType;
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: widget.isFailure
                ? Colors.redAccent.withOpacity(0.35)
                : isWarmup
                    ? getTypeColor('W').withOpacity(0.35)
                    : (isDark ? Colors.greenAccent : const Color(0xFF1E8E3E)).withOpacity(0.28),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            // Checkmark Icon or Type Badge
            currentType == 'N' ? Icon(
              widget.isFailure ? Icons.whatshot : Icons.check_circle_rounded,
              color: widget.isFailure ? Colors.redAccent : (isDark ? Colors.greenAccent : const Color(0xFF1E8E3E)),
              size: 20,
            ) : Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: getTypeColor(currentType).withOpacity(0.18), borderRadius: BorderRadius.circular(5)),
              child: Text(badgeChar, style: TextStyle(color: getTypeColor(currentType), fontWeight: FontWeight.w900, fontSize: 11)),
            ),
            const SizedBox(width: 10),
            // Set name
            Text(
              isWarmup ? "Aquec." : "Série $workingSetNumber",
              style: TextStyle(
                color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
            const SizedBox(width: 10),
            // Values summary
            Expanded(
              child: Builder(builder: (context) {
                final int? failRep =
                    widget.setIndex < widget.ex.failureReps.length
                        ? widget.ex.failureReps[widget.setIndex]
                        : null;
                final bool hasFailRep =
                    widget.isFailure && failRep != null && failRep > 0;
                return Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.06),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              if (!isTime || weight > 0) ...[
                                TextSpan(
                                  text: weight > 0 ? weightStr : "Peso corp.",
                                  style: TextStyle(
                                    color: weight > 0
                                        ? widget.accentColor
                                        : (isDark
                                            ? Colors.white70
                                            : const Color(0xFF3C3C43)),
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12.5,
                                  ),
                                ),
                                TextSpan(
                                  text: " × ",
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white38
                                        : const Color(0xFF8E8E93),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                              if (hasFailRep) ...[
                                TextSpan(
                                  text: isTime ? "${failRep}s" : "$failRep",
                                  style: const TextStyle(
                                    color: Colors.redAccent,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12.5,
                                  ),
                                ),
                                TextSpan(
                                  text: isTime
                                      ? "/${reps}s"
                                      : "/$reps reps",
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white54
                                        : const Color(0xFF6E6E73),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ] else
                                TextSpan(
                                  text: repsStr,
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF1C1C1E),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              if (currentRir != null)
                                TextSpan(
                                  text: " • RIR $currentRir",
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white54
                                        : const Color(0xFF6E6E73),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (widget.isFailure) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          hasFailRep
                              ? (isTime
                                  ? "Falha ${failRep}s"
                                  : "Falha $failRepª")
                              : "Falha",
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.w800,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              }),
            ),
            // Edit button
            IconButton(
              onPressed: widget.onEditTap,
              icon: Icon(Icons.edit_outlined,
                  color: isDark ? Colors.white38 : const Color(0xFF8E8E93), size: 18),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              tooltip: "Editar série",
            ),
            const SizedBox(width: 8),
            // Reopen / Undo button
            IconButton(
              onPressed: widget.onDoneTap,
              icon: Icon(Icons.undo_rounded,
                  color: isDark ? Colors.white38 : const Color(0xFF8E8E93), size: 18),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              tooltip: "Reabrir série",
            ),
          ],
        ),
      );
    }

    // ─── 3. SÉRIE FUTURA: PRÉVIA COMPACTA E DISCRETA ───
    final pendingBadgeChar = isWarmup ? 'A' : currentType;
    return InkWell(
      onTap: widget.onEditTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withOpacity(0.025) : Colors.black.withOpacity(0.025),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isWarmup
                ? getTypeColor('W').withOpacity(0.35)
                : (isDark ? Colors.white : Colors.black).withOpacity(0.06),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            // Hollow bullet or Type Badge
            currentType == 'N' ? Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark ? Colors.white24 : const Color(0xFFC7C7CC),
                  width: 1.5,
                ),
              ),
            ) : PopupMenuButton<String>(
              enabled: widget.onTypeChanged != null,
              position: PopupMenuPosition.under,
              offset: const Offset(0, 4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: (isDark ? Colors.white : Colors.black)
                      .withOpacity(0.1),
                ),
              ),
              color: isDark ? const Color(0xFF222226) : Colors.white,
              onSelected: (selectedType) {
                if (widget.onTypeChanged == null) return;
                HapticFeedback.selectionClick();
                widget.onTypeChanged!(selectedType);
              },
              itemBuilder: (ctx) {
                const types = ['N', 'W', 'D', 'A'];
                return types.map((t) {
                  final isSel = currentType == t;
                  final tColor = t == 'N'
                      ? (isDark ? Colors.white70 : const Color(0xFF1C1C1E))
                      : getTypeColor(t);
                  return PopupMenuItem<String>(
                    value: t,
                    height: 40,
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: t == 'N'
                                ? (isDark
                                    ? Colors.white38
                                    : const Color(0xFF8E8E93))
                                : tColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            getTypeLabel(t),
                            style: TextStyle(
                              color: tColor,
                              fontSize: 13,
                              fontWeight:
                                  isSel ? FontWeight.w900 : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (isSel)
                          Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: widget.accentColor,
                          ),
                      ],
                    ),
                  );
                }).toList();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                    color: getTypeColor(currentType).withOpacity(0.18),
                    borderRadius: BorderRadius.circular(5)),
                child: Text(pendingBadgeChar,
                    style: TextStyle(
                        color: getTypeColor(currentType),
                        fontWeight: FontWeight.w900,
                        fontSize: 10)),
              ),
            ),
            const SizedBox(width: 10),
            // Set label
            Text(
              isWarmup ? "Aquec." : "Série $workingSetNumber",
              style: TextStyle(
                color: isWarmup
                    ? getTypeColor('W')
                    : (isDark ? Colors.white60 : const Color(0xFF48484A)),
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const SizedBox(width: 10),
            // Planned stats
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    if (!isTime || weight > 0) ...[
                      TextSpan(
                        text: weight > 0 ? weightStr : "Peso corp.",
                        style: TextStyle(
                          color: weight > 0
                              ? widget.accentColor.withOpacity(0.85)
                              : (isDark
                                  ? Colors.white54
                                  : const Color(0xFF6E6E73)),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      TextSpan(
                        text: " × ",
                        style: TextStyle(
                          color: isDark
                              ? Colors.white24
                              : const Color(0xFFAEAEB2),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    TextSpan(
                      text: repsStr,
                      style: TextStyle(
                        color:
                            isDark ? Colors.white54 : const Color(0xFF6E6E73),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Edit action
            Icon(
              Icons.edit_outlined,
              color: isDark ? Colors.white24 : const Color(0xFFC7C7CC),
              size: 16,
            ),
          ],
        ),
      ),
    );
  }
}
