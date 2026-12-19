import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker_flutter/models/exercise.dart';
import 'package:gym_tracker_flutter/models/planner_state.dart';
import 'package:gym_tracker_flutter/models/workout_log.dart';
import 'package:gym_tracker_flutter/utils/pr_utils.dart';

void main() {
  ActiveExercise makeEx({
    int sets = 4,
    double weight = 40,
    int reps = 10,
    List<double>? weightsPerSet,
    List<int>? repsPerSet,
    List<String>? setTypes,
    List<bool>? setsState,
    MeasurementType measurementType = MeasurementType.reps,
  }) {
    return ActiveExercise(
      id: 'e-1',
      name: 'Supino Reto',
      muscle: 'Peito',
      measurementType: measurementType,
      sets: sets,
      reps: reps,
      rest: 60,
      weight: weight,
      weightsPerSet: weightsPerSet,
      repsPerSet: repsPerSet,
      setTypes: setTypes,
      setsState: setsState ?? List<bool>.filled(sets, false),
      performedCardios: List<PerformedCardio?>.filled(sets, null),
      failureReport: List<bool>.filled(sets, false),
    );
  }

  group('Personal Record (PR) detection', () {
    test('não marca PR quando peso e reps são iguais ao recorde salvo', () {
      final ex = makeEx(weight: 40, reps: 10);
      final pr = PersonalRecord(
        weight: 40,
        reps: 10,
        date: '2026-12-10',
        routineName: 'A',
      );
      final ghost = LogExercise(
        name: 'Supino Reto',
        muscle: 'Peito',
        sets: 4,
        completedSets: 4,
        reps: 8,
        weight: 40,
        rpe: 8,
      );

      for (int i = 0; i < 4; i++) {
        expect(
          isActiveSetPrCandidate(
            ex: ex,
            setIndex: i,
            personalRecord: pr,
            ghostSet: ghost,
          ),
          isFalse,
          reason: 'Série $i com mesmo peso/reps do PR não pode mostrar NOVO PR',
        );
      }
    });

    test('não marca PR nas séries seguintes após já ter feito a mesma carga e reps no treino atual', () {
      // Sem PR prévio salvo, mas ghostSet era 40x8; usuário faz 40x10 na série 1 e conclui.
      final ex = makeEx(
        sets: 4,
        weightsPerSet: [40, 40, 40, 40],
        repsPerSet: [10, 10, 10, 10],
        setsState: [true, false, false, false],
      );
      final ghost = LogExercise(
        name: 'Supino Reto',
        muscle: 'Peito',
        sets: 4,
        completedSets: 4,
        reps: 8,
        weight: 40,
        rpe: 8,
      );

      // Série 2 (mesmo 40x10 que já foi concluído na série 1) NÃO deve mostrar PR
      expect(
        isActiveSetPrCandidate(
          ex: ex,
          setIndex: 1,
          personalRecord: null,
          ghostSet: ghost,
        ),
        isFalse,
      );

      // Mas se aumentar para 40x11 na série 3, deve marcar PR
      ex.repsPerSet![2] = 11;
      expect(
        isActiveSetPrCandidate(
          ex: ex,
          setIndex: 2,
          personalRecord: null,
          ghostSet: ghost,
        ),
        isTrue,
      );
    });

    test('marca PR quando aumenta carga ou reps com mesma carga máxima', () {
      final pr = PersonalRecord(
        weight: 50,
        reps: 8,
        date: '2026-12-10',
        routineName: 'A',
      );
      final ex = makeEx(
        sets: 3,
        weightsPerSet: [52.5, 50, 50],
        repsPerSet: [6, 9, 8],
      );

      expect(
        isActiveSetPrCandidate(ex: ex, setIndex: 0, personalRecord: pr),
        isTrue,
      );
      expect(
        isActiveSetPrCandidate(ex: ex, setIndex: 1, personalRecord: pr),
        isTrue,
      );
      expect(
        isActiveSetPrCandidate(ex: ex, setIndex: 2, personalRecord: pr),
        isFalse,
      );
    });

    test('nunca marca PR em série de aquecimento (W) ou exercício por tempo', () {
      final pr = PersonalRecord(
        weight: 40,
        reps: 10,
        date: '2026-12-10',
        routineName: 'A',
      );
      final warmupEx = makeEx(
        weightsPerSet: [60, 40],
        repsPerSet: [12, 10],
        setTypes: ['W', 'N'],
      );
      expect(
        isActiveSetPrCandidate(ex: warmupEx, setIndex: 0, personalRecord: pr),
        isFalse,
      );

      final timeEx = makeEx(
        weight: 50,
        reps: 60,
        measurementType: MeasurementType.time,
      );
      expect(
        isActiveSetPrCandidate(ex: timeEx, setIndex: 0, personalRecord: pr),
        isFalse,
      );
    });

    test('não marca PR no primeiro treino sem histórico prévio', () {
      final ex = makeEx(weight: 40, reps: 10);
      expect(
        isActiveSetPrCandidate(ex: ex, setIndex: 0, personalRecord: null),
        isFalse,
      );
    });
  });
}
