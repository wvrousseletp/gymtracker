import 'package:flutter/foundation.dart';
import '../models/badge.dart';
import '../models/planner_state.dart';
import '../models/workout_log.dart';
import '../models/exercise.dart';

class AnnualStreakTrophy {
  final int weeks;
  final String name;
  final String description;
  final String icon;
  final String tier;

  const AnnualStreakTrophy({
    required this.weeks,
    required this.name,
    required this.description,
    required this.icon,
    required this.tier,
  });
}

class BadgesService {
  static const List<AnnualStreakTrophy> annualStreakTrophies = [
    AnnualStreakTrophy(
      weeks: 4,
      name: 'Mês de Ferro',
      description: '4 semanas seguidas batendo a meta no ano.',
      icon: '🥉',
      tier: 'bronze',
    ),
    AnnualStreakTrophy(
      weeks: 8,
      name: 'Ritmo Constante',
      description: '8 semanas seguidas batendo a meta no ano.',
      icon: '🥈',
      tier: 'silver',
    ),
    AnnualStreakTrophy(
      weeks: 12,
      name: 'Trimestre Imparável',
      description: '12 semanas seguidas batendo a meta no ano.',
      icon: '🥇',
      tier: 'gold',
    ),
    AnnualStreakTrophy(
      weeks: 26,
      name: 'Meio Ano no Foco',
      description: '26 semanas seguidas batendo a meta no ano.',
      icon: '💎',
      tier: 'platinum',
    ),
    AnnualStreakTrophy(
      weeks: 40,
      name: 'Temporada Lendária',
      description: '40 semanas seguidas batendo a meta no ano.',
      icon: '👑',
      tier: 'platinum',
    ),
    AnnualStreakTrophy(
      weeks: 52,
      name: 'Ano Perfeito',
      description: 'Todas as 52 semanas do ano batendo a meta!',
      icon: '🏆',
      tier: 'gold',
    ),
  ];

  static AnnualStreakTrophy? nextTrophyForStreak(int bestWeeks) {
    for (final t in annualStreakTrophies) {
      if (bestWeeks < t.weeks) return t;
    }
    return null;
  }

  static AnnualStreakTrophy? highestTrophyForStreak(int bestWeeks) {
    AnnualStreakTrophy? highest;
    for (final t in annualStreakTrophies) {
      if (bestWeeks >= t.weeks) highest = t;
    }
    return highest;
  }

  static const List<AppBadge> allBadges = [
    AppBadge(
      id: 'first_workout',
      name: 'O Primeiro Passo',
      description: 'Você registrou o seu primeiro treino. Parabéns!',
      icon: '🎉',
      category: 'milestone',
      tier: 'bronze',
    ),
    AppBadge(
      id: 'perfect_week',
      name: 'Semana Perfeita',
      description: 'Treinou pelo menos 3 vezes em uma única semana.',
      icon: '🔥',
      category: 'consistency',
      tier: 'silver',
    ),
    AppBadge(
      id: 'hercules',
      name: 'Hércules',
      description: 'Levantou mais de 10.000 kg em volume total em um único treino.',
      icon: '💪',
      category: 'volume',
      tier: 'gold',
    ),
    AppBadge(
      id: 'early_bird',
      name: 'Madrugador',
      description: 'Finalizou um treino antes das 6:00 da manhã.',
      icon: '🌅',
      category: 'special',
      tier: 'bronze',
    ),
    AppBadge(
      id: 'marathon',
      name: 'Maratona',
      description: 'Um treino durou mais de 2 horas (120 min).',
      icon: '⏱️',
      category: 'milestone',
      tier: 'silver',
    ),
    AppBadge(
      id: 'cardio_master',
      name: 'Mestre do Cardio',
      description: 'Completou mais de 60 minutos de cardio na mesma semana.',
      icon: '🏃',
      category: 'consistency',
      tier: 'silver',
    ),
    AppBadge(
      id: 'century_club',
      name: 'Clube dos 100',
      description: 'Completou 100 treinos registrados no app.',
      icon: '💯',
      category: 'milestone',
      tier: 'platinum',
    ),
    AppBadge(
      id: 'two_week_streak',
      name: 'Embalou',
      description: 'Manteve treinos por 2 semanas consecutivas.',
      icon: '⚡',
      category: 'consistency',
      tier: 'bronze',
    ),
    AppBadge(
      id: 'month_of_gains',
      name: 'Mês Perfeito',
      description: 'Manteve treinos por 4 semanas consecutivas.',
      icon: '🏆',
      category: 'consistency',
      tier: 'gold',
    ),
    AppBadge(
      id: 'week_machine',
      name: 'Semana de Ferro',
      description: 'Completou 6 ou mais treinos em uma única semana.',
      icon: '🤖',
      category: 'consistency',
      tier: 'silver',
    ),
    AppBadge(
      id: 'century_tonnage',
      name: '100 Toneladas',
      description: 'Acumulou mais de 100.000 kg de volume total.',
      icon: '🗿',
      category: 'volume',
      tier: 'platinum',
    ),
    AppBadge(
      id: 'ten_workouts',
      name: 'Pegando Ritmo',
      description: 'Completou 10 treinos registrados no app.',
      icon: '🎯',
      category: 'milestone',
      tier: 'bronze',
    ),
    AppBadge(
      id: 'twenty_five_workouts',
      name: 'Constância',
      description: 'Completou 25 treinos registrados no app.',
      icon: '📅',
      category: 'milestone',
      tier: 'bronze',
    ),
    AppBadge(
      id: 'fifty_workouts',
      name: 'Meio Centenário',
      description: 'Completou 50 treinos registrados no app.',
      icon: '⭐',
      category: 'milestone',
      tier: 'silver',
    ),
    AppBadge(
      id: 'two_hundred_workouts',
      name: 'Veterano',
      description: 'Completou 200 treinos registrados no app.',
      icon: '🎖️',
      category: 'milestone',
      tier: 'platinum',
    ),
    AppBadge(
      id: 'eight_week_streak',
      name: 'Imparável',
      description: 'Manteve treinos por 8 semanas consecutivas.',
      icon: '🚀',
      category: 'consistency',
      tier: 'gold',
    ),
    AppBadge(
      id: 'twelve_week_streak',
      name: 'Trimestre de Aço',
      description: 'Manteve treinos por 12 semanas consecutivas.',
      icon: '🔱',
      category: 'consistency',
      tier: 'platinum',
    ),
    AppBadge(
      id: 'fifty_tonnage',
      name: '50 Toneladas',
      description: 'Acumulou mais de 50.000 kg de volume total.',
      icon: '🏋️',
      category: 'volume',
      tier: 'gold',
    ),
    AppBadge(
      id: 'half_million_tonnage',
      name: '500 Toneladas',
      description: 'Acumulou mais de 500.000 kg de volume total.',
      icon: '🌋',
      category: 'volume',
      tier: 'platinum',
    ),
    AppBadge(
      id: 'titan_volume',
      name: 'Titã',
      description: 'Levantou 20.000 kg ou mais em um único treino.',
      icon: '🦾',
      category: 'volume',
      tier: 'platinum',
    ),
    AppBadge(
      id: 'heavy_lifter',
      name: 'Carga Pesada',
      description: 'Executou um exercício com 100 kg ou mais.',
      icon: '🪨',
      category: 'volume',
      tier: 'gold',
    ),
    AppBadge(
      id: 'night_owl',
      name: 'Coruja',
      description: 'Finalizou um treino após as 22:00.',
      icon: '🦉',
      category: 'special',
      tier: 'bronze',
    ),
    AppBadge(
      id: 'double_session',
      name: 'Dose Dupla',
      description: 'Concluiu 2 ou mais treinos no mesmo dia.',
      icon: '⚔️',
      category: 'special',
      tier: 'silver',
    ),
    AppBadge(
      id: 'weekend_warrior',
      name: 'Fim de Semana Ativo',
      description: 'Treinou no sábado e no domingo na mesma semana.',
      icon: '🛡️',
      category: 'special',
      tier: 'bronze',
    ),
  ];

  static List<AppBadge> getUnlockedBadges(List<String> unlockedIds) {
    return allBadges.where((b) => unlockedIds.contains(b.id)).toList();
  }

  static List<AppBadge> getLockedBadges(List<String> unlockedIds) {
    return allBadges.where((b) => !unlockedIds.contains(b.id)).toList();
  }

  /// Returns display metadata (icon, name, description) for any unlocked ID,
  /// supporting both regular badges in [allBadges] and annual streak trophies
  /// (`streak_YYYY_Xw`).
  static ({String icon, String name, String description})? describeUnlockedId(
      String id) {
    for (final b in allBadges) {
      if (b.id == id) {
        return (icon: b.icon, name: b.name, description: b.description);
      }
    }
    final match = RegExp(r'^streak_(\d{4})_(\d+)w$').firstMatch(id);
    if (match != null) {
      final year = match.group(1)!;
      final weeks = int.tryParse(match.group(2)!) ?? 0;
      for (final t in annualStreakTrophies) {
        if (t.weeks == weeks) {
          return (
            icon: t.icon,
            name: '${t.name} ($year)',
            description: t.description,
          );
        }
      }
    }
    return null;
  }

  /// Evaluates conditions and returns a list of newly unlocked badge IDs.
  static List<String> evaluateNewBadges({
    required List<WorkoutLog> history,
    required List<String> currentUnlocked,
    required WorkoutStreak streak,
    required List<LibraryExercise> library,
  }) {
    List<String> newlyUnlocked = [];

    void unlock(String badgeId) {
      if (!currentUnlocked.contains(badgeId) && !newlyUnlocked.contains(badgeId)) {
        newlyUnlocked.add(badgeId);
        debugPrint('[BadgesService] Nova conquista desbloqueada: $badgeId');
      }
    }

    final realWorkouts = history.where((l) => !l.isRestDayLog).toList();
    if (realWorkouts.isEmpty) return newlyUnlocked;

    // 1. O Primeiro Passo
    if (realWorkouts.isNotEmpty) {
      unlock('first_workout');
    }

    // 2. Marcos de quantidade de treinos
    if (realWorkouts.length >= 10) unlock('ten_workouts');
    if (realWorkouts.length >= 25) unlock('twenty_five_workouts');
    if (realWorkouts.length >= 50) unlock('fifty_workouts');
    if (realWorkouts.length >= 100) unlock('century_club');
    if (realWorkouts.length >= 200) unlock('two_hundred_workouts');

    final Map<String, int> workoutsPerDay = {};
    final Set<DateTime> trainedDates = {};

    // Iterate through history to find specific workout achievements
    for (var log in realWorkouts) {
      // 3. Hércules e Titã
      if (log.totalWeight >= 10000) {
        unlock('hercules');
      }
      if (log.totalWeight >= 20000) {
        unlock('titan_volume');
      }

      // 3b. Carga Pesada (100 kg ou mais em algum exercício)
      for (final ex in log.exercises) {
        if (ex.completedSets <= 0) continue;
        final has100 = ex.weight >= 100 ||
            (ex.weightsPerSet?.any((w) => w >= 100) ?? false);
        if (has100) {
          unlock('heavy_lifter');
          break;
        }
      }

      // 4. Maratona
      if (log.duration >= 7200) { // 7200 seconds = 120 minutes
        unlock('marathon');
      }

      // 5. Madrugador, Coruja, Dose Dupla e Fim de Semana Ativo
      final dt = DateTime.tryParse(log.date);
      if (dt != null) {
        final localDt = dt.toLocal();
        if (localDt.hour < 6) {
          unlock('early_bird');
        }
        if (localDt.hour >= 22) {
          unlock('night_owl');
        }
        final dayOnly = DateTime(localDt.year, localDt.month, localDt.day);
        trainedDates.add(dayOnly);
        final dayKey =
            '${localDt.year}-${localDt.month.toString().padLeft(2, '0')}-${localDt.day.toString().padLeft(2, '0')}';
        workoutsPerDay[dayKey] = (workoutsPerDay[dayKey] ?? 0) + 1;
      }
    }

    if (workoutsPerDay.values.any((count) => count >= 2)) {
      unlock('double_session');
    }

    for (final d in trainedDates) {
      if (d.weekday == DateTime.saturday) {
        final sunday = d.add(const Duration(days: 1));
        if (trainedDates.contains(sunday)) {
          unlock('weekend_warrior');
          break;
        }
      }
    }

    // 6. Semana Perfeita (from streak)
    if (streak.consecutiveWeeks > 0 && streak.currentWeekCount >= 3) {
      unlock('perfect_week');
    }

    // 6b. Sequências de semanas consecutivas
    final bestWeeks = streak.bestStreakThisYear > streak.consecutiveWeeks
        ? streak.bestStreakThisYear
        : streak.consecutiveWeeks;
    if (bestWeeks >= 2) unlock('two_week_streak');
    if (bestWeeks >= 4) unlock('month_of_gains');
    if (bestWeeks >= 8) unlock('eight_week_streak');
    if (bestWeeks >= 12) unlock('twelve_week_streak');

    // 6c. Semana de Ferro
    if (streak.currentWeekCount >= 6) {
      unlock('week_machine');
    }

    // 6d. Tonelagem acumulada
    final totalVolume =
        realWorkouts.fold<double>(0, (sum, l) => sum + l.totalWeight);
    if (totalVolume >= 50000) unlock('fifty_tonnage');
    if (totalVolume >= 100000) unlock('century_tonnage');
    if (totalVolume >= 500000) unlock('half_million_tonnage');

    // 7. Mestre do Cardio (soma minutos reais de cardio nos últimos 7 dias)
    final now = DateTime.now();
    final sevenDaysAgo = now.subtract(const Duration(days: 7));
    double cardioMinutesThisWeek = 0;

    bool isCardioName(String s) {
      final lower = s.toLowerCase();
      return lower.contains('cardio') ||
          lower.contains('corrida') ||
          lower.contains('esteira') ||
          lower.contains('bicicleta') ||
          lower.contains('bike') ||
          lower.contains('ciclismo') ||
          lower.contains('elíptico') ||
          lower.contains('eliptico') ||
          lower.contains('caminhada') ||
          lower.contains('natação') ||
          lower.contains('natacao') ||
          lower.contains('remo') ||
          lower.contains('escada') ||
          lower.contains('hiit') ||
          lower.contains('futebol');
    }

    for (var log in realWorkouts) {
      final dt = DateTime.tryParse(log.date);
      if (dt != null && dt.isAfter(sevenDaysAgo)) {
        if (log.exercises.isEmpty) {
          if (isCardioName(log.name) && log.duration > 0) {
            cardioMinutesThisWeek += log.duration / 60.0;
          }
          continue;
        }

        double logCardioMinutes = 0;
        for (var ex in log.exercises) {
          final libEx = library.where((e) => e.name == ex.name).firstOrNull;
          final muscle = ex.muscle.isNotEmpty ? ex.muscle : (libEx?.muscle ?? '');
          final isExCardio = muscle.toLowerCase().contains('cardio') ||
              (libEx?.isCardio ?? false) ||
              isCardioName(ex.name) ||
              (ex.performedCardios != null &&
                  ex.performedCardios!.any((c) => c != null && c.durationSeconds > 0));

          if (!isExCardio) continue;

          if (ex.performedCardios != null &&
              ex.performedCardios!.any((c) => c != null && c.durationSeconds > 0)) {
            for (final pc in ex.performedCardios!) {
              if (pc != null && pc.durationSeconds > 0) {
                logCardioMinutes += pc.durationSeconds / 60.0;
              }
            }
          } else if (ex.reps > 0) {
            // Em sessões únicas de cardio e HealthKit, ex.reps guarda a duração em minutos
            logCardioMinutes += ex.reps.toDouble();
          } else if (log.duration > 0) {
            logCardioMinutes += log.duration / 60.0;
          }
        }
        cardioMinutesThisWeek += logCardioMinutes;
      }
    }

    if (cardioMinutesThisWeek >= 60) {
      unlock('cardio_master');
    }

    // 8. Troféus anuais de streak (usando melhor sequência do ano atual)
    final bestInYear = streak.bestStreakThisYear > streak.consecutiveWeeks
        ? streak.bestStreakThisYear
        : streak.consecutiveWeeks;
    for (final t in annualStreakTrophies) {
      if (bestInYear >= t.weeks) {
        unlock('streak_${streak.currentYear}_${t.weeks}w');
      }
    }

    return newlyUnlocked;
  }
}
