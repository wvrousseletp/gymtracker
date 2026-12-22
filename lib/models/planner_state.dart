import 'exercise.dart';
import 'routine.dart';
import 'workout_log.dart';
import 'medidas.dart';
import 'diet.dart';


class WorkoutStreak {
  final int currentWeekCount;   // Treinos feitos na semana atual
  final int consecutiveWeeks;   // Semanas consecutivas atingindo a meta no ano atual
  final String lastWorkoutDate; // ISO8601
  final List<int> weekdaysTrained; // Dias da semana treinados (1 = Segunda, 7 = Domingo)
  final List<String> completedTodayRoutines; // Rotinas concluídas hoje
  final List<String> completedThisWeekRoutines; // IDs das rotinas concluídas nesta semana (usado para Metas Semanais)
  final int weeklyGoal; // Meta de dias na semana
  final List<int> plannedRestDays; // Dias planejados de descanso (1=Segunda, 7=Domingo)
  final int availableFreezes; // Congelamentos de ofensiva disponíveis (máximo 1)
  final Map<int, Map<String, dynamic>> weekdaysData; // Dados resumidos dos treinos por dia {weekday: {name, isCardio, tonnage, duration, calories}}
  final int currentYear; // Ano da temporada atual do streak
  final int bestStreakThisYear; // Maior sequência de semanas atingida no ano atual
  final Map<int, int> yearlyBestStreaks; // Melhor sequência por ano {2025: 12, 2026: 6}

  WorkoutStreak({
    required this.currentWeekCount,
    required this.consecutiveWeeks,
    required this.lastWorkoutDate,
    this.weekdaysTrained = const [],
    this.completedTodayRoutines = const [],
    this.completedThisWeekRoutines = const [],
    this.weeklyGoal = 4,
    this.plannedRestDays = const [],
    this.availableFreezes = 0,
    this.weekdaysData = const {},
    int? currentYear,
    this.bestStreakThisYear = 0,
    this.yearlyBestStreaks = const {},
  }) : currentYear = currentYear ?? DateTime.now().year;

  Map<String, dynamic> toJson() => {
    'currentWeekCount': currentWeekCount,
    'consecutiveWeeks': consecutiveWeeks,
    'lastWorkoutDate': lastWorkoutDate,
    'weekdaysTrained': weekdaysTrained,
    'completedTodayRoutines': completedTodayRoutines,
    'completedThisWeekRoutines': completedThisWeekRoutines,
    'weeklyGoal': weeklyGoal,
    'plannedRestDays': plannedRestDays,
    'availableFreezes': availableFreezes,
    'weekdaysData': weekdaysData.map((k, v) => MapEntry(k.toString(), v)),
    'currentYear': currentYear,
    'bestStreakThisYear': bestStreakThisYear,
    'yearlyBestStreaks': yearlyBestStreaks.map((k, v) => MapEntry(k.toString(), v)),
  };

  factory WorkoutStreak.fromJson(Map<String, dynamic> json) {
    Map<int, Map<String, dynamic>> parsedWeekdaysData = {};
    if (json['weekdaysData'] != null) {
      final data = json['weekdaysData'] as Map;
      data.forEach((key, value) {
        final intKey = int.tryParse(key.toString());
        if (intKey != null && value is Map) {
          parsedWeekdaysData[intKey] = Map<String, dynamic>.from(value);
        }
      });
    }

    Map<int, int> parsedYearlyBest = {};
    if (json['yearlyBestStreaks'] != null) {
      final data = json['yearlyBestStreaks'] as Map;
      data.forEach((key, value) {
        final intKey = int.tryParse(key.toString());
        if (intKey != null && value is num) {
          parsedYearlyBest[intKey] = value.toInt();
        }
      });
    }

    final rawFreezes = (json['availableFreezes'] as num?)?.toInt() ?? 0;

    return WorkoutStreak(
      currentWeekCount: (json['currentWeekCount'] as num?)?.toInt() ?? 0,
      consecutiveWeeks: (json['consecutiveWeeks'] as num?)?.toInt() ?? 0,
      lastWorkoutDate: json['lastWorkoutDate'] ?? '',
      weekdaysTrained: (json['weekdaysTrained'] as List?)?.map((e) => (e as num).toInt()).toList() ?? const [],
      completedTodayRoutines: (json['completedTodayRoutines'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      completedThisWeekRoutines: (json['completedThisWeekRoutines'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      weeklyGoal: (json['weeklyGoal'] as num?)?.toInt() ?? 4,
      plannedRestDays: (json['plannedRestDays'] as List?)?.map((e) => (e as num).toInt()).toList() ?? const [],
      availableFreezes: rawFreezes.clamp(0, 1),
      weekdaysData: parsedWeekdaysData,
      currentYear: (json['currentYear'] as num?)?.toInt() ?? DateTime.now().year,
      bestStreakThisYear: (json['bestStreakThisYear'] as num?)?.toInt() ?? 0,
      yearlyBestStreaks: parsedYearlyBest,
    );
  }
}

class SettingsState {
  final bool sound;
  final bool vibration;
  final int prepSeconds;
  final OrganizationMode organizationMode;
  final int continuousListCurrentIndex;
  final String continuousListRestDate; // yyyy-MM-dd do dia marcado como descanso na lista contínua ('' = nenhum)
  final String continuousListLastAdvancedDate; // yyyy-MM-dd do último avanço automático de bloco (evita pular 2 blocos no mesmo dia)
  final bool workoutReminderEnabled;
  final int workoutReminderHour;
  final int workoutReminderMinute;
  final String themeMode; // 'system', 'light', 'dark'

  SettingsState({
    required this.sound,
    required this.vibration,
    required this.prepSeconds,
    this.organizationMode = OrganizationMode.fixedDays,
    this.continuousListCurrentIndex = 0,
    this.continuousListRestDate = '',
    this.continuousListLastAdvancedDate = '',
    this.workoutReminderEnabled = false,
    this.workoutReminderHour = 19,
    this.workoutReminderMinute = 0,
    this.themeMode = 'system',
  });

  SettingsState copyWith({
    bool? sound,
    bool? vibration,
    int? prepSeconds,
    OrganizationMode? organizationMode,
    int? continuousListCurrentIndex,
    String? continuousListRestDate,
    String? continuousListLastAdvancedDate,
    bool? workoutReminderEnabled,
    int? workoutReminderHour,
    int? workoutReminderMinute,
    String? themeMode,
  }) {
    return SettingsState(
      sound: sound ?? this.sound,
      vibration: vibration ?? this.vibration,
      prepSeconds: prepSeconds ?? this.prepSeconds,
      organizationMode: organizationMode ?? this.organizationMode,
      continuousListCurrentIndex: continuousListCurrentIndex ?? this.continuousListCurrentIndex,
      continuousListRestDate: continuousListRestDate ?? this.continuousListRestDate,
      continuousListLastAdvancedDate: continuousListLastAdvancedDate ?? this.continuousListLastAdvancedDate,
      workoutReminderEnabled: workoutReminderEnabled ?? this.workoutReminderEnabled,
      workoutReminderHour: workoutReminderHour ?? this.workoutReminderHour,
      workoutReminderMinute: workoutReminderMinute ?? this.workoutReminderMinute,
      themeMode: themeMode ?? this.themeMode,
    );
  }

  Map<String, dynamic> toJson() => {
    'sound': sound,
    'vibration': vibration,
    'prepSeconds': prepSeconds,
    'organizationMode': organizationModeToString(organizationMode),
    'continuousListCurrentIndex': continuousListCurrentIndex,
    'continuousListRestDate': continuousListRestDate,
    'continuousListLastAdvancedDate': continuousListLastAdvancedDate,
    'workoutReminderEnabled': workoutReminderEnabled,
    'workoutReminderHour': workoutReminderHour,
    'workoutReminderMinute': workoutReminderMinute,
    'themeMode': themeMode,
  };

  factory SettingsState.fromJson(Map<String, dynamic> json) => SettingsState(
    sound: json['sound'] ?? true,
    vibration: json['vibration'] ?? true,
    prepSeconds: (json['prepSeconds'] as num?)?.toInt() ?? 5,
    organizationMode: json['organizationMode'] != null ? organizationModeFromString(json['organizationMode']) : OrganizationMode.fixedDays,
    continuousListCurrentIndex: (json['continuousListCurrentIndex'] as num?)?.toInt() ?? 0,
    continuousListRestDate: json['continuousListRestDate']?.toString() ?? '',
    continuousListLastAdvancedDate: json['continuousListLastAdvancedDate']?.toString() ?? '',
    workoutReminderEnabled: json['workoutReminderEnabled'] ?? false,
    workoutReminderHour: (json['workoutReminderHour'] as num?)?.toInt() ?? 19,
    workoutReminderMinute: (json['workoutReminderMinute'] as num?)?.toInt() ?? 0,
    themeMode: json['themeMode']?.toString() ?? 'system',
  );
}

class PersonalRecord {
  final double weight;
  final int reps;
  final String date;
  final String routineName;

  PersonalRecord({
    required this.weight,
    required this.reps,
    required this.date,
    required this.routineName,
  });

  Map<String, dynamic> toJson() => {
    'weight': weight,
    'reps': reps,
    'date': date,
    'routineName': routineName,
  };

  factory PersonalRecord.fromJson(Map<String, dynamic> json) => PersonalRecord(
    weight: (json['weight'] as num?)?.toDouble() ?? 0.0,
    reps: (json['reps'] as num?)?.toInt() ?? 0,
    date: json['date'] ?? '',
    routineName: json['routineName'] ?? '',
  );
}

class WatchRestTimer {
  final int endTime; // Epoch milissegundos
  final int totalSeconds;
  final String nextExerciseName;
  final int nextSetNum;
  final int? nextTargetReps;
  final double? nextTargetWeight;
  final bool isPrep;

  WatchRestTimer({
    required this.endTime,
    required this.totalSeconds,
    required this.nextExerciseName,
    required this.nextSetNum,
    this.nextTargetReps,
    this.nextTargetWeight,
    required this.isPrep,
  });

  Map<String, dynamic> toJson() => {
    'endTime': endTime,
    'totalSeconds': totalSeconds,
    'nextExerciseName': nextExerciseName,
    'nextSetNum': nextSetNum,
    'nextTargetReps': nextTargetReps,
    'nextTargetWeight': nextTargetWeight,
    'isPrep': isPrep,
  };

  factory WatchRestTimer.fromJson(Map<String, dynamic> json) => WatchRestTimer(
    endTime: (json['endTime'] as num?)?.toInt() ?? 0,
    totalSeconds: (json['totalSeconds'] as num?)?.toInt() ?? 0,
    nextExerciseName: json['nextExerciseName'] ?? '',
    nextSetNum: (json['nextSetNum'] as num?)?.toInt() ?? 0,
    nextTargetReps: (json['nextTargetReps'] as num?)?.toInt(),
    nextTargetWeight: (json['nextTargetWeight'] as num?)?.toDouble(),
    isPrep: json['isPrep'] ?? false,
  );
}

class ActiveWorkoutState {
  final String name;
  final int startTime; // Epoch milissegundos
  final List<ActiveExercise> exercises;
  final int currentExerciseIndex;
  final int elapsedSeconds;
  final WorkoutRecovery recovery;
  final bool isWarmup;
  final int warmupDurationSeconds;
  final bool paused;
  final WatchRestTimer? restTimer;
  final bool postponed;
  final int heartRate;
  final int activeCalories;
  final RoutineExecutionType executionType;
  final int circuitCycles;

  ActiveWorkoutState({
    required this.name,
    required this.startTime,
    required this.exercises,
    required this.currentExerciseIndex,
    required this.elapsedSeconds,
    required this.recovery,
    required this.isWarmup,
    required this.warmupDurationSeconds,
    this.paused = false,
    this.restTimer,
    this.postponed = false,
    this.heartRate = 0,
    this.activeCalories = 0,
    this.executionType = RoutineExecutionType.standard,
    this.circuitCycles = 1,
  });

  ActiveWorkoutState copyWith({
    String? name,
    int? startTime,
    List<ActiveExercise>? exercises,
    int? currentExerciseIndex,
    int? elapsedSeconds,
    WorkoutRecovery? recovery,
    bool? isWarmup,
    int? warmupDurationSeconds,
    bool? paused,
    WatchRestTimer? restTimer,
    bool clearRestTimer = false,
    bool? postponed,
    int? heartRate,
    int? activeCalories,
    RoutineExecutionType? executionType,
    int? circuitCycles,
  }) {
    return ActiveWorkoutState(
      name: name ?? this.name,
      startTime: startTime ?? this.startTime,
      exercises: exercises ?? this.exercises,
      currentExerciseIndex: currentExerciseIndex ?? this.currentExerciseIndex,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      recovery: recovery ?? this.recovery,
      isWarmup: isWarmup ?? this.isWarmup,
      warmupDurationSeconds: warmupDurationSeconds ?? this.warmupDurationSeconds,
      paused: paused ?? this.paused,
      restTimer: clearRestTimer ? null : (restTimer ?? this.restTimer),
      postponed: postponed ?? this.postponed,
      heartRate: heartRate ?? this.heartRate,
      activeCalories: activeCalories ?? this.activeCalories,
      executionType: executionType ?? this.executionType,
      circuitCycles: circuitCycles ?? this.circuitCycles,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'startTime': startTime,
    'exercises': exercises.map((e) => e.toJson()).toList(),
    'currentExerciseIndex': currentExerciseIndex,
    'elapsedSeconds': elapsedSeconds,
    'recovery': recovery.toJson(),
    'isWarmup': isWarmup,
    'warmupDurationSeconds': warmupDurationSeconds,
    'paused': paused,
    'restTimer': restTimer?.toJson(),
    'postponed': postponed,
    'heartRate': heartRate,
    'activeCalories': activeCalories,
    'executionType': routineExecutionTypeToString(executionType),
    'circuitCycles': circuitCycles,
  };

  factory ActiveWorkoutState.fromJson(Map<String, dynamic> json) => ActiveWorkoutState(
    name: json['name'] ?? '',
    startTime: (json['startTime'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    exercises: json['exercises'] != null
        ? (json['exercises'] as List).map((e) => ActiveExercise.fromJson(e)).toList()
        : [],
    currentExerciseIndex: (json['currentExerciseIndex'] as num?)?.toInt() ?? 0,
    elapsedSeconds: (json['elapsedSeconds'] as num?)?.toInt() ?? 0,
    recovery: json['recovery'] != null
        ? WorkoutRecovery.fromJson(json['recovery'])
        : WorkoutRecovery(sleepOk: SleepQuality.okay, pain: [], warmUpDone: false),
    isWarmup: json['isWarmup'] ?? false,
    warmupDurationSeconds: (json['warmupDurationSeconds'] as num?)?.toInt() ?? 0,
    paused: json['paused'] ?? false,
    restTimer: json['restTimer'] != null ? WatchRestTimer.fromJson(json['restTimer']) : null,
    postponed: json['postponed'] ?? false,
    heartRate: (json['heartRate'] as num?)?.toInt() ?? 0,
    activeCalories: (json['activeCalories'] as num?)?.toInt() ?? 0,
    executionType: routineExecutionTypeFromString(json['executionType']),
    circuitCycles: (json['circuitCycles'] as num?)?.toInt() ?? 1,
  );
}


class WorkoutBlock {
  final String id;
  final String name;
  final List<String> routineIds;

  WorkoutBlock({
    required this.id,
    required this.name,
    required this.routineIds,
  });

  WorkoutBlock copyWith({
    String? id,
    String? name,
    List<String>? routineIds,
  }) {
    return WorkoutBlock(
      id: id ?? this.id,
      name: name ?? this.name,
      routineIds: routineIds ?? this.routineIds,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'routineIds': routineIds,
  };

  factory WorkoutBlock.fromJson(Map<String, dynamic> json) {
    return WorkoutBlock(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      routineIds: List<String>.from(json['routineIds'] ?? []),
    );
  }
}

class WeekTemplate {
  final String id;
  final String name;
  final Map<String, List<String>> days; // 'seg'..'dom' -> itens do planner

  WeekTemplate({
    required this.id,
    required this.name,
    required this.days,
  });

  WeekTemplate copyWith({String? id, String? name, Map<String, List<String>>? days}) {
    return WeekTemplate(
      id: id ?? this.id,
      name: name ?? this.name,
      days: days ?? this.days,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'days': days.map((k, v) => MapEntry(k, List<String>.from(v))),
  };

  factory WeekTemplate.fromJson(Map<String, dynamic> json) {
    final daysMap = <String, List<String>>{};
    (json['days'] as Map? ?? {}).forEach((k, v) {
      daysMap[k.toString()] = List<String>.from(v as List? ?? []);
    });
    return WeekTemplate(
      id: json['id'] ?? '',
      name: json['name'] ?? 'Modelo',
      days: daysMap,
    );
  }
}

class PlannerState {
  final List<LibraryExercise> library;
  final List<Routine> routines;
  final List<String> routineCategories;
  final Map<String, List<String>> planner;
  final Map<String, WeekTemplate> weekTemplates;
  final List<WorkoutBlock> continuousBlocks; // Dia -> lista de strings de ID/Prefixo
  final List<WorkoutLog> history;
  final Map<String, PersonalRecord> prs; // exerciseId -> record
  final Map<String, String> exerciseNotes; // exerciseId -> notes
  final List<BodyMeasurement> medidas;
  final SettingsState settings;
  final ActiveWorkoutState? activeWorkout;
  final DietState diet;
  final WorkoutStreak streak;
  final Map<String, DietHistoryDay> dietHistory;
  final List<String> deletedHealthWorkoutIds;
  final List<String> unlockedBadgeIds;
  final List<ActiveWorkoutState> postponedWorkouts;
  // Timestamps ISO por campo mesclável ('planner', 'continuousBlocks',
  // 'weekTemplates', 'routineCategories') para merge campo-a-campo no sync com a nuvem.
  final Map<String, String> fieldUpdatedAt;

  PlannerState({
    required this.library,
    required this.routines,
    List<String>? routineCategories,
    required this.planner,
    Map<String, WeekTemplate>? weekTemplates,
    required this.continuousBlocks,
    required this.history,
    required this.prs,
    required this.exerciseNotes,
    required this.medidas,
    required this.settings,
    this.activeWorkout,
    List<ActiveWorkoutState>? postponedWorkouts,
    required this.diet,
    Map<String, DietHistoryDay>? dietHistory,
    WorkoutStreak? streak,
    List<String>? deletedHealthWorkoutIds,
    List<String>? unlockedBadgeIds,
    Map<String, String>? fieldUpdatedAt,
  }) : routineCategories = routineCategories ?? [],
       weekTemplates = weekTemplates ?? {},
       dietHistory = dietHistory ?? {},
       deletedHealthWorkoutIds = deletedHealthWorkoutIds ?? [],
       unlockedBadgeIds = unlockedBadgeIds ?? [],
       postponedWorkouts = postponedWorkouts ?? [],
       streak = streak ??
            WorkoutStreak(
              currentWeekCount: 0,
              consecutiveWeeks: 0,
              lastWorkoutDate: '',
            ),
       fieldUpdatedAt = fieldUpdatedAt ?? {};

  PlannerState copyWith({
    List<LibraryExercise>? library,
    List<Routine>? routines,
    List<String>? routineCategories,
    Map<String, List<String>>? planner,
    Map<String, WeekTemplate>? weekTemplates,
    List<WorkoutBlock>? continuousBlocks,
    List<WorkoutLog>? history,
    Map<String, PersonalRecord>? prs,
    Map<String, String>? exerciseNotes,
    List<BodyMeasurement>? medidas,
    SettingsState? settings,
    ActiveWorkoutState? activeWorkout,
    List<ActiveWorkoutState>? postponedWorkouts,
    bool clearActiveWorkout = false,
    DietState? diet,
    WorkoutStreak? streak,
    Map<String, DietHistoryDay>? dietHistory,
    List<String>? deletedHealthWorkoutIds,
    List<String>? unlockedBadgeIds,
    Map<String, String>? fieldUpdatedAt,
  }) {
    return PlannerState(
      library: library ?? this.library,
      routines: routines ?? this.routines,
      routineCategories: routineCategories ?? this.routineCategories,
      planner: planner ?? this.planner,
      weekTemplates: weekTemplates ?? this.weekTemplates,
      continuousBlocks: continuousBlocks ?? this.continuousBlocks,
      history: history ?? this.history,
      prs: prs ?? this.prs,
      exerciseNotes: exerciseNotes ?? this.exerciseNotes,
      medidas: medidas ?? this.medidas,
      settings: settings ?? this.settings,
      activeWorkout: clearActiveWorkout ? null : (activeWorkout ?? this.activeWorkout),
      postponedWorkouts: postponedWorkouts ?? this.postponedWorkouts,
      diet: diet ?? this.diet,
      streak: streak ?? this.streak,
      dietHistory: dietHistory ?? this.dietHistory,
      deletedHealthWorkoutIds: deletedHealthWorkoutIds ?? this.deletedHealthWorkoutIds,
      unlockedBadgeIds: unlockedBadgeIds ?? this.unlockedBadgeIds,
      fieldUpdatedAt: fieldUpdatedAt ?? this.fieldUpdatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'library': library.map((e) => e.toJson()).toList(),
    'routines': routines.map((r) => r.toJson()).toList(),
    'routineCategories': routineCategories,
    'planner': planner,
    'weekTemplates': weekTemplates.map((k, v) => MapEntry(k, v.toJson())),
    'continuousBlocks': continuousBlocks.map((b) => b.toJson()).toList(),
    'history': history.map((h) => h.toJson()).toList(),
    'prs': prs.map((k, v) => MapEntry(k, v.toJson())),
    'medidas': medidas.map((m) => m.toJson()).toList(),
    'settings': settings.toJson(),
    'activeWorkout': activeWorkout?.toJson(),
    'postponedWorkouts': postponedWorkouts.map((w) => w.toJson()).toList(),
    'diet': diet.toJson(),
    'streak': streak.toJson(),
    'dietHistory': dietHistory.map((k, v) => MapEntry(k, v.toJson())),
    'deletedHealthWorkoutIds': deletedHealthWorkoutIds,
    'unlockedBadgeIds': unlockedBadgeIds,
    'fieldUpdatedAt': fieldUpdatedAt,
  };

  factory PlannerState.fromJson(Map<String, dynamic> json) {
    List<WorkoutBlock> parsedBlocks = [];
    if (json['continuousBlocks'] != null) {
      parsedBlocks = (json['continuousBlocks'] as List).map((b) => WorkoutBlock.fromJson(b)).toList();
    } else if (json['planner'] != null && json['planner']['continuous'] != null) {
      // Migrate old continuous list
      List<String> oldList = List<String>.from(json['planner']['continuous']);
      if (oldList.isNotEmpty) {
        parsedBlocks.add(WorkoutBlock(id: 'bloco-geral-migrado', name: 'Geral', routineIds: oldList));
      }
    }
    Map<String, List<String>> plannerMap = {};
    if (json['planner'] != null) {
      (json['planner'] as Map).forEach((k, v) {
        plannerMap[k.toString()] = List<String>.from(v);
      });
    }
    // 'continuous' é uma chave legada já migrada para continuousBlocks;
    // removê-la evita que dados antigos reapareçam como fallback no Watch/widget.
    plannerMap.remove('continuous');

    Map<String, PersonalRecord> prsMap = {};
    if (json['prs'] != null) {
      (json['prs'] as Map).forEach((k, v) {
        prsMap[k.toString()] = PersonalRecord.fromJson(Map<String, dynamic>.from(v));
      });
    }

    Map<String, DietHistoryDay> dietHistoryMap = {};
    if (json['dietHistory'] != null) {
      (json['dietHistory'] as Map).forEach((k, v) {
        dietHistoryMap[k.toString()] = DietHistoryDay.fromJson(Map<String, dynamic>.from(v));
      });
    }

    Map<String, String> exerciseNotesMap = {};
    if (json['exerciseNotes'] != null) {
      (json['exerciseNotes'] as Map).forEach((k, v) {
        exerciseNotesMap[k.toString()] = v.toString();
      });
    }

    Map<String, WeekTemplate> weekTemplatesMap = {};
    if (json['weekTemplates'] != null) {
      (json['weekTemplates'] as Map).forEach((k, v) {
        weekTemplatesMap[k.toString()] =
            WeekTemplate.fromJson(Map<String, dynamic>.from(v as Map));
      });
    }

    final now = DateTime.now();
    final todayStr = "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

    return PlannerState(
      library: json['library'] != null
          ? (json['library'] as List).map((e) => LibraryExercise.fromJson(e)).toList()
          : [],
      routines: json['routines'] != null
          ? (json['routines'] as List).map((r) => Routine.fromJson(r)).toList()
          : [],
      routineCategories: json['routineCategories'] != null
          ? (json['routineCategories'] as List)
              .map((c) => c.toString().trim())
              .where((c) => c.isNotEmpty)
              .toList()
          : [],
      planner: plannerMap,
      weekTemplates: weekTemplatesMap,
      continuousBlocks: parsedBlocks,
      history: json['history'] != null
          ? (json['history'] as List).map((h) => WorkoutLog.fromJson(h)).toList()
          : [],
      prs: prsMap,
      medidas: json['medidas'] != null
          ? (json['medidas'] as List).map((m) => BodyMeasurement.fromJson(m)).toList()
          : [],
      settings: json['settings'] != null
          ? SettingsState.fromJson(json['settings'])
          : SettingsState(sound: true, vibration: true, prepSeconds: 5),
      activeWorkout: json['activeWorkout'] != null
          ? ActiveWorkoutState.fromJson(json['activeWorkout'])
          : null,
      postponedWorkouts: json['postponedWorkouts'] != null
          ? (json['postponedWorkouts'] as List).map((w) => ActiveWorkoutState.fromJson(w)).toList()
          : (json['postponedWorkout'] != null 
              ? [ActiveWorkoutState.fromJson(json['postponedWorkout'])]
              : []),
      diet: json['diet'] != null
          ? DietState.fromJson(json['diet'])
          : DietState(
              caloriesGoal: 2000,
              proteinGoal: 150.0,
              carbsGoal: 200.0,
              fatGoal: 70.0,
              waterGoalMl: 2000,
              meals: [],
              waterIntakeMl: 0,
              fasting: FastingState(history: []),
              abstinence: [],
              lastDietDate: todayStr,
            ),
      streak: json['streak'] != null
          ? WorkoutStreak.fromJson(Map<String, dynamic>.from(json['streak']))
          : WorkoutStreak(currentWeekCount: 0, consecutiveWeeks: 0, lastWorkoutDate: ''),
      dietHistory: dietHistoryMap,
      deletedHealthWorkoutIds: json['deletedHealthWorkoutIds'] != null 
          ? List<String>.from(json['deletedHealthWorkoutIds'])
          : [],
      unlockedBadgeIds: json['unlockedBadgeIds'] != null
          ? List<String>.from(json['unlockedBadgeIds'])
          : [],
      exerciseNotes: exerciseNotesMap,
      fieldUpdatedAt: json['fieldUpdatedAt'] != null
          ? Map<String, String>.from(
              (json['fieldUpdatedAt'] as Map).map(
                (k, v) => MapEntry(k.toString(), v.toString()),
              ),
            )
          : {},
    );
  }
}
