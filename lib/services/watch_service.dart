import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/routine.dart';
import '../models/exercise.dart';
import '../models/planner_state.dart';
import '../models/workout_log.dart';
import '../models/notification_preferences.dart';
import '../providers/tracker_provider.dart';

class WatchService {
  static final WatchService instance = WatchService._internal();
  WatchService._internal();

  final MethodChannel _channel =
      const MethodChannel('com.vicente.losmooscles/watch');
  TrackerProvider? _provider;

  String? _lastSentRoutinesJson;
  String? _lastSentLibraryJson;
  String? _lastSentPlannerJson;
  String? _lastSentActiveWorkoutJson;
  String? _lastSentWidgetDataJson;

  /// Called when native side sends 'navigateToWorkout' (e.g. user tapped rest timer notification)
  VoidCallback? onNavigateToWorkout;

  void init(TrackerProvider provider) {
    _provider = provider;
    _channel.setMethodCallHandler(_handleMethodCall);

    // Only send initial data if state is loaded and ready
    if (provider.state != null && !provider.isLoading) {
      // Send only today's routines for selective sync
      sendTodayRoutines(provider.state!.settings, provider.state!.planner, provider.state!.routines, provider.state!.streak, provider.state!.continuousBlocks);
      // Agenda o resumo semanal (domingo 20h) — idempotente
      _channel.invokeMethod('scheduleWeeklyReport').catchError((_) => null);
      sendLibrary(provider.state!.library);
      sendPlanner(provider.state!.planner);
      if (provider.state!.activeWorkout != null) {
        sendActiveWorkout(provider.state!.activeWorkout!);
      }
      syncWidgetData();
    }
  }

  Future<void> syncNotificationPreferences(
      NotificationPreferences prefs) async {
    try {
      await _channel.invokeMethod('syncNotificationPreferences', prefs.toMap());
    } catch (e) {
      debugPrint('[WatchService] Error syncing notification preferences: $e');
    }
  }

  Future<void> sendWorkoutReminder(
      bool enabled, int hour, int minute) async {
    try {
      await _channel.invokeMethod('scheduleWorkoutReminder', {
        'enabled': enabled,
        'hour': hour,
        'minute': minute,
      });
    } catch (e) {
      debugPrint('[WatchService] Error scheduling workout reminder: $e');
    }
  }

  Future<void> _handleMethodCall(MethodCall call) async {
    if (_provider == null) return;

    switch (call.method) {
      case 'skipRestTimer':
        _provider!.clearRestTimer();
        break;

      case 'startWorkout':
        String routineId;
        List? customExercisesJson;
        if (call.arguments is Map) {
          routineId = call.arguments['routineId'] as String;
          customExercisesJson = call.arguments['customExercises'] as List?;
        } else {
          routineId = call.arguments as String;
        }

        final existing = _provider!.state?.activeWorkout;
        if (existing != null && !existing.postponed) {
          debugPrint(
              '[WatchService] startWorkout from Watch ignored — iOS already has active workout');
          sendActiveWorkout(existing, force: true);
          break;
        }

        final cleanRoutineId = routineId.startsWith('routine:')
            ? routineId.substring(8)
            : routineId;
        final baseRoutine = _provider!.state?.routines.firstWhere(
          (r) => r.id == routineId || r.id == cleanRoutineId || 'routine:${r.id}' == routineId,
          orElse: () => Routine(id: '', name: '', defaultRest: 0, exercises: []),
        );
        if (baseRoutine != null && baseRoutine.id.isNotEmpty) {
          Routine routineToStart = baseRoutine;
          if (customExercisesJson != null) {
            final List<RoutineExercise> customExList = [];
            for (var item in customExercisesJson) {
              final String exId = item['exerciseId'] as String;
              final int sets = (item['sets'] as num).toInt();
              final int reps = (item['reps'] as num).toInt();
              final double weight = (item['weight'] as num).toDouble();

              final orig = baseRoutine.exercises.firstWhere(
                (e) => e.exerciseId == exId,
                orElse: () => baseRoutine.exercises.first,
              );
              customExList.add(RoutineExercise(
                id: orig.id,
                exerciseId: exId,
                sets: sets,
                reps: reps,
                rest: orig.rest,
                weight: weight,
              ));
            }
            routineToStart = Routine(
              id: baseRoutine.id,
              name: baseRoutine.name,
              defaultRest: baseRoutine.defaultRest,
              exercises: customExList,
              isDynamicExercise: baseRoutine.isDynamicExercise,
              executionType: baseRoutine.executionType,
              circuitCycles: baseRoutine.circuitCycles,
            );
          }

          _provider!.startWorkout(
              routineToStart,
              WorkoutRecovery(
                  sleepOk: SleepQuality.okay, pain: [], warmUpDone: false),
              false);
          _provider!.persistActiveWorkoutState();
          // Envia de volta o estado atualizado do treino ativo
          if (_provider!.state?.activeWorkout != null) {
            sendActiveWorkout(_provider!.state!.activeWorkout!);
          }
        }
        break;

      case 'toggleSet':
        final int exerciseIndex = call.arguments['exerciseIndex'] as int;
        final int setIndex = call.arguments['setIndex'] as int;
        final bool isDone = call.arguments['isDone'] as bool;
        final bool isFailure = call.arguments['isFailure'] as bool? ?? false;
        final int? failureRep = call.arguments['failureRep'] as int?;
        final double? distance =
            (call.arguments['distance'] as num?)?.toDouble();
        final int? duration = call.arguments['duration'] as int?;

        _provider!.completeSet(
          exerciseIndex,
          setIndex,
          isDone,
          distance: distance,
          duration: duration,
          isFailure: isFailure,
          failureRep: failureRep,
        );

        // Espelha o foco no iPhone para o exercício ativo no Watch
        final updatedActive = _provider!.state?.activeWorkout;
        if (updatedActive != null) {
          if (exerciseIndex >= 0 &&
              exerciseIndex < updatedActive.exercises.length &&
              updatedActive.currentExerciseIndex != exerciseIndex) {
            _provider!.setCurrentExerciseIndex(exerciseIndex);
          }
          sendActiveWorkout(_provider!.state!.activeWorkout!);
        }
        break;

      case 'updateCardio':
        final int exerciseIndex = call.arguments['exerciseIndex'] as int;
        final int setIndex = call.arguments['setIndex'] as int;
        final double distance = (call.arguments['distance'] as num).toDouble();
        final int duration = call.arguments['duration'] as int;

        final active = _provider!.state?.activeWorkout;
        if (active != null && exerciseIndex < active.exercises.length) {
          final ex = active.exercises[exerciseIndex];
          if (setIndex < ex.setsState.length) {
            _provider!.completeSet(
              exerciseIndex,
              setIndex,
              ex.setsState[setIndex],
              distance: distance,
              duration: duration,
              isFailure: ex.failureReport[setIndex],
              failureRep: ex.failureReps[setIndex],
            );
            if (_provider!.state?.activeWorkout != null) {
              sendActiveWorkout(_provider!.state!.activeWorkout!);
            }
          }
        }
        break;

      case 'updateFailure':
        final int exerciseIndex = call.arguments['exerciseIndex'] as int;
        final int setIndex = call.arguments['setIndex'] as int;
        final bool isFailure = call.arguments['isFailure'] as bool;
        final int? failureRep = call.arguments['failureRep'] as int?;

        final active = _provider!.state?.activeWorkout;
        if (active != null && exerciseIndex < active.exercises.length) {
          final ex = active.exercises[exerciseIndex];
          if (setIndex < ex.setsState.length) {
            final pc = setIndex < ex.performedCardios.length
                ? ex.performedCardios[setIndex]
                : null;
            _provider!.completeSet(
              exerciseIndex,
              setIndex,
              ex.setsState[setIndex],
              distance: pc?.distanceKm,
              duration: pc?.durationSeconds,
              isFailure: isFailure,
              failureRep: failureRep,
            );
            if (_provider!.state?.activeWorkout != null) {
              sendActiveWorkout(_provider!.state!.activeWorkout!);
            }
          }
        }
        break;

      case 'addDropSet':
        final int exerciseIndex = call.arguments['exerciseIndex'] as int;
        final int setIndex = call.arguments['setIndex'] as int;
        final double dropWeight = (call.arguments['dropWeight'] as num).toDouble();
        final int dropReps = call.arguments['dropReps'] as int;

        _provider!.workoutProvider?.addDropSet(exerciseIndex, setIndex, dropWeight, dropReps);
        _provider!.persistActiveWorkoutState();
        if (_provider!.state?.activeWorkout != null) {
          sendActiveWorkout(_provider!.state!.activeWorkout!);
        }
        break;

      case 'addExtraSet':
        final int exerciseIndex = call.arguments['exerciseIndex'] as int;
        _provider!.workoutProvider?.addExtraSet(exerciseIndex);
        _provider!.persistActiveWorkoutState();
        if (_provider!.state?.activeWorkout != null) {
          sendActiveWorkout(_provider!.state!.activeWorkout!);
        }
        break;

      case 'swapExercise':
        final int exerciseIndex = call.arguments['exerciseIndex'] as int;
        final String newExerciseId = call.arguments['newExerciseId'] as String;
        final active = _provider!.state?.activeWorkout;
        if (active != null &&
            exerciseIndex >= 0 &&
            exerciseIndex < active.exercises.length) {
          final oldExId = active.exercises[exerciseIndex].id;
          final newLibEx = _provider!.state?.library
              .where((l) => l.id == newExerciseId)
              .firstOrNull;
          if (newLibEx != null) {
            _provider!.workoutProvider?.replaceActiveExercise(oldExId, newLibEx);
            _provider!.persistActiveWorkoutState();
            if (_provider!.state?.activeWorkout != null) {
              sendActiveWorkout(_provider!.state!.activeWorkout!);
            }
          }
        }
        break;

      case 'skipRest':
        _provider!.clearRestTimer();
        // Envia estado atualizado após pular descanso
        Future.delayed(const Duration(milliseconds: 100), () {
          if (_provider!.state?.activeWorkout != null) {
            sendActiveWorkout(_provider!.state!.activeWorkout!);
          } else {
            sendActiveWorkoutCleared();
          }
        });
        break;

      case 'adjustRestTimer':
        final int seconds = call.arguments is Map
            ? (call.arguments['seconds'] as num).toInt()
            : (call.arguments as num).toInt();
        _provider!.workoutProvider?.adjustRestTimer(seconds);
        Future.delayed(const Duration(milliseconds: 100), () {
          if (_provider!.state?.activeWorkout != null) {
            sendActiveWorkout(_provider!.state!.activeWorkout!);
          }
        });
        break;

      case 'updateExerciseWeightReps':
        final int exerciseIndex = call.arguments['exerciseIndex'] as int;
        final double weight = (call.arguments['weight'] as num).toDouble();
        final int reps = call.arguments['reps'] as int;
        final int? setIndex = (call.arguments['setIndex'] as num?)?.toInt();
        if (setIndex != null) {
          _provider!
              .updateExerciseSetWeightReps(exerciseIndex, setIndex, weight, reps);
        } else {
          _provider!.updateExerciseWeightReps(exerciseIndex, weight, reps);
        }
        // Envia estado atualizado após alterar carga/reps
        Future.delayed(const Duration(milliseconds: 100), () {
          if (_provider!.state?.activeWorkout != null) {
            sendActiveWorkout(_provider!.state!.activeWorkout!);
          }
        });
        break;

      case 'updateExerciseSetWeightReps':
        final int exerciseIndex = call.arguments['exerciseIndex'] as int;
        final int setIndex = call.arguments['setIndex'] as int;
        final double weight = (call.arguments['weight'] as num).toDouble();
        final int reps = call.arguments['reps'] as int;
        _provider!
            .updateExerciseSetWeightReps(exerciseIndex, setIndex, weight, reps);
        Future.delayed(const Duration(milliseconds: 100), () {
          if (_provider!.state?.activeWorkout != null) {
            sendActiveWorkout(_provider!.state!.activeWorkout!);
          }
        });
        break;

      case 'startSingleExercise':
        final String exerciseId = call.arguments as String;
        final cleanExId = exerciseId.startsWith('exercise:')
            ? exerciseId.substring(9)
            : exerciseId;
        final exercise = _provider!.state?.library.firstWhere(
          (e) => e.id == exerciseId || e.id == cleanExId || 'exercise:${e.id}' == exerciseId,
          orElse: () => LibraryExercise(
            id: '',
            name: '',
            muscle: '',
            measurementType: MeasurementType.reps,
          ),
        );
        if (exercise != null && exercise.id.isNotEmpty) {
          _provider!.startSingleExercise(exercise);
          if (_provider!.state?.activeWorkout != null) {
            sendActiveWorkout(_provider!.state!.activeWorkout!);
          }
        }
        break;

      case 'completeWorkout':
        final active = _provider!.state?.activeWorkout;
        if (active != null) {
          final duration = active.elapsedSeconds;
          final args = call.arguments;
          int rpe = 7;
          String notes = 'Treino concluído via Apple Watch';
          if (args is Map) {
            rpe = (args['rpe'] as num?)?.toInt() ?? rpe;
            notes = args['notes'] as String? ?? notes;
          }
          _provider!.finishWorkout(duration, rpe, notes);
          _channel.invokeMethod('workoutFinished');
        }
        break;

      case 'cancelWorkout':
        _provider!.discardActiveWorkout();
        _channel.invokeMethod('workoutCancelled');
        break;

      case 'postponeWorkout':
        _provider!.postponeActiveWorkout();
        _channel.invokeMethod('workoutPostponed');
        break;

      case 'resumeWorkout':
        if (_provider!.postponedWorkouts.isNotEmpty) {
          _provider!.resumePostponedWorkout(0);
        }
        _channel.invokeMethod('workoutResumed');
        break;

      case 'togglePause':
        bool isPaused = false;
        if (call.arguments is bool) {
          isPaused = call.arguments as bool;
        } else if (call.arguments is Map) {
          isPaused = call.arguments['paused'] as bool? ?? false;
        } else if (call.arguments != null) {
          isPaused = call.arguments.toString() == 'true';
        }
        _provider!.pauseWorkout(isPaused);
        // Envia estado atualizado ao watch imediatamente
        Future.delayed(const Duration(milliseconds: 100), () {
          if (_provider!.state?.activeWorkout != null) {
            sendActiveWorkout(_provider!.state!.activeWorkout!);
          }
        });
        break;

      case 'sessionActivated':
        debugPrint("[WatchService] Native session activated, syncing state...");
        if (_provider != null &&
            !_provider!.isLoading &&
            _provider!.currentUserId.isNotEmpty) {
          sendRoutines(_provider!.state?.routines ?? []);
          sendLibrary(_provider!.state?.library ?? []);
          sendPlanner(_provider!.state?.planner ?? {});
          if (_provider!.state?.activeWorkout != null) {
            sendActiveWorkout(_provider!.state!.activeWorkout!);
          } else {
            sendActiveWorkoutCleared();
          }

          // Reconcile widget/watch water before pushing back to avoid overwriting newer edits.
          unawaited(_provider!.syncWaterFromWidget().then((_) {
            final currentState = _provider?.state;
            if (currentState != null && !_provider!.isLoading) {
              sendWaterData(
                currentState.diet.waterIntakeMl,
                currentState.diet.waterGoalMl,
                updatedAtMs: currentState.diet.waterUpdatedAtMs,
                clearPendingDelta: false,
              );
            }
          }));
          // Reconcile with Watch-initiated workout persisted in App Group.
          _provider!.syncActiveWorkoutFromWidget();
        } else {
          debugPrint(
              "[WatchService] Skipping sessionActivated sync while state is loading");
        }
        break;

      case 'syncOfflineWorkout':
        // arguments = { "workoutData": {...WatchActiveWorkoutState...}, "workoutId": "..." }
        final args = call.arguments as Map;
        final Map<String, dynamic> workoutData =
            Map<String, dynamic>.from(args['workoutData'] as Map);
        try {
          // O Watch envia o estado do treino ativo + o id da fila separadamente.
          // Convertemos para WorkoutLog no provider para gerar métricas corretas
          // (volume, séries, cardio) e usar o id da fila na deduplicação.
          final workoutId = (args['workoutId'] as String?) ??
              (workoutData['id'] as String?) ??
              '';
          _provider!.addOfflineWatchWorkout(workoutData, workoutId);
          debugPrint(
              "[WatchService] Synced offline workout from watch: $workoutId");
          if (workoutId.isNotEmpty) {
            await _channel.invokeMethod('ackOfflineWorkout', workoutId);
          }
        } catch (e) {
          debugPrint("[WatchService] Erro ao processar treino offline: $e");
        }
        break;

      case 'updateWaterIntake':
        if (call.arguments is Map) {
          final map = Map<String, dynamic>.from(call.arguments as Map);
          final int currentWater =
              (map['waterIntakeMl'] as num?)?.toInt() ?? 0;
          final String dateStr =
              map['waterIntakeDate']?.toString() ?? '';
          final int updatedAtMs =
              (map['waterUpdatedAtMs'] as num?)?.toInt() ?? 0;
          _provider?.applyWaterFromWatch(
            currentWater,
            dateStr: dateStr,
            updatedAtMs: updatedAtMs,
          );
        } else if (call.arguments is num) {
          final int currentWater = (call.arguments as num).toInt();
          _provider?.applyWaterFromWatch(currentWater);
        }
        break;

      case 'changeExercise':
        final int exerciseIndex = call.arguments as int;
        _provider!.setCurrentExerciseIndex(exerciseIndex);
        if (_provider!.state?.activeWorkout != null) {
          sendActiveWorkout(_provider!.state!.activeWorkout!);
        }
        break;

      case 'updateHealthMetrics':
        final int heartRate = (call.arguments['heartRate'] as num).toInt();
        final int activeCalories =
            (call.arguments['activeCalories'] as num).toInt();
        _provider!.updateHealthMetrics(heartRate, activeCalories);
        break;

      case 'navigateToWorkout':
        // Called by native iOS when user taps the rest timer notification
        onNavigateToWorkout?.call();
        break;

      case 'updateActiveWorkoutFromWatch':
        // The Watch pushed its in-progress workout state to iOS.
        // Apply it so the iOS side can mirror/reconcile the workout.
        final String workoutJson = call.arguments as String;
        try {
          final Map<String, dynamic> watchData =
              Map<String, dynamic>.from(json.decode(workoutJson) as Map);
          _provider!.applyActiveWorkoutFromWatch(watchData);
          _provider!.persistActiveWorkoutState();
          if (_provider!.state?.activeWorkout != null) {
            sendActiveWorkout(_provider!.state!.activeWorkout!);
          }
        } catch (e) {
          debugPrint(
              '[WatchService] Error applying active workout from Watch: $e');
        }
        break;

      case 'appDidEnterBackground':
        // App is entering background - ensure timer state is persisted
        debugPrint('[WatchService] App entering background');
        if (_provider?.state?.activeWorkout != null) {
          // Save current workout state to shared preferences for recovery
          _provider?.persistActiveWorkoutState();
        }
        break;

      case 'appWillEnterForeground':
        // App is returning to foreground - restore timer if needed
        debugPrint('[WatchService] App entering foreground');
        if (_provider?.state?.activeWorkout != null) {
          // Recalculate elapsed time based on persisted start time
          _provider?.recalculateWorkoutElapsedTime();
        }
        break;

      default:
        break;
    }
  }

  Future<void> sendRoutines(List<Routine> routines) async {
    try {
      final List<Map<String, dynamic>> routinesJson =
          routines.map((r) => r.toJson()).toList();
      final serialized = json.encode(routinesJson);
      if (serialized == _lastSentRoutinesJson) return;
      _lastSentRoutinesJson = serialized;
      await _channel.invokeMethod('updateRoutines', serialized);
    } on PlatformException catch (e) {
      debugPrint("[WatchService] Erro ao enviar rotinas: $e");
    }
  }

  List<Routine> _getTodayRoutines(SettingsState settings, Map<String, List<String>> planner, List<Routine> routines, WorkoutStreak streak, [List<WorkoutBlock> continuousBlocks = const []]) {
    final mode = settings.organizationMode;

    if (mode == OrganizationMode.continuousList) {
      final now = DateTime.now();
      final todayKey = "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
      if (settings.continuousListRestDate == todayKey) return [];
      // Prefere os blocos contínuos (lista plana); fallback para planner['continuous'] legado
      final list = continuousBlocks.isNotEmpty
          ? continuousBlocks.map((b) => b.routineIds).expand((x) => x).toList()
          : (planner['continuous'] ?? []);
      if (list.isEmpty) return [];
      final idx = settings.continuousListCurrentIndex % list.length;

      List<String> targetIds = [list[idx]];
      if (continuousBlocks.isNotEmpty) {
        int offset = 0;
        for (final block in continuousBlocks) {
          if (block.routineIds.isEmpty) continue;
          if (idx >= offset && idx < offset + block.routineIds.length) {
            targetIds = block.routineIds;
            break;
          }
          offset += block.routineIds.length;
        }
      }

      final List<Routine> resolved = [];
      for (final targetId in targetIds) {
        if (targetId.startsWith('exercise:')) continue;
        final match = routines
            .where((r) => targetId == r.id || targetId == "routine:${r.id}")
            .firstOrNull;
        if (match != null) resolved.add(match);
      }
      return resolved;
    } else if (mode == OrganizationMode.weeklyGoals) {
      final list = planner['weekly'] ?? [];
      final completed = streak.completedThisWeekRoutines;
      final remaining = list.where((id) {
         final actualId = id.startsWith('routine:') ? id.substring(8) : id;
         final routine = routines.firstWhere((r) => r.id == actualId, orElse: () => Routine(id: '', name: '', defaultRest: 0, exercises: []));
         if (routine.id.isEmpty) return false;
         return !completed.contains(routine.name);
      }).toList();
      
      if (remaining.isEmpty) return [];
      final targetId = remaining.first;
      return routines.where((r) => targetId == r.id || targetId == "routine:${r.id}").toList();
    }

    // Default: fixedDays
    final calendar = DateTime.now();
    final weekday = calendar.weekday;
    final String todayKey;
    switch (weekday) {
      case 7:
        todayKey = "dom";
        break;
      case 1:
        todayKey = "seg";
        break;
      case 2:
        todayKey = "ter";
        break;
      case 3:
        todayKey = "qua";
        break;
      case 4:
        todayKey = "qui";
        break;
      case 5:
        todayKey = "sex";
        break;
      case 6:
        todayKey = "sab";
        break;
      default:
        todayKey = "seg";
    }

    final plannedIds = planner[todayKey] ?? [];
    return routines
        .where((r) =>
            plannedIds.contains(r.id) ||
            plannedIds.contains("routine:${r.id}"))
        .toList();
  }

  Future<void> sendTodayRoutines(SettingsState settings, Map<String, List<String>> planner, List<Routine> routines, WorkoutStreak streak, [List<WorkoutBlock> continuousBlocks = const []]) async {
    try {
      final todayRoutines = _getTodayRoutines(settings, planner, routines, streak, continuousBlocks);

      // Send only today's routines to reduce bandwidth
      final List<Map<String, dynamic>> routinesJson =
          todayRoutines.map((r) => r.toJson()).toList();
      final serialized = json.encode(routinesJson);
      if (serialized == _lastSentRoutinesJson) return;
      _lastSentRoutinesJson = serialized;
      await _channel.invokeMethod('updateRoutines', serialized);
    } on PlatformException catch (e) {
      debugPrint("[WatchService] Erro ao enviar rotinas de hoje: $e");
    }
  }

  Future<void> sendLibrary(List<LibraryExercise> library) async {
    try {
      final List<Map<String, dynamic>> libraryJson =
          library.map((e) => e.toJson()).toList();
      final serialized = json.encode(libraryJson);
      if (serialized == _lastSentLibraryJson) return;
      _lastSentLibraryJson = serialized;
      await _channel.invokeMethod('updateLibrary', serialized);
    } on PlatformException catch (e) {
      debugPrint("[WatchService] Erro ao enviar biblioteca: $e");
    }
  }

  Future<void> sendActiveWorkout(ActiveWorkoutState activeWorkout,
      {bool force = false}) async {
    try {
      final jsonMap = activeWorkout.toJson();
      final structureMap = Map<String, dynamic>.from(jsonMap)
        ..remove('elapsedSeconds')
        ..remove('warmupDurationSeconds')
        ..remove('heartRate')
        ..remove('activeCalories');
      final serializedStructure = json.encode(structureMap);

      if (!force && serializedStructure == _lastSentActiveWorkoutJson) {
        return; // Skip if identical structure
      }
      _lastSentActiveWorkoutJson = serializedStructure;
      await _channel.invokeMethod('updateActiveWorkout', json.encode(jsonMap));
    } on PlatformException catch (e) {
      debugPrint("[WatchService] Erro ao enviar treino ativo: $e");
    }
  }

  Future<void> prepareWatchApp() async {
    try {
      await _channel.invokeMethod('prepareWatchApp');
    } on PlatformException catch (e) {
      debugPrint("[WatchService] Erro ao preparar app no watch: $e");
    }
  }

  Future<void> sendActiveWorkoutCleared() async {
    try {
      _lastSentActiveWorkoutJson = null;
      await _channel.invokeMethod('clearActiveWorkout');
    } on PlatformException catch (e) {
      debugPrint("[WatchService] Erro ao limpar treino ativo no watch: $e");
    }
  }

  Future<void> sendPlanner(Map<String, List<String>> planner) async {
    try {
      final state = _provider?.state;
      Map<String, List<String>> effectivePlanner = planner.map(
        (k, v) => MapEntry(k, List<String>.from(v)),
      );

      // Quando o usuário usa Lista Contínua, projeta os treinos ativos de hoje
      // na chave do dia atual para o Watch exibir exatamente "Treinos de Hoje".
      if (state != null &&
          state.settings.organizationMode == OrganizationMode.continuousList) {
        final weekdayKeys = ['seg', 'ter', 'qua', 'qui', 'sex', 'sab', 'dom'];
        final todayKey = weekdayKeys[DateTime.now().weekday - 1];
        if (_provider?.isContinuousRestToday == true) {
          effectivePlanner[todayKey] = [];
        } else {
          final todayRoutines = _getTodayRoutines(
            state.settings,
            state.planner,
            state.routines,
            state.streak,
            state.continuousBlocks,
          );
          effectivePlanner[todayKey] =
              todayRoutines.map((r) => 'routine:${r.id}').toList();
        }
      }

      final serialized = json.encode(effectivePlanner);
      if (serialized == _lastSentPlannerJson) return;
      _lastSentPlannerJson = serialized;
      await _channel.invokeMethod('updatePlanner', serialized);
    } on PlatformException catch (e) {
      debugPrint("[WatchService] Erro ao enviar planner: $e");
    }
  }

  String _dateKey(DateTime d) =>
      "${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}";

  String _isoWeekKey(DateTime date) {
    final day = DateTime.utc(date.year, date.month, date.day);
    final thursday = day.add(Duration(days: DateTime.thursday - date.weekday));
    final firstJan = DateTime.utc(thursday.year, 1, 1);
    final weekNumber = ((thursday.difference(firstJan).inDays) ~/ 7) + 1;
    return '${thursday.year}-W${weekNumber.toString().padLeft(2, '0')}';
  }

  List<Routine> _resolveRoutinesForDate(
    DateTime targetDate,
    SettingsState settings,
    Map<String, List<String>> planner,
    List<Routine> routines,
    WorkoutStreak streak,
    List<WorkoutBlock> continuousBlocks, {
    required bool isSameIsoWeek,
    int continuousBlockOffset = 0,
  }) {
    final mode = settings.organizationMode;

    if (mode == OrganizationMode.continuousList) {
      final dateKey = _dateKey(targetDate);
      if (settings.continuousListRestDate == dateKey) return [];
      final nonEmptyBlocks =
          continuousBlocks.where((b) => b.routineIds.isNotEmpty).toList();
      final list = continuousBlocks.isNotEmpty
          ? nonEmptyBlocks.map((b) => b.routineIds).expand((x) => x).toList()
          : (planner['continuous'] ?? []);
      if (list.isEmpty) return [];
      final idx = settings.continuousListCurrentIndex % list.length;

      List<String> targetIds = [list[idx]];
      if (nonEmptyBlocks.isNotEmpty) {
        int currentBlockIdx = 0;
        int offset = 0;
        for (int i = 0; i < nonEmptyBlocks.length; i++) {
          final len = nonEmptyBlocks[i].routineIds.length;
          if (idx >= offset && idx < offset + len) {
            currentBlockIdx = i;
            break;
          }
          offset += len;
        }
        final targetBlockIdx =
            (currentBlockIdx + continuousBlockOffset) % nonEmptyBlocks.length;
        targetIds = nonEmptyBlocks[targetBlockIdx].routineIds;
      } else if (continuousBlockOffset > 0) {
        targetIds = [list[(idx + continuousBlockOffset) % list.length]];
      }

      final List<Routine> resolved = [];
      for (final targetId in targetIds) {
        if (targetId.startsWith('exercise:')) continue;
        final match = routines
            .where((r) => targetId == r.id || targetId == "routine:${r.id}")
            .firstOrNull;
        if (match != null) resolved.add(match);
      }
      return resolved;
    } else if (mode == OrganizationMode.weeklyGoals) {
      final list = planner['weekly'] ?? [];
      final completed =
          isSameIsoWeek ? streak.completedThisWeekRoutines : const <String>[];
      final remaining = list.where((id) {
        final actualId = id.startsWith('routine:') ? id.substring(8) : id;
        final routine = routines.firstWhere(
          (r) => r.id == actualId,
          orElse: () => Routine(id: '', name: '', defaultRest: 0, exercises: []),
        );
        if (routine.id.isEmpty) return false;
        return !completed.contains(routine.name);
      }).toList();

      if (remaining.isEmpty) return [];
      final targetId = remaining.first;
      return routines
          .where((r) => targetId == r.id || targetId == "routine:${r.id}")
          .toList();
    }

    // Default: fixedDays
    const keys = ['seg', 'ter', 'qua', 'qui', 'sex', 'sab', 'dom'];
    final dayKey = keys[(targetDate.weekday - 1).clamp(0, 6)];
    final plannedIds = planner[dayKey] ?? [];
    return routines
        .where((r) =>
            plannedIds.contains(r.id) ||
            plannedIds.contains("routine:${r.id}"))
        .toList();
  }

  List<String> _exerciseNamesForRoutine(
    Routine routine,
    List<LibraryExercise> library,
  ) {
    return routine.exercises.take(5).map<String>((e) {
      final libEx = library.firstWhere(
        (l) => l.id == e.exerciseId,
        orElse: () => LibraryExercise(
            id: '',
            name: 'Exercício',
            muscle: '',
            measurementType: MeasurementType.reps),
      );
      return libEx.name;
    }).toList();
  }

  Future<void> syncWidgetData({bool force = false}) async {
    try {
      if (_provider == null ||
          _provider!.isLoading ||
          _provider!.currentUserId.isEmpty) {
        return;
      }
      final state = _provider!.state;
      if (state == null) return;

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final todayStr = _dateKey(today);
      final currentWeekKey = _isoWeekKey(today);

      final todayRoutines = _resolveRoutinesForDate(
        today,
        state.settings,
        state.planner,
        state.routines,
        state.streak,
        state.continuousBlocks,
        isSameIsoWeek: true,
      );
      final completedToday = state.streak.completedTodayRoutines;
      final isContinuousDoneToday =
          state.settings.organizationMode == OrganizationMode.continuousList &&
          completedToday.isNotEmpty;

      final String todayRoutineName = isContinuousDoneToday
          ? completedToday.toSet().join(' • ')
          : (todayRoutines.isNotEmpty
              ? todayRoutines.first.name
              : "Nenhum treino planejado");
      final int todayRoutineExerciseCount = isContinuousDoneToday
          ? 0
          : (todayRoutines.isNotEmpty ? todayRoutines.first.exercises.length : 0);
      final List<String> todayRoutineExercises =
          (!isContinuousDoneToday && todayRoutines.isNotEmpty)
              ? _exerciseNamesForRoutine(todayRoutines.first, state.library)
              : [];

      // Pré-calcula os próximos 7 dias para o widget virar sozinho à meia-noite sem abrir o app.
      final Map<String, Map<String, dynamic>> upcomingSchedule = {};
      for (int offset = 0; offset < 7; offset++) {
        final targetDate = today.add(Duration(days: offset));
        final key = _dateKey(targetDate);
        final isSameWeek = _isoWeekKey(targetDate) == currentWeekKey;
        final dayRoutines = _resolveRoutinesForDate(
          targetDate,
          state.settings,
          state.planner,
          state.routines,
          state.streak,
          state.continuousBlocks,
          isSameIsoWeek: isSameWeek,
          continuousBlockOffset: offset,
        );
        if (dayRoutines.isEmpty) {
          upcomingSchedule[key] = {
            'name': 'Dia de Descanso',
            'exerciseCount': 0,
            'exercises': const <String>[],
          };
        } else {
          final r = dayRoutines.first;
          upcomingSchedule[key] = {
            'name': r.name,
            'exerciseCount': r.exercises.length,
            'exercises': _exerciseNamesForRoutine(r, state.library),
          };
        }
      }

      final int waterIntakeCurrent = state.diet.waterIntakeMl;
      final int waterIntakeTarget = state.diet.waterGoalMl;

      final Set<int> restDaysSet = <int>{...state.streak.plannedRestDays};
      for (final log in state.history) {
        if (!log.isRestDayLog) continue;
        final dt = DateTime.tryParse(log.date);
        if (dt == null) continue;
        final local = dt.toLocal();
        if (_isoWeekKey(local) == currentWeekKey) {
          restDaysSet.add(local.weekday);
        }
      }
      final List<int> weekdaysRest = restDaysSet.toList()..sort();

      final payload = <String, dynamic>{
        'todayRoutineName': todayRoutineName,
        'todayRoutineExerciseCount': todayRoutineExerciseCount,
        'todayRoutineExercises': todayRoutineExercises,
        'todayRoutineCompleted': isContinuousDoneToday ||
            (todayRoutines.isNotEmpty &&
                completedToday.contains(todayRoutines.first.name)),
        'todayRoutineDate': todayStr,
        'streakWeeks': state.streak.consecutiveWeeks,
        'weeklyGoal': state.streak.weeklyGoal,
        'currentWeekCount': state.streak.currentWeekCount,
        'weekdaysTrained': state.streak.weekdaysTrained,
        'weekdaysRest': weekdaysRest,
        'plannedRestDays': state.streak.plannedRestDays,
        'waterIntakeCurrent': waterIntakeCurrent,
        'waterIntakeTarget': waterIntakeTarget,
        'waterIntakeDate': todayStr,
        'waterUpdatedAtMs': state.diet.waterUpdatedAtMs,
        'clearPendingDelta': false,
        'widgetUpcomingSchedule': json.encode(upcomingSchedule),
      };

      final serialized = json.encode(payload);
      if (!force && serialized == _lastSentWidgetDataJson) return;
      _lastSentWidgetDataJson = serialized;

      await _channel.invokeMethod('updateWidgetData', payload);
    } on PlatformException catch (e) {
      debugPrint("[WatchService] Erro ao sincronizar widgets: $e");
    }
  }

  Future<void> sendPrCelebration(List<String> exerciseNames) async {
    try {
      await _channel.invokeMethod('prCelebration', exerciseNames);
    } on PlatformException catch (e) {
      debugPrint("[WatchService] Erro ao enviar celebração de PR: $e");
    }
  }

  List<int> _computeLast4WeeksCounts(WorkoutStreak streak) {
    final history = _provider?.state?.history ?? const <WorkoutLog>[];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final currentWeekMonday = today.subtract(Duration(days: today.weekday - 1));

    final List<Set<String>> weekDaySets = List.generate(4, (_) => <String>{});
    for (final log in history) {
      if (log.isRestDayLog) continue;
      final dt = DateTime.tryParse(log.date)?.toLocal();
      if (dt == null) continue;
      final d = DateTime(dt.year, dt.month, dt.day);
      final diffDays = d.difference(currentWeekMonday).inDays;
      // 0..6 -> index 3 (current week), -7..-1 -> index 2, -14..-8 -> index 1, -21..-15 -> index 0
      final weekOffset = diffDays >= 0
          ? 0
          : -(((-diffDays - 1) ~/ 7) + 1);
      final idx = 3 + weekOffset;
      if (idx >= 0 && idx < 4) {
        final key = "${d.year}-${d.month}-${d.day}";
        weekDaySets[idx].add(key);
      }
    }

    final counts = weekDaySets.map((s) => s.length).toList();
    if (streak.currentWeekCount > counts[3]) {
      counts[3] = streak.currentWeekCount;
    }
    return counts;
  }

  Future<void> sendStreak(WorkoutStreak streak) async {
    try {
      final payload = Map<String, dynamic>.from(streak.toJson());
      payload['last4WeeksCounts'] = _computeLast4WeeksCounts(streak);
      final restDays = <int>{...streak.plannedRestDays};
      final now = DateTime.now();
      final currentWeekKey = _isoWeekKey(DateTime(now.year, now.month, now.day));
      final history = _provider?.state?.history ?? const <WorkoutLog>[];
      for (final log in history) {
        if (!log.isRestDayLog) continue;
        final dt = DateTime.tryParse(log.date);
        if (dt == null) continue;
        final local = dt.toLocal();
        if (_isoWeekKey(local) == currentWeekKey) {
          restDays.add(local.weekday);
        }
      }
      payload['weekdaysRest'] = restDays.toList()..sort();
      await _channel.invokeMethod('updateStreak', payload);
    } on PlatformException catch (e) {
      debugPrint("[WatchService] Erro ao enviar streak: $e");
    }
  }

  Future<int?> getSharedWaterIntake() async {
    try {
      final int? value =
          await _channel.invokeMethod<int>('getSharedWaterIntake');
      return value;
    } on PlatformException catch (e) {
      debugPrint(
          "[WatchService] Erro ao buscar ingestão de água compartilhada: $e");
      return null;
    }
  }

  Future<Map<String, dynamic>?> getSharedWaterState() async {
    try {
      final Map? res =
          await _channel.invokeMethod<Map>('getSharedWaterState');
      if (res != null) {
        return Map<String, dynamic>.from(res);
      }
      return null;
    } on PlatformException catch (e) {
      debugPrint(
          "[WatchService] Erro ao buscar estado completo de água compartilhada: $e");
      return null;
    }
  }

  Future<Map<String, dynamic>?> getSharedActiveWorkout() async {
    try {
      final Map? res =
          await _channel.invokeMethod<Map>('getSharedActiveWorkout');
      if (res != null) {
        return Map<String, dynamic>.from(res);
      }
      return null;
    } on PlatformException catch (e) {
      debugPrint("[WatchService] Erro ao buscar treino compartilhado: $e");
      return null;
    }
  }

  Future<void> sendWaterData(
    int current,
    int target, {
    int? updatedAtMs,
    bool clearPendingDelta = true,
  }) async {
    try {
      if (_provider != null &&
          (_provider!.isLoading || _provider!.currentUserId.isEmpty)) {
        return;
      }
      final now = DateTime.now();
      final todayStr =
          "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
      _lastSentWidgetDataJson = null;
      await _channel.invokeMethod('updateWidgetData', {
        'waterIntakeCurrent': current,
        'waterIntakeTarget': target,
        'waterIntakeDate': todayStr,
        'waterUpdatedAtMs': updatedAtMs ?? now.millisecondsSinceEpoch,
        'clearPendingDelta': clearPendingDelta,
      });
    } on PlatformException catch (e) {
      debugPrint(
          "[WatchService] Erro ao enviar dados de água para o Watch: $e");
    }
  }
}
