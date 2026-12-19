import '../models/exercise.dart';
import '../models/planner_state.dart';
import '../models/workout_log.dart';

/// Retorna true se (weight, reps) supera estritamente (bestWeight, bestReps)
/// segundo a mesma regra usada no cálculo oficial de PRs.
bool isStrengthSetBetter({
  required double weight,
  required int reps,
  required double bestWeight,
  required int bestReps,
}) {
  if (weight <= 0 || reps <= 0) return false;
  if (bestWeight <= 0 && bestReps <= 0) return false;
  return weight > bestWeight || (weight == bestWeight && reps > bestReps);
}

/// Avalia se a série [setIndex] de [ex] é candidata a bater um novo PR,
/// comparando contra o recorde histórico ([personalRecord]), o último treino
/// ([ghostSet], caso ainda não haja PR salvo) e todas as outras séries válidas
/// já concluídas no treino atual.
bool isActiveSetPrCandidate({
  required ActiveExercise ex,
  required int setIndex,
  PersonalRecord? personalRecord,
  LogExercise? ghostSet,
}) {
  if (ex.measurementType == MeasurementType.time || ex.isCardio) {
    return false;
  }

  final setType = (ex.setTypes != null && setIndex < ex.setTypes!.length)
      ? ex.setTypes![setIndex].toUpperCase()
      : 'N';
  if (setType == 'W') return false;

  final double weight =
      (ex.weightsPerSet != null && setIndex < ex.weightsPerSet!.length)
          ? ex.weightsPerSet![setIndex]
          : ex.weight;
  final int reps = (ex.repsPerSet != null && setIndex < ex.repsPerSet!.length)
      ? ex.repsPerSet![setIndex]
      : ex.reps;

  if (weight <= 0 || reps <= 0) return false;

  double bestWeight = -1;
  int bestReps = 0;

  if (personalRecord != null && personalRecord.weight > 0) {
    bestWeight = personalRecord.weight;
    bestReps = personalRecord.reps;
  } else if (ghostSet != null && ghostSet.weight > 0) {
    bestWeight = ghostSet.weight;
    bestReps = ghostSet.reps;
  }

  // Considera também séries válidas já concluídas neste mesmo treino
  for (int i = 0; i < ex.setsState.length; i++) {
    if (i == setIndex || !ex.setsState[i]) continue;
    final t = (ex.setTypes != null && i < ex.setTypes!.length)
        ? ex.setTypes![i].toUpperCase()
        : 'N';
    if (t == 'W') continue;

    final double w = (ex.weightsPerSet != null && i < ex.weightsPerSet!.length)
        ? ex.weightsPerSet![i]
        : ex.weight;
    final int r = (ex.repsPerSet != null && i < ex.repsPerSet!.length)
        ? ex.repsPerSet![i]
        : ex.reps;
    if (w <= 0 || r <= 0) continue;

    if (bestWeight <= 0 ||
        w > bestWeight ||
        (w == bestWeight && r > bestReps)) {
      bestWeight = w;
      bestReps = r;
    }
  }

  if (bestWeight <= 0 && bestReps <= 0) return false;

  return isStrengthSetBetter(
    weight: weight,
    reps: reps,
    bestWeight: bestWeight,
    bestReps: bestReps,
  );
}
