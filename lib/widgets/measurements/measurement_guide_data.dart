import 'dart:math' as math;

class MeasurementGuideItem {
  final String key;
  final String title;
  final String unit;
  final String stateLabel;
  final bool isContracted;
  final String whereToMeasure;
  final String howToMeasure;
  final String commonMistake;
  final double? lineYFraction; // 0.0 (top) to 1.0 (bottom) on anatomy silhouette
  final List<String> highlightSlugs;

  const MeasurementGuideItem({
    required this.key,
    required this.title,
    required this.unit,
    required this.stateLabel,
    required this.isContracted,
    required this.whereToMeasure,
    required this.howToMeasure,
    required this.commonMistake,
    this.lineYFraction,
    this.highlightSlugs = const [],
  });
}

class MeasurementGuideData {
  static const List<String> goldenRules = [
    'Meça preferencialmente pela manhã, em jejum e após ir ao banheiro.',
    'Fique em pé, postura natural, com o peso distribuído nos dois pés.',
    'Use um espelho para garantir que a fita esteja reta e paralela ao chão.',
    'Encoste a fita na pele sem apertar (não comprima a pele) e sem deixar folga.',
    'Mantenha sempre o mesmo padrão (contraído ou relaxado) em todas as medições.',
  ];

  static const List<MeasurementGuideItem> items = [
    MeasurementGuideItem(
      key: 'peso',
      title: 'Peso Corporal',
      unit: 'kg',
      stateLabel: 'Em jejum',
      isContracted: false,
      whereToMeasure: 'Na balança, em piso plano e firme.',
      howToMeasure:
          'Pese-se ao acordar, após usar o banheiro e com o mínimo de roupa possível, sempre no mesmo horário.',
      commonMistake:
          'Comparar peso da manhã com peso da noite (pode variar 1 a 2 kg só por água e alimentação).',
    ),
    MeasurementGuideItem(
      key: 'gordura',
      title: 'Percentual de Gordura',
      unit: '%',
      stateLabel: 'Estimativa',
      isContracted: false,
      whereToMeasure:
          'Via bioimpedância, adipômetro ou pela calculadora integrada (Método da Marinha).',
      howToMeasure:
          'Se não tiver avaliação física, preencha Pescoço e Cintura/Abdômen (e Quadril no perfil feminino) e toque em "Estimar %".',
      commonMistake:
          'Usar bioimpedância logo após treinar ou beber muita água — isso altera bastante o resultado.',
    ),
    MeasurementGuideItem(
      key: 'pescoco',
      title: 'Pescoço',
      unit: 'cm',
      stateLabel: 'Relaxado',
      isContracted: false,
      whereToMeasure:
          'Logo abaixo do pomo de Adão (laringe), na parte mais estreita.',
      howToMeasure:
          'Olhe para frente com os ombros soltos. A fita pode ficar levemente inclinada acompanhando o contorno natural.',
      commonMistake:
          'Tensionar o pescoço ou inclinar a cabeça para baixo para tentar enxergar a fita.',
      lineYFraction: 0.165,
      highlightSlugs: ['trapezius'],
    ),
    MeasurementGuideItem(
      key: 'ombros',
      title: 'Ombros',
      unit: 'cm',
      stateLabel: 'Relaxado',
      isContracted: false,
      whereToMeasure:
          'Contornando toda a largura dos ombros, passando pela parte mais saliente dos deltoides.',
      howToMeasure:
          'Braços soltos naturalmente ao lado do corpo, postura ereta e peito relaxado (se possível, peça ajuda para manter a fita nivelada).',
      commonMistake:
          'Encolher os ombros ou abrir demais os braços afastando-os do tronco.',
      lineYFraction: 0.225,
      highlightSlugs: ['front-deltoids', 'back-deltoids'],
    ),
    MeasurementGuideItem(
      key: 'peito',
      title: 'Peito / Tórax',
      unit: 'cm',
      stateLabel: 'Relaxado',
      isContracted: false,
      whereToMeasure:
          'Na linha dos mamilos, passando por baixo das axilas e reta pelas costas.',
      howToMeasure:
          'Mantenha os braços soltos ao lado do corpo e faça a leitura ao final de uma expiração normal.',
      commonMistake:
          'Estufar o peito enchendo os pulmões de ar ou deixar a fita cair nas costas.',
      lineYFraction: 0.285,
      highlightSlugs: ['chest', 'lats'],
    ),
    MeasurementGuideItem(
      key: 'cintura',
      title: 'Cintura',
      unit: 'cm',
      stateLabel: 'Relaxado',
      isContracted: false,
      whereToMeasure:
          'A parte MAIS ESTREITA do tronco, entre a última costela e o umbigo (geralmente 2 a 3 dedos acima do umbigo).',
      howToMeasure:
          'Solte o ar normalmente, mantenha o abdômen relaxado (sem encolher a barriga) e fita bem paralela ao chão.',
      commonMistake:
          'Confundir com o abdômen (no umbigo) ou murchar a barriga durante a leitura.',
      lineYFraction: 0.375,
      highlightSlugs: ['obliques'],
    ),
    MeasurementGuideItem(
      key: 'abdomen',
      title: 'Abdômen',
      unit: 'cm',
      stateLabel: 'Relaxado',
      isContracted: false,
      whereToMeasure:
          'Exatamente na LINHA DO UMBIGO, contornando a região onde normalmente se concentra a gordura abdominal.',
      howToMeasure:
          'Respiração normal e barriga relaxada. A fita deve ficar horizontal, passando bem sobre o umbigo.',
      commonMistake:
          'Prender a respiração ou medir abaixo do umbigo (linha da calça).',
      lineYFraction: 0.435,
      highlightSlugs: ['abs'],
    ),
    MeasurementGuideItem(
      key: 'quadril',
      title: 'Quadril',
      unit: 'cm',
      stateLabel: 'Relaxado',
      isContracted: false,
      whereToMeasure:
          'A parte MAIS LARGA dos glúteos (vista de perfil), mais abaixo do osso da bacia.',
      howToMeasure:
          'Fique com os pés juntos e glúteos relaxados. Olhe de lado no espelho para confirmar que a fita passa no ponto mais proeminente.',
      commonMistake:
          'Medir na altura do cós da calça (osso da bacia), que fica acima do ponto real do quadril.',
      lineYFraction: 0.505,
      highlightSlugs: ['gluteal'],
    ),
    MeasurementGuideItem(
      key: 'braco',
      title: 'Braço (Dir / Esq)',
      unit: 'cm',
      stateLabel: 'Contraído',
      isContracted: true,
      whereToMeasure:
          'No ponto mais alto ("pico") do bíceps, geralmente no meio entre o ombro e o cotovelo.',
      howToMeasure:
          'Dobre o braço em 90° (como posando o bíceps), contraia ao máximo e passe a fita no maior volume. Repita nos dois lados.',
      commonMistake:
          'Medir um mês contraído e no outro relaxado — escolha um padrão (recomendado: contraído) e mantenha sempre.',
      lineYFraction: 0.315,
      highlightSlugs: ['biceps', 'triceps'],
    ),
    MeasurementGuideItem(
      key: 'coxa',
      title: 'Coxa (Dir / Esq)',
      unit: 'cm',
      stateLabel: 'Relaxado',
      isContracted: false,
      whereToMeasure:
          'Na parte mais larga da coxa (ou a uma distância fixa de ~15–20 cm acima da patela/joelho).',
      howToMeasure:
          'Em pé, com o peso distribuído igualmente nas duas pernas e musculatura relaxada. Meça ambos os lados na mesma altura.',
      commonMistake:
          'Apoiar o peso todo em uma perna só ou medir em alturas diferentes entre a coxa direita e a esquerda.',
      lineYFraction: 0.615,
      highlightSlugs: ['quadriceps', 'hamstring'],
    ),
    MeasurementGuideItem(
      key: 'panturrilha',
      title: 'Panturrilha (Dir / Esq)',
      unit: 'cm',
      stateLabel: 'Relaxado',
      isContracted: false,
      whereToMeasure:
          'No ponto de maior circunferência da batata da perna.',
      howToMeasure:
          'Em pé, pés apoiados no chão (sem ficar na ponta dos pés), peso distribuído igualmente. Deslize a fita até achar o maior ponto.',
      commonMistake:
          'Ficar na ponta dos pés (contraído) ou medir sentado com a perna dobrada.',
      lineYFraction: 0.805,
      highlightSlugs: ['calves'],
    ),
  ];

  static MeasurementGuideItem byKey(String key) {
    return items.firstWhere(
      (i) => i.key == key,
      orElse: () => items.first,
    );
  }

  /// Estima % de gordura corporal pelo método da Marinha Americana (US Navy).
  /// Retorna null se os dados necessários estiverem ausentes ou matematicamente inválidos.
  static double? estimateBodyFatNavy({
    required bool isMale,
    required double heightCm,
    required double neckCm,
    required double waistOrAbdomenCm,
    double hipCm = 0,
  }) {
    if (heightCm < 120 || heightCm > 240 || neckCm <= 0 || waistOrAbdomenCm <= 0) {
      return null;
    }
    double log10(double x) => math.log(x) / math.ln10;

    double bf;
    if (isMale) {
      final diff = waistOrAbdomenCm - neckCm;
      if (diff <= 1.0) return null;
      bf = 495.0 /
              (1.0324 -
                  0.19077 * log10(diff) +
                  0.15456 * log10(heightCm)) -
          450.0;
    } else {
      if (hipCm <= 0) return null;
      final diff = waistOrAbdomenCm + hipCm - neckCm;
      if (diff <= 1.0) return null;
      bf = 495.0 /
              (1.29579 -
                  0.35004 * log10(diff) +
                  0.22100 * log10(heightCm)) -
          450.0;
    }

    if (bf.isNaN || bf.isInfinite) return null;
    return bf.clamp(3.0, 60.0);
  }
}
