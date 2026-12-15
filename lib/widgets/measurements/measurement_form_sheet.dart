import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/medidas.dart';
import 'measurement_guide_data.dart';
import 'measurement_guide_sheet.dart';

class MeasurementFormSheet extends StatefulWidget {
  final Color accentColor;
  final BodyMeasurement? existing;
  final BodyMeasurement? lastReference;
  final void Function(BodyMeasurement result) onSave;

  const MeasurementFormSheet({
    super.key,
    required this.accentColor,
    this.existing,
    this.lastReference,
    required this.onSave,
  });

  static void show(
    BuildContext context, {
    required Color accentColor,
    BodyMeasurement? existing,
    BodyMeasurement? lastReference,
    required void Function(BodyMeasurement result) onSave,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MeasurementFormSheet(
        accentColor: accentColor,
        existing: existing,
        lastReference: lastReference,
        onSave: onSave,
      ),
    );
  }

  @override
  State<MeasurementFormSheet> createState() => _MeasurementFormSheetState();
}

class _MeasurementFormSheetState extends State<MeasurementFormSheet> {
  static const String _heightPrefsKey = 'measurement_user_height_cm_v1';
  static const String _sexPrefsKey = 'measurement_user_sex_v1';

  late final TextEditingController _weightCtrl;
  late final TextEditingController _fatCtrl;
  late final TextEditingController _neckCtrl;
  late final TextEditingController _shouldersCtrl;
  late final TextEditingController _chestCtrl;
  late final TextEditingController _waistCtrl;
  late final TextEditingController _abdomenCtrl;
  late final TextEditingController _hipsCtrl;
  late final TextEditingController _bEsqCtrl;
  late final TextEditingController _bDirCtrl;
  late final TextEditingController _cEsqCtrl;
  late final TextEditingController _cDirCtrl;
  late final TextEditingController _pEsqCtrl;
  late final TextEditingController _pDirCtrl;

  late DateTime _selectedDate;
  bool _isGuidedMode = false;
  int _guidedStep = 0;

  double? _savedHeightCm;
  bool _isMale = true;
  String? _feedbackMsg;

  static const List<String> _guidedOrder = [
    'peso',
    'pescoco',
    'ombros',
    'peito',
    'cintura',
    'abdomen',
    'quadril',
    'braco',
    'coxa',
    'panturrilha',
    'gordura',
  ];

  @override
  void initState() {
    super.initState();
    String valStr(double? val) {
      if (val == null || val == 0.0) return '';
      return val % 1 == 0 ? val.toInt().toString() : val.toString();
    }
    final e = widget.existing;
    _weightCtrl = TextEditingController(text: valStr(e?.peso));
    _fatCtrl = TextEditingController(text: valStr(e?.gordura));
    _neckCtrl = TextEditingController(text: valStr(e?.pescoco));
    _shouldersCtrl = TextEditingController(text: valStr(e?.ombros));
    _chestCtrl = TextEditingController(text: valStr(e?.peito));
    _waistCtrl = TextEditingController(text: valStr(e?.cintura));
    _abdomenCtrl = TextEditingController(text: valStr(e?.abdomen));
    _hipsCtrl = TextEditingController(text: valStr(e?.quadril));
    _bEsqCtrl = TextEditingController(text: valStr(e?.bracoEsq));
    _bDirCtrl = TextEditingController(text: valStr(e?.bracoDir));
    _cEsqCtrl = TextEditingController(text: valStr(e?.coxaEsq));
    _cDirCtrl = TextEditingController(text: valStr(e?.coxaDir));
    _pEsqCtrl = TextEditingController(text: valStr(e?.panturrilhaEsq));
    _pDirCtrl = TextEditingController(text: valStr(e?.panturrilhaDir));

    _selectedDate = (e != null ? DateTime.tryParse(e.date) : null) ??
        DateTime.now();
    _loadNavyPrefs();
  }

  Future<void> _loadNavyPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final h = prefs.getDouble(_heightPrefsKey);
    final sex = prefs.getString(_sexPrefsKey);
    if (!mounted) return;
    setState(() {
      _savedHeightCm = h;
      _isMale = (sex ?? 'M') != 'F';
    });
  }

  @override
  void dispose() {
    for (final c in [
      _weightCtrl,
      _fatCtrl,
      _neckCtrl,
      _shouldersCtrl,
      _chestCtrl,
      _waistCtrl,
      _abdomenCtrl,
      _hipsCtrl,
      _bEsqCtrl,
      _bDirCtrl,
      _cEsqCtrl,
      _cDirCtrl,
      _pEsqCtrl,
      _pDirCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  double _parseDouble(String value) {
    final normalized = value.trim().replaceAll(',', '.');
    return double.tryParse(normalized) ?? 0.0;
  }

  String _formatDateIso(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatDateBr(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  String? _lastHint(double? val, String unit) {
    if (val == null || val <= 0) return null;
    final formatted = val % 1 == 0 ? val.toInt().toString() : val.toStringAsFixed(1);
    return 'Último: $formatted $unit';
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<bool> _openNavyProfileDialog() async {
    double? heightCm = _savedHeightCm;
    bool isMale = _isMale;
    final hCtrl = TextEditingController(
        text: heightCm != null ? heightCm.toStringAsFixed(0) : '');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) {
        final isDark = Theme.of(dCtx).brightness == Brightness.dark;
        final textPrimary =
            isDark ? Colors.white : const Color(0xFF1C1C1E);
        bool localMale = isMale;
        return StatefulBuilder(
          builder: (ctx, setDState) => AlertDialog(
            backgroundColor:
                isDark ? const Color(0xFF1C1C1E) : Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18)),
            title: Text(
              "Estimar % de Gordura",
              style: TextStyle(
                  color: textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w900),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Usamos o método da Marinha Americana (Pescoço + Cintura/Abdômen + Altura).",
                  style: TextStyle(
                    color: isDark ? Colors.white60 : const Color(0xFF6E6E73),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Text("Masculino"),
                        selected: localMale,
                        onSelected: (_) => setDState(() => localMale = true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text("Feminino"),
                        selected: !localMale,
                        onSelected: (_) => setDState(() => localMale = false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: hCtrl,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  style: TextStyle(color: textPrimary),
                  decoration: const InputDecoration(
                    labelText: "Sua altura (cm) — ex.: 178",
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dCtx, false),
                child: const Text("Cancelar"),
              ),
              ElevatedButton(
                onPressed: () {
                  isMale = localMale;
                  heightCm = _parseDouble(hCtrl.text);
                  Navigator.pop(dCtx, true);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.accentColor,
                  foregroundColor: widget.accentColor.computeLuminance() > 0.5
                      ? Colors.black
                      : Colors.white,
                ),
                child: const Text("Salvar"),
              ),
            ],
          ),
        );
      },
    );
    hCtrl.dispose();
    if (confirmed != true || heightCm == null || heightCm! < 120) {
      return false;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_heightPrefsKey, heightCm!);
    await prefs.setString(_sexPrefsKey, isMale ? 'M' : 'F');
    if (mounted) {
      setState(() {
        _savedHeightCm = heightCm;
        _isMale = isMale;
      });
    }
    return true;
  }

  Future<void> _estimateBodyFat({bool forceEditProfile = false}) async {
    if (forceEditProfile || _savedHeightCm == null || _savedHeightCm! < 120) {
      final ok = await _openNavyProfileDialog();
      if (!ok) return;
    }

    final double heightCm = _savedHeightCm!;
    final bool isMale = _isMale;
    final double neck = _parseDouble(_neckCtrl.text);
    final double abdomen = _parseDouble(_abdomenCtrl.text);
    final double waist = _parseDouble(_waistCtrl.text);
    final double hips = _parseDouble(_hipsCtrl.text);

    final primaryWaist = isMale
        ? (abdomen > 0 ? abdomen : waist)
        : (waist > 0 ? waist : abdomen);

    final estimated = MeasurementGuideData.estimateBodyFatNavy(
      isMale: isMale,
      heightCm: heightCm,
      neckCm: neck,
      waistOrAbdomenCm: primaryWaist,
      hipCm: hips,
    );

    if (estimated == null) {
      if (!mounted) return;
      final needed = isMale
          ? "Pescoço e Abdômen/Cintura (maiores que o pescoço)"
          : "Pescoço, Cintura e Quadril";
      setState(() {
        _feedbackMsg =
            "Preencha $needed primeiro para estimar o % de gordura.";
      });
      return;
    }

    HapticFeedback.lightImpact();
    setState(() {
      _feedbackMsg = null;
      _fatCtrl.text = estimated.toStringAsFixed(1);
    });
  }

  void _save() {
    final m = BodyMeasurement(
      id: widget.existing?.id ?? "med-${DateTime.now().millisecondsSinceEpoch}",
      date: _formatDateIso(_selectedDate),
      peso: _parseDouble(_weightCtrl.text),
      gordura: _parseDouble(_fatCtrl.text),
      pescoco: _parseDouble(_neckCtrl.text),
      ombros: _parseDouble(_shouldersCtrl.text),
      peito: _parseDouble(_chestCtrl.text),
      cintura: _parseDouble(_waistCtrl.text),
      abdomen: _parseDouble(_abdomenCtrl.text),
      quadril: _parseDouble(_hipsCtrl.text),
      bracoEsq: _parseDouble(_bEsqCtrl.text),
      bracoDir: _parseDouble(_bDirCtrl.text),
      coxaEsq: _parseDouble(_cEsqCtrl.text),
      coxaDir: _parseDouble(_cDirCtrl.text),
      panturrilhaEsq: _parseDouble(_pEsqCtrl.text),
      panturrilhaDir: _parseDouble(_pDirCtrl.text),
    );
    final hasAnyValue = [
      m.peso,
      m.gordura,
      m.pescoco,
      m.ombros,
      m.peito,
      m.cintura,
      m.abdomen,
      m.quadril,
      m.bracoEsq,
      m.bracoDir,
      m.coxaEsq,
      m.coxaDir,
      m.panturrilhaEsq,
      m.panturrilhaDir,
    ].any((v) => v > 0);
    if (!hasAnyValue) {
      setState(() {
        _feedbackMsg = "Preencha pelo menos uma medida antes de salvar.";
      });
      return;
    }
    widget.onSave(m);
    Navigator.pop(context);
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
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.90,
        ),
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        decoration: BoxDecoration(
          color: sheetBg,
          border: Border(top: BorderSide(color: subtleBorder)),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: (isDark ? Colors.white : Colors.black)
                          .withOpacity(0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.existing == null
                            ? "Registrar Medidas"
                            : "Editar Medidas",
                        style: TextStyle(
                          color: textPrimary,
                          fontWeight: FontWeight.w900,
                          fontSize: 19,
                        ),
                      ),
                    ),
                    // Seletor de data por calendário
                    GestureDetector(
                      onTap: _pickDate,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: subtleBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: subtleBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.calendar_today_rounded,
                                size: 13, color: widget.accentColor),
                            const SizedBox(width: 5),
                            Text(
                              _formatDateBr(_selectedDate),
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: muted, size: 20),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Alternador: Formulário Rápido vs Modo Guiado
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: subtleBorder),
                  ),
                  child: Row(
                    children: [
                      _modeTab(
                        label: "Formulário Rápido",
                        icon: Icons.list_alt_rounded,
                        selected: !_isGuidedMode,
                        btnFg: btnFg,
                        muted: muted,
                        onTap: () => setState(() {
                          _isGuidedMode = false;
                          _feedbackMsg = null;
                        }),
                      ),
                      _modeTab(
                        label: "Modo Guiado",
                        icon: Icons.straighten_rounded,
                        selected: _isGuidedMode,
                        btnFg: btnFg,
                        muted: muted,
                        onTap: () => setState(() {
                          _isGuidedMode = true;
                          _feedbackMsg = null;
                        }),
                      ),
                    ],
                  ),
                ),
                if (_feedbackMsg != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.orangeAccent.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: Colors.orangeAccent.withOpacity(0.45)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded,
                            size: 16, color: Colors.orangeAccent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _feedbackMsg!,
                            style: TextStyle(
                              color: textPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => setState(() => _feedbackMsg = null),
                          child: Icon(Icons.close_rounded,
                              size: 15, color: muted),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                // Conteúdo
                Flexible(
                  child: _isGuidedMode
                      ? _buildGuidedBody(
                          isDark, textPrimary, muted, subtleBg, subtleBorder)
                      : _buildQuickFormBody(
                          isDark, textPrimary, muted, subtleBg, subtleBorder),
                ),
                const SizedBox(height: 14),

                // Rodapé de ação
                if (_isGuidedMode)
                  Row(
                    children: [
                      if (_guidedStep > 0) ...[
                        OutlinedButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() => _guidedStep--);
                          },
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: subtleBorder),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 14),
                          ),
                          child: Text("Anterior",
                              style: TextStyle(
                                  color: textPrimary,
                                  fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              if (_guidedStep < _guidedOrder.length - 1) {
                                setState(() => _guidedStep++);
                              } else {
                                _save();
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: widget.accentColor,
                              foregroundColor: btnFg,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                              elevation: 0,
                            ),
                            child: Text(
                              _guidedStep < _guidedOrder.length - 1
                                  ? "Próximo (${_guidedStep + 1}/${_guidedOrder.length})"
                                  : "Salvar Medidas",
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 15),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: widget.accentColor,
                        foregroundColor: btnFg,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                      child: Text(
                        widget.existing == null
                            ? "Registrar Medidas"
                            : "Salvar Alterações",
                        style: const TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 15),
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

  Widget _modeTab({
    required String label,
    required IconData icon,
    required bool selected,
    required Color btnFg,
    required Color muted,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? widget.accentColor : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: selected ? btnFg : muted),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: selected ? btnFg : muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEstimateAction(Color muted) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () => _estimateBodyFat(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: widget.accentColor.withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: widget.accentColor.withOpacity(0.4)),
            ),
            child: Text(
              "Estimar %",
              style: TextStyle(
                color: widget.accentColor,
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
        if (_savedHeightCm != null && _savedHeightCm! >= 120) ...[
          const SizedBox(width: 4),
          GestureDetector(
            onTap: () => _estimateBodyFat(forceEditProfile: true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                color: muted.withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                "${_isMale ? 'M' : 'F'}·${_savedHeightCm!.toStringAsFixed(0)}",
                style: TextStyle(
                  color: muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildQuickFormBody(
    bool isDark,
    Color textPrimary,
    Color muted,
    Color subtleBg,
    Color subtleBorder,
  ) {
    final ref = widget.lastReference;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildInputRow("Peso (kg)", _weightCtrl,
              guideKey: 'peso', hint: _lastHint(ref?.peso, 'kg')),
          _buildInputRow(
            "Gordura (%)",
            _fatCtrl,
            guideKey: 'gordura',
            hint: _lastHint(ref?.gordura, '%'),
            trailingAction: _buildEstimateAction(muted),
          ),
          _buildInputRow("Pescoço (cm)", _neckCtrl,
              guideKey: 'pescoco', hint: _lastHint(ref?.pescoco, 'cm')),
          _buildInputRow("Ombros (cm)", _shouldersCtrl,
              guideKey: 'ombros', hint: _lastHint(ref?.ombros, 'cm')),
          _buildInputRow("Peito (cm)", _chestCtrl,
              guideKey: 'peito', hint: _lastHint(ref?.peito, 'cm')),
          _buildInputRow("Cintura (cm)", _waistCtrl,
              guideKey: 'cintura', hint: _lastHint(ref?.cintura, 'cm')),
          _buildInputRow("Abdômen (cm)", _abdomenCtrl,
              guideKey: 'abdomen', hint: _lastHint(ref?.abdomen, 'cm')),
          _buildInputRow("Quadril (cm)", _hipsCtrl,
              guideKey: 'quadril', hint: _lastHint(ref?.quadril, 'cm')),
          _buildPairRow(
            leftLabel: "Braço Esq (cm)",
            leftCtrl: _bEsqCtrl,
            leftHint: _lastHint(ref?.bracoEsq, 'cm'),
            rightLabel: "Braço Dir (cm)",
            rightCtrl: _bDirCtrl,
            rightHint: _lastHint(ref?.bracoDir, 'cm'),
            guideKey: 'braco',
          ),
          _buildPairRow(
            leftLabel: "Coxa Esq (cm)",
            leftCtrl: _cEsqCtrl,
            leftHint: _lastHint(ref?.coxaEsq, 'cm'),
            rightLabel: "Coxa Dir (cm)",
            rightCtrl: _cDirCtrl,
            rightHint: _lastHint(ref?.coxaDir, 'cm'),
            guideKey: 'coxa',
          ),
          _buildPairRow(
            leftLabel: "Pant. Esq (cm)",
            leftCtrl: _pEsqCtrl,
            leftHint: _lastHint(ref?.panturrilhaEsq, 'cm'),
            rightLabel: "Pant. Dir (cm)",
            rightCtrl: _pDirCtrl,
            rightHint: _lastHint(ref?.panturrilhaDir, 'cm'),
            guideKey: 'panturrilha',
          ),
        ],
      ),
    );
  }

  Widget _buildGuidedBody(
    bool isDark,
    Color textPrimary,
    Color muted,
    Color subtleBg,
    Color subtleBorder,
  ) {
    final key = _guidedOrder[_guidedStep];
    final item = MeasurementGuideData.byKey(key);
    final ref = widget.lastReference;
    final stateColor = item.isContracted
        ? Colors.orangeAccent
        : (isDark ? Colors.lightBlueAccent : const Color(0xFF0284C7));

    Widget inputArea() {
      switch (key) {
        case 'peso':
          return _buildInputRow("Peso (kg)", _weightCtrl,
              hint: _lastHint(ref?.peso, 'kg'));
        case 'gordura':
          return _buildInputRow(
            "Gordura (%)",
            _fatCtrl,
            hint: _lastHint(ref?.gordura, '%'),
            trailingAction: _buildEstimateAction(muted),
          );
        case 'pescoco':
          return _buildInputRow("Pescoço (cm)", _neckCtrl,
              hint: _lastHint(ref?.pescoco, 'cm'));
        case 'ombros':
          return _buildInputRow("Ombros (cm)", _shouldersCtrl,
              hint: _lastHint(ref?.ombros, 'cm'));
        case 'peito':
          return _buildInputRow("Peito (cm)", _chestCtrl,
              hint: _lastHint(ref?.peito, 'cm'));
        case 'cintura':
          return _buildInputRow("Cintura (cm)", _waistCtrl,
              hint: _lastHint(ref?.cintura, 'cm'));
        case 'abdomen':
          return _buildInputRow("Abdômen (cm)", _abdomenCtrl,
              hint: _lastHint(ref?.abdomen, 'cm'));
        case 'quadril':
          return _buildInputRow("Quadril (cm)", _hipsCtrl,
              hint: _lastHint(ref?.quadril, 'cm'));
        case 'braco':
          return _buildPairRow(
            leftLabel: "Braço Esq (cm)",
            leftCtrl: _bEsqCtrl,
            leftHint: _lastHint(ref?.bracoEsq, 'cm'),
            rightLabel: "Braço Dir (cm)",
            rightCtrl: _bDirCtrl,
            rightHint: _lastHint(ref?.bracoDir, 'cm'),
          );
        case 'coxa':
          return _buildPairRow(
            leftLabel: "Coxa Esq (cm)",
            leftCtrl: _cEsqCtrl,
            leftHint: _lastHint(ref?.coxaEsq, 'cm'),
            rightLabel: "Coxa Dir (cm)",
            rightCtrl: _cDirCtrl,
            rightHint: _lastHint(ref?.coxaDir, 'cm'),
          );
        case 'panturrilha':
          return _buildPairRow(
            leftLabel: "Pant. Esq (cm)",
            leftCtrl: _pEsqCtrl,
            leftHint: _lastHint(ref?.panturrilhaEsq, 'cm'),
            rightLabel: "Pant. Dir (cm)",
            rightCtrl: _pDirCtrl,
            rightHint: _lastHint(ref?.panturrilhaDir, 'cm'),
          );
        default:
          return const SizedBox.shrink();
      }
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Barra de progresso dos passos
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (_guidedStep + 1) / _guidedOrder.length,
              minHeight: 5,
              backgroundColor: subtleBg,
              valueColor: AlwaysStoppedAnimation<Color>(widget.accentColor),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: subtleBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: subtleBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.lineYFraction != null) ...[
                  BodyTapeSilhouette(
                    activeItem: item,
                    accentColor: widget.accentColor,
                    height: 155,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: stateColor.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                          border:
                              Border.all(color: stateColor.withOpacity(0.4)),
                        ),
                        child: Text(
                          item.isContracted
                              ? "💪 Músculo ${item.stateLabel}"
                              : "🧘 ${item.stateLabel}",
                          style: TextStyle(
                            color: stateColor,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.whereToMeasure,
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        item.howToMeasure,
                        style: TextStyle(
                          color: muted,
                          fontSize: 11,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          inputArea(),
        ],
      ),
    );
  }

  Widget _buildInputRow(
    String label,
    TextEditingController ctrl, {
    String? guideKey,
    String? hint,
    Widget? trailingAction,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = isDark ? Colors.white54 : const Color(0xFF6E6E73);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: ctrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(
                  color: textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                filled: true,
                fillColor:
                    (isDark ? Colors.white : Colors.black).withOpacity(0.05),
                labelText: label,
                hintText: hint,
                hintStyle: TextStyle(color: muted.withOpacity(0.7), fontSize: 12),
                labelStyle: TextStyle(color: muted, fontSize: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(11),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                isDense: true,
              ),
            ),
          ),
          if (trailingAction != null) ...[
            const SizedBox(width: 8),
            trailingAction,
          ],
          if (guideKey != null) ...[
            const SizedBox(width: 6),
            IconButton(
              tooltip: "Como medir",
              icon: Icon(Icons.help_outline_rounded,
                  size: 19, color: widget.accentColor),
              padding: const EdgeInsets.all(6),
              constraints: const BoxConstraints(),
              onPressed: () {
                HapticFeedback.selectionClick();
                MeasurementGuideSheet.show(
                  context,
                  accentColor: widget.accentColor,
                  initialKey: guideKey,
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPairRow({
    required String leftLabel,
    required TextEditingController leftCtrl,
    String? leftHint,
    required String rightLabel,
    required TextEditingController rightCtrl,
    String? rightHint,
    String? guideKey,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final muted = isDark ? Colors.white54 : const Color(0xFF6E6E73);

    Widget field(String label, TextEditingController ctrl, String? hint) {
      return TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: TextStyle(
            color: textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700),
        decoration: InputDecoration(
          filled: true,
          fillColor: (isDark ? Colors.white : Colors.black).withOpacity(0.05),
          labelText: label,
          hintText: hint,
          hintStyle: TextStyle(color: muted.withOpacity(0.7), fontSize: 11.5),
          labelStyle: TextStyle(color: muted, fontSize: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: BorderSide.none,
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          isDense: true,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(child: field(leftLabel, leftCtrl, leftHint)),
          const SizedBox(width: 8),
          Expanded(child: field(rightLabel, rightCtrl, rightHint)),
          if (guideKey != null) ...[
            const SizedBox(width: 6),
            IconButton(
              tooltip: "Como medir",
              icon: Icon(Icons.help_outline_rounded,
                  size: 19, color: widget.accentColor),
              padding: const EdgeInsets.all(6),
              constraints: const BoxConstraints(),
              onPressed: () {
                HapticFeedback.selectionClick();
                MeasurementGuideSheet.show(
                  context,
                  accentColor: widget.accentColor,
                  initialKey: guideKey,
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
