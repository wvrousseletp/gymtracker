import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/workout_log.dart';

class HistoryExportSheet extends StatefulWidget {
  final List<WorkoutLog> history;
  final Color accentColor;

  const HistoryExportSheet({
    super.key,
    required this.history,
    required this.accentColor,
  });

  static void show(
    BuildContext context, {
    required List<WorkoutLog> history,
    required Color accentColor,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => HistoryExportSheet(
        history: history,
        accentColor: accentColor,
      ),
    );
  }

  @override
  State<HistoryExportSheet> createState() => _HistoryExportSheetState();
}

class _HistoryExportSheetState extends State<HistoryExportSheet> {
  /// null = Todos os dias; >= 1 = últimos N dias
  int? _selectedDays = 30;
  bool _isCustomDays = false;
  int _customDays = 14;

  bool _includeWeights = true;
  bool _includeDetails = true;
  bool _includeSummaryHeader = true;
  bool _copied = false;

  static const List<int?> _presets = [7, 15, 30, 60, 90, null];

  int? get _effectiveDays => _isCustomDays ? _customDays : _selectedDays;

  List<WorkoutLog> _filteredLogs() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = _effectiveDays;
    final cutoff =
        days != null ? today.subtract(Duration(days: days - 1)) : null;

    final list = widget.history.where((log) {
      if (log.isRestDayLog) return false;
      final dt = DateTime.tryParse(log.date)?.toLocal();
      if (dt == null) return cutoff == null;
      if (cutoff == null) return true;
      final d = DateTime(dt.year, dt.month, dt.day);
      return !d.isBefore(cutoff);
    }).toList()
      ..sort((a, b) {
        final ad = DateTime.tryParse(a.date) ?? DateTime(0);
        final bd = DateTime.tryParse(b.date) ?? DateTime(0);
        return bd.compareTo(ad);
      });

    return list;
  }

  String _fmtNum(double v) =>
      v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(1);

  String _fmtVolume(double vol) {
    final rounded = vol.round().toString();
    // Formata milhar com ponto: 48320 -> 48.320
    final buf = StringBuffer();
    int count = 0;
    for (int i = rounded.length - 1; i >= 0; i--) {
      buf.write(rounded[i]);
      count++;
      if (count % 3 == 0 && i != 0) buf.write('.');
    }
    return buf.toString().split('').reversed.join();
  }

  String _fmtDuration(int seconds) {
    if (seconds <= 0) return '';
    final mins = (seconds / 60).round();
    if (mins < 60) return '$mins min';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}min';
  }

  String _typeLabel(String? rawType) {
    switch ((rawType ?? 'N').toUpperCase()) {
      case 'W':
        return 'Aquecimento';
      case 'D':
        return 'Drop-set';
      case 'A':
        return 'AMRAP';
      default:
        return '';
    }
  }

  String _buildExportText(List<WorkoutLog> logs) {
    if (logs.isEmpty) {
      return 'Nenhum treino encontrado para o período selecionado.';
    }

    final sb = StringBuffer();
    final days = _effectiveDays;
    final periodLabel =
        days == null ? 'Todo o histórico' : 'Últimos $days dias';

    if (_includeSummaryHeader) {
      final totalVol = logs.fold<double>(0.0, (s, l) => s + l.totalWeight);
      final totalMins =
          (logs.fold<int>(0, (s, l) => s + l.duration) / 60).round();
      final metaParts = <String>[
        '${logs.length} ${logs.length == 1 ? 'treino' : 'treinos'}',
        if (_includeWeights && totalVol > 0) 'Volume: ${_fmtVolume(totalVol)} kg',
        if (_includeDetails && totalMins > 0) 'Tempo total: $totalMins min',
      ];
      sb.writeln('📊 HISTÓRICO DE TREINOS — $periodLabel (${metaParts.join(' | ')})');
      sb.writeln();
    }

    for (int li = 0; li < logs.length; li++) {
      final log = logs[li];
      final dt = DateTime.tryParse(log.date)?.toLocal();
      final dateStr = dt != null
          ? '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}'
          : log.date;

      final headerExtras = <String>[];
      if (_includeDetails) {
        final dur = _fmtDuration(log.duration);
        if (dur.isNotEmpty) headerExtras.add(dur);
      }
      if (_includeWeights && log.totalWeight > 0) {
        headerExtras.add('${_fmtVolume(log.totalWeight)} kg');
      }
      final extraSuffix =
          headerExtras.isNotEmpty ? ' (${headerExtras.join(' | ')})' : '';
      sb.writeln('🏋️ ${log.name} — $dateStr$extraSuffix');

      for (final ex in log.exercises) {
        final muscleTag =
            ex.muscle.trim().isNotEmpty ? ' (${ex.muscle.trim()})' : '';
        sb.writeln('• ${ex.name}$muscleTag:');

        // Cardio
        final cardios =
            ex.performedCardios?.where((c) => c != null).toList() ?? [];
        if (cardios.isNotEmpty) {
          for (int ci = 0; ci < cardios.length; ci++) {
            final c = cardios[ci]!;
            final parts = <String>[];
            if (c.distanceKm > 0) parts.add('${_fmtNum(c.distanceKm)} km');
            if (c.durationSeconds > 0) {
              final mins = (c.durationSeconds / 60).round();
              parts.add('$mins min');
            }
            final prefix = cardios.length > 1 ? 'Sessão ${ci + 1}: ' : '';
            sb.writeln(
                '  - $prefix${parts.isNotEmpty ? parts.join(' • ') : 'Concluído'}');
          }
          continue;
        }

        final setCount =
            ex.completedSets > 0 ? ex.completedSets : ex.sets;
        if (setCount <= 0) {
          sb.writeln('  - 0 séries concluídas');
          continue;
        }

        double weightFor(int i) =>
            (ex.weightsPerSet != null && i < ex.weightsPerSet!.length)
                ? ex.weightsPerSet![i]
                : ex.weight;
        int repsFor(int i) =>
            (ex.repsPerSet != null && i < ex.repsPerSet!.length)
                ? ex.repsPerSet![i]
                : ex.reps;
        String typeFor(int i) =>
            (ex.setTypes != null && i < ex.setTypes!.length)
                ? ex.setTypes![i]
                : 'N';
        bool failedFor(int i) =>
            (ex.failureReport != null && i < ex.failureReport!.length)
                ? ex.failureReport![i]
                : false;
        int? failRepFor(int i) =>
            (ex.failureReps != null && i < ex.failureReps!.length)
                ? ex.failureReps![i]
                : null;
        int? rirFor(int i) =>
            (ex.rirPerSet != null && i < ex.rirPerSet!.length)
                ? ex.rirPerSet![i]
                : null;

        // Verifica se todas as séries são idênticas e sem metadados extras
        final firstW = weightFor(0);
        final firstR = repsFor(0);
        bool allUniform = true;
        for (int i = 0; i < setCount; i++) {
          final hasExtra = _includeDetails &&
              (_typeLabel(typeFor(i)).isNotEmpty ||
                  failedFor(i) ||
                  rirFor(i) != null);
          if (weightFor(i) != firstW || repsFor(i) != firstR || hasExtra) {
            allUniform = false;
            break;
          }
        }

        if (allUniform) {
          final wStr = (_includeWeights && firstW > 0)
              ? ' @ ${_fmtNum(firstW)} kg'
              : '';
          sb.writeln('  - ${setCount}x $firstR reps$wStr');
        } else {
          for (int i = 0; i < setCount; i++) {
            final w = weightFor(i);
            final r = repsFor(i);
            final tLbl = _includeDetails ? _typeLabel(typeFor(i)) : '';
            final typeSuffix = tLbl.isNotEmpty ? ' ($tLbl)' : '';

            final mainStr = (_includeWeights && w > 0)
                ? '${_fmtNum(w)} kg × $r reps'
                : '$r reps';

            final obs = <String>[];
            if (_includeDetails) {
              if (failedFor(i)) {
                final fr = failRepFor(i);
                obs.add(fr != null && fr > 0 ? 'Falha na rep $fr' : 'Falha');
              }
              final rir = rirFor(i);
              if (rir != null) {
                obs.add('RIR $rir');
              }
            }
            final obsStr = obs.isNotEmpty ? ' [${obs.join(', ')}]' : '';
            sb.writeln('  - Série ${i + 1}$typeSuffix: $mainStr$obsStr');
          }
        }
      }

      if (_includeDetails && log.notes.trim().isNotEmpty) {
        sb.writeln('  Notas: ${log.notes.trim()}');
      }

      if (li < logs.length - 1) {
        sb.writeln();
      }
    }

    return sb.toString().trimRight();
  }

  Future<void> _copyText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _copied = false);
    });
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
    final greenColor = isDark ? Colors.greenAccent : const Color(0xFF1E8E3E);

    final logs = _filteredLogs();
    final exportText = _buildExportText(logs);

    return Container(
      height: MediaQuery.of(context).size.height * 0.86,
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
                  color:
                      (isDark ? Colors.white : Colors.black).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 6),
              child: Row(
                children: [
                  Icon(Icons.content_copy_rounded,
                      color: widget.accentColor, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Exportar Histórico",
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          "Copie em texto para enviar ao personal ou à IA",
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

            // Seleção de período
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              child: Text(
                "PERÍODO",
                style: TextStyle(
                  color: muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            SizedBox(
              height: 34,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  ..._presets.map((days) {
                    final selected = !_isCustomDays && _selectedDays == days;
                    final label = days == null ? "Todos" : "$days dias";
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _isCustomDays = false;
                            _selectedDays = days;
                            _copied = false;
                          });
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
                            label,
                            style: TextStyle(
                              color: selected ? widget.accentColor : muted,
                              fontSize: 11.5,
                              fontWeight:
                                  selected ? FontWeight.w900 : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _isCustomDays = true;
                        _copied = false;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _isCustomDays
                            ? widget.accentColor.withOpacity(0.18)
                            : subtleBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _isCustomDays
                              ? widget.accentColor
                              : subtleBorder,
                        ),
                      ),
                      child: Text(
                        "Personalizado",
                        style: TextStyle(
                          color: _isCustomDays ? widget.accentColor : muted,
                          fontSize: 11.5,
                          fontWeight: _isCustomDays
                              ? FontWeight.w900
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (_isCustomDays) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: subtleBorder),
                  ),
                  child: Row(
                    children: [
                      Text(
                        "Quantidade de dias:",
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      _stepBtn(
                        icon: Icons.remove_rounded,
                        subtleBg: subtleBg,
                        subtleBorder: subtleBorder,
                        textPrimary: textPrimary,
                        onTap: _customDays > 1
                            ? () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _customDays--;
                                  _copied = false;
                                });
                              }
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          "$_customDays",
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
                        onTap: _customDays < 3650
                            ? () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _customDays++;
                                  _copied = false;
                                });
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 10),
            // Opções de conteúdo
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _optionChip(
                    label: "Cargas (kg)",
                    selected: _includeWeights,
                    subtleBg: subtleBg,
                    subtleBorder: subtleBorder,
                    muted: muted,
                    onTap: () => setState(() {
                      _includeWeights = !_includeWeights;
                      _copied = false;
                    }),
                  ),
                  _optionChip(
                    label: "Detalhes (RIR/Falha/Tipo)",
                    selected: _includeDetails,
                    subtleBg: subtleBg,
                    subtleBorder: subtleBorder,
                    muted: muted,
                    onTap: () => setState(() {
                      _includeDetails = !_includeDetails;
                      _copied = false;
                    }),
                  ),
                  _optionChip(
                    label: "Resumo p/ IA",
                    selected: _includeSummaryHeader,
                    subtleBg: subtleBg,
                    subtleBorder: subtleBorder,
                    muted: muted,
                    onTap: () => setState(() {
                      _includeSummaryHeader = !_includeSummaryHeader;
                      _copied = false;
                    }),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    "PRÉVIA (${logs.length} ${logs.length == 1 ? 'treino' : 'treinos'})",
                    style: TextStyle(
                      color: muted,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),

            // Prévia rolável do texto
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: subtleBorder),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      exportText,
                      style: TextStyle(
                        color: textPrimary.withOpacity(0.9),
                        fontSize: 11.5,
                        height: 1.4,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Rodapé com botão Copiar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed:
                      logs.isEmpty ? null : () => _copyText(exportText),
                  icon: Icon(
                    _copied
                        ? Icons.check_circle_rounded
                        : Icons.copy_all_rounded,
                    size: 19,
                  ),
                  label: Text(
                    _copied
                        ? "Copiado! Cole no Personal ou IA"
                        : "Copiar Texto (${logs.length} ${logs.length == 1 ? 'treino' : 'treinos'})",
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _copied ? greenColor : widget.accentColor,
                    foregroundColor: _copied
                        ? (greenColor.computeLuminance() > 0.5
                            ? Colors.black
                            : Colors.white)
                        : btnFg,
                    disabledBackgroundColor: subtleBg,
                    disabledForegroundColor: muted,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _optionChip({
    required String label,
    required bool selected,
    required Color subtleBg,
    required Color subtleBorder,
    required Color muted,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? widget.accentColor.withOpacity(0.14) : subtleBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? widget.accentColor.withOpacity(0.55)
                : subtleBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 14,
              color: selected ? widget.accentColor : muted,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: selected ? widget.accentColor : muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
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
