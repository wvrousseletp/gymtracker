import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/profile.dart';
import '../models/exercise.dart';
import '../models/routine.dart';
import '../models/workout_log.dart';
import '../models/medidas.dart';
import '../models/diet.dart';
import '../models/planner_state.dart';
import '../services/watch_service.dart';
import '../services/rest_timer_service.dart';
import '../services/state_persistence_service.dart';
import '../services/firebase_sync_service.dart';
import '../services/health_service.dart';
import '../services/food_service.dart';
import '../services/analytics_service.dart';
import '../utils/food_presets_data.dart';
import '../utils/default_exercises_data.dart';
export '../utils/date_utils.dart';
import 'profile_provider.dart';
import 'workout_provider.dart';
import 'diet_provider.dart';

class TrackerProvider extends ChangeNotifier with WidgetsBindingObserver {
  final StatePersistenceService _persistence = StatePersistenceService();
  final FirebaseSyncService _firebaseSync = FirebaseSyncService();

  ProfileProvider? _profileProvider;
  WorkoutProvider? _workoutProvider;
  WorkoutProvider? get workoutProvider => _workoutProvider;
  DietProvider? _dietProvider;

  bool _isLoading = true;

  int _todaySteps = 0;
  int _todayBurnedCalories = 0;
  int _currentHeartRate = 0;
  bool _healthAuthorized = false;

  Timer? _saveDebounceTimer;
  Timer? _dailyResetTimer;
  String _lastCheckedDay = '';

  // Merge campo-a-campo no sync: timestamps por campo de planejamento e
  // snapshot do último estado salvo para detectar quais campos mudaram.
  static const List<String> _mergeablePlanningFields = [
    'planner',
    'continuousBlocks',
    'weekTemplates',
    'routineCategories',
    'diet',
  ];
  final Map<String, String> _fieldUpdatedAt = {};
  Map<String, String>? _lastMergeableSnapshot;

  String _encodeMergeableField(String field) {
    final wp = _workoutProvider;
    if (wp == null) return '';
    switch (field) {
      case 'planner':
        return json.encode(wp.planner);
      case 'continuousBlocks':
        return json.encode(
            wp.continuousBlocks.map((b) => b.toJson()).toList());
      case 'weekTemplates':
        return json.encode(
            wp.weekTemplates.map((k, v) => MapEntry(k, v.toJson())));
      case 'routineCategories':
        return json.encode(wp.routineCategories);
      case 'diet':
        final dp = _dietProvider;
        if (dp == null) return '';
        return json.encode(dp.diet.toJson());
    }
    return '';
  }

  Map<String, String> _snapshotMergeableFields() => {
        for (final f in _mergeablePlanningFields) f: _encodeMergeableField(f),
      };

  void _stampChangedMergeableFields() {
    if (_workoutProvider == null) return;
    final snapshot = _snapshotMergeableFields();
    final baseline = _lastMergeableSnapshot;
    if (baseline == null) {
      _lastMergeableSnapshot = snapshot;
      return;
    }
    final now = DateTime.now().toUtc().toIso8601String();
    for (final f in _mergeablePlanningFields) {
      if (snapshot[f] != baseline[f]) {
        _fieldUpdatedAt[f] = now;
      }
    }
    _lastMergeableSnapshot = snapshot;
  }

  int get todaySteps => _todaySteps;
  int get todayBurnedCalories => _todayBurnedCalories;
  int get currentHeartRate => _currentHeartRate;
  bool get healthAuthorized => _healthAuthorized;

  bool get isLoading => _isLoading;
  List<ActiveWorkoutState> get postponedWorkouts =>
      _workoutProvider?.postponedWorkouts ?? [];
  Set<int> get currentWeekRestDays =>
      _workoutProvider?.currentWeekRestDays ?? const {};

  // Facade delegations
  List<Profile> get profiles => _profileProvider?.profiles ?? [];
  String get currentUserId => _profileProvider?.currentUserId ?? '';
  Profile get currentProfile =>
      _profileProvider?.currentProfile ??
      Profile(
        id: currentUserId,
        name: 'Usuário',
        avatar: '🏋️',
        colorAccent: 'Branco',
      );

  PlannerState? get state {
    if (_profileProvider == null ||
        _workoutProvider == null ||
        _dietProvider == null) return null;
    return PlannerState(
      library: _workoutProvider!.library,
      routines: _workoutProvider!.routines,
      routineCategories: _workoutProvider!.routineCategories,
      planner: _workoutProvider!.planner,
      continuousBlocks: _workoutProvider!.continuousBlocks,
      weekTemplates: _workoutProvider!.weekTemplates,
      history: _workoutProvider!.history,
      prs: _workoutProvider!.prs,
      exerciseNotes: _workoutProvider!.exerciseNotes,
      medidas: _workoutProvider!.medidas,
      settings: _workoutProvider!.settings,
      activeWorkout: _workoutProvider!.activeWorkout,
      postponedWorkouts: _workoutProvider!.postponedWorkouts,
      diet: _dietProvider!.diet,
      dietHistory: _dietProvider!.dietHistory,
      streak: _workoutProvider!.streak,
      deletedHealthWorkoutIds: _workoutProvider!.deletedHealthWorkoutIds,
      unlockedBadgeIds: _workoutProvider!.unlockedBadgeIds,
      fieldUpdatedAt: Map<String, String>.from(_fieldUpdatedAt),
    );
  }

  TrackerProvider() {
    // Don't init WatchService here - wait for update() to be called
  }

  bool _initialized = false;

  void update(
      ProfileProvider profile, WorkoutProvider workout, DietProvider diet) {
    _profileProvider = profile;
    _workoutProvider = workout;
    _dietProvider = diet;

    // Set callback to save state whenever sub-providers update with debouncing
    _workoutProvider?.onStateChanged = () => _debouncedSaveState();
    _dietProvider?.onStateChanged = () => _debouncedSaveState();

    // Set callback to sync water data to watch/widgets when water intake changes
    _dietProvider?.onWaterChanged =
        (int waterIntake, int updatedAtMs, {bool clearPendingDelta = true}) {
      if (_isLoading || currentUserId.isEmpty) return;
      WatchService.instance.sendWaterData(
        waterIntake,
        _dietProvider!.diet.waterGoalMl,
        updatedAtMs: updatedAtMs,
        clearPendingDelta: clearPendingDelta,
      );
    };

    // Init WatchService after providers are set up (only once)
    if (!_initialized) {
      _initialized = true;
      _init();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _firebaseSync.dispose();
    _dailyResetTimer?.cancel();
    _saveDebounceTimer?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    WidgetsBinding.instance.addObserver(this);
    WatchService.instance.init(this);
    _startDailyResetTimer();
  }

  void _startDailyResetTimer() {
    _dailyResetTimer?.cancel();
    _dailyResetTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _checkDayChange();
    });
  }

  void _checkDayChange() {
    final now = DateTime.now();
    final todayStr =
        "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

    if (_lastCheckedDay != todayStr) {
      _lastCheckedDay = todayStr;
      checkAndResetDailyDiet();
      checkAndResetPostponedWorkouts();
      _workoutProvider?.refreshStreak();
      _workoutProvider?.advancePendingContinuousBlockOnNewDay();
      WatchService.instance.syncWidgetData(force: true);
      debugPrint(
          '[TrackerProvider] Day changed to $todayStr, reset daily data');
    }
  }

  Future<void> _testFirebaseConnection(String uid) async {
    try {
      debugPrint('[FirebaseConnection] Testing Firebase connection...');
      debugPrint('[FirebaseConnection] Project ID: vicente-losmooscles');
      debugPrint('[FirebaseConnection] User ID: $uid');

      // Test Firestore connection by attempting to read user document
      final firestore = FirebaseFirestore.instance;
      final testDoc = await firestore.collection('users').doc(uid).get();

      debugPrint(
          '[FirebaseConnection] Firestore connection test: ${testDoc.exists ? "SUCCESS - Document exists" : "SUCCESS - Document does not exist (new user)"}');
      debugPrint(
          '[FirebaseConnection] Firebase is properly configured and connected!');
    } catch (e) {
      debugPrint('[FirebaseConnection] ERROR - Firebase connection failed: $e');
      debugPrint(
          '[FirebaseConnection] This indicates a configuration or network issue');
    }
  }

  Future<void> initializeUser(String uid) async {
    if (_profileProvider == null ||
        _workoutProvider == null ||
        _dietProvider == null) {
      debugPrint(
          '[TrackerProvider] Sub-providers not initialized yet, deferring user initialization');
      return;
    }

    _isLoading = true;
    notifyListeners();

    // Test Firebase connection
    await _testFirebaseConnection(uid);

    _profileProvider!.setCurrentUserId(uid);
    _workoutProvider!.historyLoaded = false;
    unawaited(AnalyticsService.logLogin(uid));

    final profileRaw = await _persistence.loadProfileJson(uid);
    if (profileRaw != null) {
      try {
        _profileProvider!.setProfiles([_persistence.decodeProfile(profileRaw)]);
      } catch (e) {
        _profileProvider!.setProfiles([_defaultProfile(uid)]);
      }
    } else {
      final cloudProfile = await checkProfileExistsInCloud(uid);
      if (cloudProfile != null) {
        try {
          _profileProvider!.setProfiles([Profile.fromJson(cloudProfile)]);
          await _profileProvider!.saveProfilesConfig();
        } catch (_) {
          _profileProvider!.setProfiles([_defaultProfile(uid)]);
        }
      } else {
        _profileProvider!.setProfiles([_defaultProfile(uid)]);
      }
    }

    await loadCurrentState();

    // Initialize last checked day to today
    final now = DateTime.now();
    _lastCheckedDay =
        "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

    checkAndResetDailyDiet();
    checkAndResetPostponedWorkouts();
    _workoutProvider?.advancePendingContinuousBlockOnNewDay();
    await syncWaterFromWidget(pushAfterReconcile: false);
    await syncActiveWorkoutFromWidget();
    await syncHealthMetrics();
    // Auto import recent Apple Health workouts on startup
    await syncAppleWorkouts();

    // Drenar operações offline pendentes após reconexão
    unawaited(_firebaseSync.drainQueue(uid));

    // Migração de estado legado do "vicente" local para o UID do Google
    final compiledState = state;
    if (compiledState == null || compiledState.history.isEmpty) {
      final oldStateRaw = await _persistence.loadLegacyVicenteStateJson();
      if (oldStateRaw != null) {
        try {
          final oldState = _persistence.decodeState(oldStateRaw);
          if (oldState.history.isNotEmpty || oldState.routines.isNotEmpty) {
            _applyStateToSubproviders(oldState);
            await saveState(immediateSync: true);
            debugPrint(
                '[Migration] Dados locais de "vicente" migrados para o Google UID: $uid');
          }
        } catch (e) {
          debugPrint('[Migration] Erro ao migrar dados locais antigos: $e');
        }
      }
    }

    if (_workoutProvider!.activeWorkout == null) {
      RestTimerService.instance.clear();
      WatchService.instance.sendActiveWorkoutCleared();
    }

    // Seed foods in background to avoid blocking startup
    unawaited(_checkAndSeedFoods());

    _isLoading = false;
    final loadedState = state;
    if (loadedState != null) {
      WatchService.instance.sendTodayRoutines(
        loadedState.settings,
        loadedState.planner,
        loadedState.routines,
        loadedState.streak,
        loadedState.continuousBlocks,
      );
      WatchService.instance.sendLibrary(loadedState.library);
      WatchService.instance.sendPlanner(loadedState.planner);
      if (loadedState.activeWorkout != null) {
        WatchService.instance.sendActiveWorkout(loadedState.activeWorkout!);
      }
      await WatchService.instance.sendWaterData(
        loadedState.diet.waterIntakeMl,
        loadedState.diet.waterGoalMl,
        updatedAtMs: loadedState.diet.waterUpdatedAtMs > 0
            ? loadedState.diet.waterUpdatedAtMs
            : DateTime.now().millisecondsSinceEpoch,
        clearPendingDelta: true,
      );
      await WatchService.instance.syncWidgetData(force: true);
    }
    notifyListeners();
  }

  Future<void> _checkAndSeedFoods() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isSeeded = prefs.getBool('food_db_seeded_v4') ?? false;
      if (!isSeeded) {
        final foodService = FoodService.instance;
        bool allSucceeded = true;
        for (final food in presetFoods100) {
          final success = await foodService.addFood(food);
          if (!success) {
            allSucceeded = false;
          }
        }
        if (allSucceeded && presetFoods100.isNotEmpty) {
          await prefs.setBool('food_db_seeded_v4', true);
          debugPrint("[Seeding] 500 alimentos iniciais semeados com sucesso.");
        }
      }
    } catch (e) {
      debugPrint("[Seeding] Erro ao semear alimentos: $e");
    }
  }

  Profile _defaultProfile(String uid) => Profile(
        id: uid,
        name: FirebaseAuth.instance.currentUser?.displayName ?? 'Usuário',
        avatar: '🏋️',
        colorAccent: 'Branco',
      );

  Future<void> logout() async {
    _isLoading = true;
    notifyListeners();

    _profileProvider!.setProfiles([]);
    _profileProvider!.setCurrentUserId('');

    // Clear sub-providers
    _workoutProvider!.library = [];
    _workoutProvider!.routines = [];
    _workoutProvider!.planner = {};
    _workoutProvider!.history = [];
    _workoutProvider!.prs = {};
    _workoutProvider!.exerciseNotes = {};
    _workoutProvider!.medidas = [];
    _workoutProvider!.activeWorkout = null;
    _workoutProvider!.historyLoaded = false;
    _workoutProvider!.unlockedBadgeIds = [];

    _dietProvider!.diet = DietState(
      caloriesGoal: 2000,
      proteinGoal: 150.0,
      carbsGoal: 200.0,
      fatGoal: 70.0,
      waterGoalMl: 2000,
      meals: [],
      waterIntakeMl: 0,
      fasting: FastingState(history: []),
      abstinence: [],
    );
    _dietProvider!.dietHistory = {};

    // Limpar fila de sync offline do usuário
    final uid = currentUserId;
    if (uid.isNotEmpty) {
      unawaited(_firebaseSync.clearQueueFor(uid));
    }

    await FirebaseAuth.instance.signOut();

    _isLoading = false;
    notifyListeners();
  }

  Future<void> createCloudProfile(
      String uid, String name, String avatar, String color) async {
    final newProfile = Profile(
      id: uid,
      name: name,
      avatar: avatar,
      colorAccent: color,
    );
    _profileProvider!.setProfiles([newProfile]);
    _profileProvider!.setCurrentUserId(uid);
    await _profileProvider!.saveProfilesConfig();

    final defState = _getDefaultState();
    _applyStateToSubproviders(defState);
    await saveState(immediateSync: true);
  }

  void _applyStateToSubproviders(PlannerState state) {
    _workoutProvider!.library = state.library;
    _workoutProvider!.routines = state.routines;
    _workoutProvider!.routineCategories =
        List<String>.from(state.routineCategories);
    _workoutProvider!.planner = state.planner;
    _workoutProvider!.continuousBlocks = state.continuousBlocks;
    _workoutProvider!.weekTemplates = state.weekTemplates;
    _workoutProvider!.history = state.history;
    _workoutProvider!.prs = state.prs;
    _workoutProvider!.exerciseNotes = state.exerciseNotes;
    _workoutProvider!.medidas = state.medidas;
    _workoutProvider!.settings = state.settings;
    _workoutProvider!.activeWorkout = state.activeWorkout;
    _workoutProvider!.postponedWorkouts =
        List<ActiveWorkoutState>.from(state.postponedWorkouts);
    _workoutProvider!.deletedHealthWorkoutIds =
        List<String>.from(state.deletedHealthWorkoutIds);
    _workoutProvider!.unlockedBadgeIds =
        List<String>.from(state.unlockedBadgeIds);
    _workoutProvider!.streak = state.streak;

    _dietProvider!.diet = state.diet;
    _dietProvider!.dietHistory = state.dietHistory;

    _workoutProvider!.refreshStreak();

    // Restaura timestamps de merge e snapshot para não marcar como
    // "editado localmente" campos que vieram do remoto.
    _fieldUpdatedAt
      ..clear()
      ..addAll(state.fieldUpdatedAt);
    _lastMergeableSnapshot = _snapshotMergeableFields();
  }

  Future<void> loadCurrentState() async {
    final stateRaw = await _persistence.loadStateJson(currentUserId);
    var forceDownload = false;
    PlannerState currentState;

    if (stateRaw != null) {
      try {
        currentState = _persistence.decodeState(stateRaw);
      } catch (e) {
        currentState = _getDefaultState();
        forceDownload = true;
      }
    } else {
      currentState = _getDefaultState();
      forceDownload = true;
    }

    _applyStateToSubproviders(currentState);

    await _workoutProvider!.loadWorkoutHistory();
    // Re-compor após histórico carregado
    final completeState = state!;
    await _syncWithFirebase(completeState, forceDownload: forceDownload);
    _workoutProvider!.refreshStreak();
    _workoutProvider!.evaluateRetroactiveBadges();

    _workoutProvider!.checkAndPopulateDefaultLibrary();

    // Push workout reminder schedule to native side on launch
    final s = _workoutProvider!.settings;
    WatchService.instance.sendWorkoutReminder(
        s.workoutReminderEnabled, s.workoutReminderHour, s.workoutReminderMinute);
  }

  Future<void> saveState({bool immediateSync = false}) async {
    _stampChangedMergeableFields();
    final compiledState = state;
    if (compiledState == null || currentUserId.isEmpty) return;

    await _persistence.saveMainState(
      currentUserId,
      compiledState,
    );

    await _persistence.saveWorkoutsHistoryJson(
      currentUserId,
      json.encode(compiledState.history.map((h) => h.toJson()).toList()),
    );

    WatchService.instance.sendRoutines(compiledState.routines);
    WatchService.instance.sendLibrary(compiledState.library);
    WatchService.instance.sendPlanner(compiledState.planner);
    if (compiledState.activeWorkout != null) {
      WatchService.instance.sendActiveWorkout(compiledState.activeWorkout!);
    } else {
      WatchService.instance.sendActiveWorkoutCleared();
    }
    WatchService.instance.syncWidgetData();

    if (immediateSync) {
      await _firebaseSync.flushSync(
        userId: currentUserId,
        state: compiledState,
        profile: currentProfile,
      );
    } else {
      _firebaseSync.scheduleSync(
        userId: currentUserId,
        state: compiledState,
        profile: currentProfile,
      );
    }
    notifyListeners();
  }

  void _debouncedSaveState() {
    _saveDebounceTimer?.cancel();
    _saveDebounceTimer = Timer(const Duration(milliseconds: 500), () {
      saveState();
    });
  }

  Future<Map<String, dynamic>?> checkProfileExistsInCloud(String profileId) {
    return _firebaseSync.fetchCloudProfile(profileId);
  }

  Future<void> forceCloudSync() async {
    final s = state;
    if (s != null) {
      await _syncWithFirebase(s, forceDownload: true);
    }
  }

  Future<void> _syncWithFirebase(PlannerState localState,
      {required bool forceDownload}) async {
    if (currentUserId.isEmpty) return;

    final result = await _firebaseSync.sync(
      userId: currentUserId,
      localState: localState,
      profile: currentProfile,
      forceDownload: forceDownload,
      onRemoteApplied: _applyRemoteState,
    );

    if (result != null && result != localState) {
      notifyListeners();
    }
  }

  Future<void> _applyRemoteState(
      PlannerState remoteState, Profile? remoteProfile) async {
    _applyStateToSubproviders(remoteState);
    _workoutProvider!.checkAndPopulateDefaultLibrary();
    await _persistence.saveMainState(
      currentUserId,
      remoteState,
    );
    // Persist workout logs history separately to disk so that local cache matches merged cloud data
    await _persistence.saveWorkoutsHistoryJson(
      currentUserId,
      json.encode(remoteState.history.map((h) => h.toJson()).toList()),
    );

    if (remoteProfile != null) {
      final idx = profiles.indexWhere((p) => p.id == remoteProfile.id);
      if (idx != -1) {
        _profileProvider!.profiles[idx] = remoteProfile;
        await _profileProvider!.saveProfilesConfig();
      }
    }
    notifyListeners();
  }

  // --- COMPATIBILITY DELEGATIONS ---
  void startWorkout(Routine routine, WorkoutRecovery recovery, bool isWarmup) {
    if (_workoutProvider == null) return;
    _workoutProvider!.startWorkout(routine, recovery, isWarmup);
  }

  void startSingleExercise(LibraryExercise exercise) {
    if (_workoutProvider == null) return;
    _workoutProvider!.startSingleExercise(exercise);
  }

  void completeSet(int exIndex, int setIndex, bool isDone,
      {double? distance,
      int? duration,
      bool isFailure = false,
      int? failureRep}) {
    if (_workoutProvider == null) return;
    _workoutProvider!.completeSet(exIndex, setIndex, isDone,
        distance: distance,
        duration: duration,
        isFailure: isFailure,
        failureRep: failureRep);
  }

  void startRestTimer(
      int seconds, String nextExName, int nextSetNum, bool isPrep) {
    if (_workoutProvider == null) return;
    _workoutProvider!.startRestTimer(seconds, nextExName, nextSetNum, isPrep);
  }

  void clearRestTimer() {
    if (_workoutProvider == null) return;
    _workoutProvider!.clearRestTimer();
  }

  void adjustRestTimer(int seconds) {
    if (_workoutProvider == null) return;
    _workoutProvider!.adjustRestTimer(seconds);
  }

  void updateExerciseWeightReps(int exIndex, double weight, int reps) {
    if (_workoutProvider == null) return;
    _workoutProvider!.updateExerciseWeightReps(exIndex, weight, reps);
  }

  void updateExerciseNote(String exerciseId, String note) {
    _workoutProvider?.updateExerciseNote(exerciseId, note);
    _debouncedSaveState();
  }


  void updateExerciseSetType(int exIdx, int setIdx, String type) {
    _workoutProvider?.updateExerciseSetType(exIdx, setIdx, type);
  }

  void addWarmupSet(int exIdx) {
    _workoutProvider?.addWarmupSet(exIdx);
  }

  double? getProgressionSuggestion(ActiveExercise ex) {
    return _workoutProvider?.getProgressionSuggestion(ex);
  }

  void swapActiveExercise(int exIdx, LibraryExercise replacement) {
    _workoutProvider?.swapActiveExercise(exIdx, replacement);
  }

  void updateExerciseRir(int exIdx, int setIdx, int? rir) {
    _workoutProvider?.updateExerciseRir(exIdx, setIdx, rir);
  }

  void updateExerciseSetWeightReps(
      int exIndex, int setIdx, double weight, int reps) {
    if (_workoutProvider == null) return;
    _workoutProvider!
        .updateExerciseSetWeightReps(exIndex, setIdx, weight, reps);
  }

  void updateExerciseRpe(int exIndex, int rpe) {
    if (_workoutProvider == null) return;
    _workoutProvider!.updateExerciseRpe(exIndex, rpe);
  }

  void updateWorkoutTimer(int seconds, {bool isWarmupTimer = false}) {
    if (_workoutProvider == null) return;
    _workoutProvider!.updateWorkoutTimer(seconds, isWarmupTimer: isWarmupTimer);
  }

  void setCurrentExerciseIndex(int index) {
    if (_workoutProvider == null) return;
    _workoutProvider!.setCurrentExerciseIndex(index);
  }

  void pauseWorkout(bool isPaused) {
    if (_workoutProvider == null) return;
    _workoutProvider!.pauseWorkout(isPaused);
  }

  void applyActiveWorkoutFromWatch(Map<String, dynamic> watchData) {
    if (_workoutProvider == null) return;
    _workoutProvider!.applyActiveWorkoutFromWatch(watchData);
  }

  void discardActiveWorkout() {
    if (_workoutProvider == null) return;
    _workoutProvider!.discardActiveWorkout();
  }

  void postponeActiveWorkout() {
    if (_workoutProvider == null) return;
    _workoutProvider!.postponeActiveWorkout();
  }

  void resumePostponedWorkout(int index) {
    if (_workoutProvider == null) return;
    _workoutProvider!.resumePostponedWorkout(index);
  }

  void discardPostponedWorkout(int index) {
    if (_workoutProvider == null) return;
    _workoutProvider!.discardPostponedWorkout(index);
  }

  void updateHealthMetrics(int heartRate, int activeCalories) {
    if (_workoutProvider == null) return;
    _workoutProvider!.updateHealthMetrics(heartRate, activeCalories);
  }

  List<String> finishWorkout(int duration, int rpeValue, String notes) {
    if (_workoutProvider == null) return const [];
    return _workoutProvider!.finishWorkout(duration, rpeValue, notes);
  }

  void addManualWorkoutLog(WorkoutLog log) {
    if (_workoutProvider == null) return;
    _workoutProvider!.addManualWorkoutLog(log);
  }

  void addOfflineWatchWorkout(Map<String, dynamic> workoutData, String workoutId) {
    if (_workoutProvider == null) return;
    _workoutProvider!.addOfflineWatchWorkout(workoutData, workoutId);
  }

  Future<List<WorkoutLog>> loadWorkoutHistory() {
    if (_workoutProvider == null) return Future.value([]);
    return _workoutProvider!.loadWorkoutHistory();
  }

  void deleteWorkoutLog(String id) {
    if (_workoutProvider == null) return;
    _workoutProvider!.deleteWorkoutLog(id);
  }

  void shiftPlannerForwardWithoutLog() {
    if (_workoutProvider == null) return;
    _workoutProvider!.shiftPlannerForwardWithoutLog();
  }

  void shiftPlannerBackwardWithoutLog() {
    if (_workoutProvider == null) return;
    _workoutProvider!.shiftPlannerBackwardWithoutLog();
  }

  
  List<String> get flatContinuousList => _workoutProvider?.flatContinuousList ?? [];

  void addContinuousBlock({String? name}) {
    _workoutProvider?.addContinuousBlock(name: name);
  }

  void renameContinuousBlock(String blockId, String newName) {
    _workoutProvider?.renameContinuousBlock(blockId, newName);
  }

  void removeContinuousBlock(String blockId) {
    _workoutProvider?.removeContinuousBlock(blockId);
  }

  void reorderContinuousBlocks(int oldIndex, int newIndex) {
    _workoutProvider?.reorderContinuousBlocks(oldIndex, newIndex);
  }

  void addRoutineToContinuousBlock(String blockId, String routineId) {
    _workoutProvider?.addRoutineToContinuousBlock(blockId, routineId);
    notifyListeners();
  }

  void updateRoutineInContinuousBlock(String blockId, int index, String newValue) {
    _workoutProvider?.updateRoutineInContinuousBlock(blockId, index, newValue);
    notifyListeners();
  }

  void removeRoutineFromContinuousBlock(String blockId, int index) {
    _workoutProvider?.removeRoutineFromContinuousBlock(blockId, index);
    notifyListeners();
  }

  void reorderRoutinesInContinuousBlock(String blockId, int oldIndex, int newIndex) {
    _workoutProvider?.reorderRoutinesInContinuousBlock(blockId, oldIndex, newIndex);
    notifyListeners();
  }

  void addPlannerItem(String day) {
    if (_workoutProvider == null) return;
    _workoutProvider!.addPlannerItem(day);
    notifyListeners();
  }

  void updatePlannerItem(String day, int index, String value) {
    if (_workoutProvider == null) return;
    _workoutProvider!.updatePlannerItem(day, index, value);
    notifyListeners();
  }

  void reorderPlannerItem(String day, int index, bool moveUp) {
    if (_workoutProvider == null) return;
    _workoutProvider!.reorderPlannerItem(day, index, moveUp);
    notifyListeners();
  }

  void movePlannerItem(String day, int oldIndex, int newIndex) {
    _workoutProvider?.movePlannerItem(day, oldIndex, newIndex);
    notifyListeners();
  }

  void removePlannerItem(String day, int index) {
    if (_workoutProvider == null) return;
    _workoutProvider!.removePlannerItem(day, index);
    notifyListeners();
  }

  void copyPlannerDay(String fromDay, String toDay) {
    if (_workoutProvider == null) return;
    _workoutProvider!.copyPlannerDay(fromDay, toDay);
    notifyListeners();
  }

  void saveCurrentWeekAsTemplate(String name) {
    _workoutProvider?.saveCurrentWeekAsTemplate(name);
  }

  void renameWeekTemplate(String id, String name) {
    _workoutProvider?.renameWeekTemplate(id, name);
  }

  void applyWeekTemplate(String id) {
    _workoutProvider?.applyWeekTemplate(id);
  }

  void deleteWeekTemplate(String id) {
    _workoutProvider?.deleteWeekTemplate(id);
  }

  void importFromFixedDay(String sourceDay, String targetKey) {
    if (_workoutProvider == null) return;
    _workoutProvider!.importFromFixedDay(sourceDay, targetKey);
    notifyListeners();
  }

  void importAllFixedDays(String targetKey) {
    if (_workoutProvider == null) return;
    _workoutProvider!.importAllFixedDays(targetKey);
    notifyListeners();
  }

  PersonalRecord? getPersonalRecordForExercise(ActiveExercise ex) =>
      _workoutProvider?.getPersonalRecordForExercise(ex);

  void deletePersonalRecord(String exerciseId) {
    if (_workoutProvider == null) return;
    _workoutProvider!.deletePersonalRecord(exerciseId);
  }

  void addLibraryExercise(String name, String muscle, String measurementType,
      String? notes, String? executionType,
      {bool isStationary = false, bool isUnilateral = false}) {
    if (_workoutProvider == null) return;
    _workoutProvider!.addLibraryExercise(
        name, muscle, measurementType, notes, executionType,
        isStationary: isStationary, isUnilateral: isUnilateral);
  }

  void updateLibraryExercise(String id, String name, String muscle,
      String measurementType, String? notes, String? executionType,
      {bool isStationary = false, bool isUnilateral = false}) {
    if (_workoutProvider == null) return;
    _workoutProvider!.updateLibraryExercise(
        id, name, muscle, measurementType, notes, executionType,
        isStationary: isStationary, isUnilateral: isUnilateral);
  }

  void deleteLibraryExercise(String id) {
    if (_workoutProvider == null) return;
    _workoutProvider!.deleteLibraryExercise(id);
  }

  void addRoutine(
      String name, int defaultRest, List<RoutineExercise> exercises,
      {RoutineExecutionType executionType = RoutineExecutionType.standard,
      int circuitCycles = 3}) {
    if (_workoutProvider == null) return;
    _workoutProvider!.addRoutine(name, defaultRest, exercises,
        executionType: executionType, circuitCycles: circuitCycles);
  }

  void updateRoutine(Routine r) {
    if (_workoutProvider == null) return;
    _workoutProvider!.updateRoutine(r);
  }

  void deleteRoutine(String id) {
    if (_workoutProvider == null) return;
    _workoutProvider!.deleteRoutine(id);
  }

  void addMeasurement(BodyMeasurement record) {
    if (_workoutProvider == null) return;
    _workoutProvider!.addMeasurement(record);
    notifyListeners();
  }

  void deleteMeasurement(String id) {
    if (_workoutProvider == null) return;
    _workoutProvider!.deleteMeasurement(id);
    notifyListeners();
  }

  void updateMeasurement(BodyMeasurement record) {
    if (_workoutProvider == null) return;
    _workoutProvider!.updateMeasurement(record);
    notifyListeners();
  }

  void updateSettings(bool sound, bool vibration, int prepSeconds) {
    if (_workoutProvider == null) return;
    _workoutProvider!.updateSettings(sound, vibration, prepSeconds);
    notifyListeners();
  }

  void updateThemeMode(String mode) {
    if (_workoutProvider == null) return;
    _workoutProvider!.updateThemeMode(mode);
    notifyListeners();
  }

  void setOrganizationMode(OrganizationMode mode) {
    if (_workoutProvider == null) return;
    _workoutProvider!.setOrganizationMode(mode);
    notifyListeners();
  }

  void setContinuousListIndex(int index) {
    _workoutProvider?.setContinuousListIndex(index);
    notifyListeners();
  }

  bool get isContinuousRestToday =>
      _workoutProvider?.isContinuousRestToday ?? false;

  void setContinuousListRestToday(bool isRest) {
    _workoutProvider?.setContinuousListRestToday(isRest);
    notifyListeners();
  }

  void updateWorkoutReminder(bool enabled, int hour, int minute) {
    _workoutProvider?.updateWorkoutReminder(enabled, hour, minute);
  }

  void updateWaterIntake(int quantityMl) {
    if (_dietProvider == null) return;
    _dietProvider!.updateWaterIntake(quantityMl);
  }

  void addMeal(String name, int cals, double prot, double carbs, double fat,
      String time,
      {String? category}) {
    if (_dietProvider == null) return;
    _dietProvider!
        .addMeal(name, cals, prot, carbs, fat, time, category: category);
  }

  void updateMeal(
    String mealId, {
    required String name,
    required int calories,
    required double protein,
    required double carbs,
    required double fat,
    required String time,
    String? category,
  }) {
    _dietProvider?.updateMeal(
      mealId,
      name: name,
      calories: calories,
      protein: protein,
      carbs: carbs,
      fat: fat,
      time: time,
      category: category,
    );
  }

  int copyPreviousDayMeals() {
    return _dietProvider?.copyPreviousDayMeals() ?? 0;
  }

  void deleteMeal(String mealId) {
    if (_dietProvider == null) return;
    _dietProvider!.deleteMeal(mealId);
  }

  void updateDietGoals(int cals, double prot, double carbs, double fat) {
    if (_dietProvider == null) return;
    _dietProvider!.updateDietGoals(cals, prot, carbs, fat);
  }

  void startFasting(double hours) {
    if (_dietProvider == null) return;
    _dietProvider!.startFasting(hours);
  }

  void endFasting() {
    if (_dietProvider == null) return;
    _dietProvider!.endFasting();
  }

  void updateWaterGoal(int goalMl) {
    if (_dietProvider == null) return;
    _dietProvider!.updateWaterGoal(goalMl);
  }

  void addAbstinence(String title, [String? notes]) {
    if (_dietProvider == null) return;
    _dietProvider!.addAbstinence(title, notes);
  }

  void resetAbstinence(String id) {
    if (_dietProvider == null) return;
    _dietProvider!.resetAbstinence(id);
  }

  void deleteAbstinence(String id) {
    if (_dietProvider == null) return;
    _dietProvider!.deleteAbstinence(id);
  }

  void checkAndResetDailyDiet() {
    if (_dietProvider == null) return;
    final previousDate = _dietProvider!.diet.lastDietDate;
    _dietProvider!.checkAndResetDailyDiet();
    if (_dietProvider!.diet.lastDietDate != previousDate &&
        !_isLoading &&
        currentUserId.isNotEmpty) {
      WatchService.instance.sendWaterData(
        _dietProvider!.diet.waterIntakeMl,
        _dietProvider!.diet.waterGoalMl,
        updatedAtMs: _dietProvider!.diet.waterUpdatedAtMs,
        clearPendingDelta: true,
      );
      WatchService.instance.syncWidgetData(force: true);
    }
  }

  void checkAndResetPostponedWorkouts() {
    if (_workoutProvider == null) return;
    if (_workoutProvider!.postponedWorkouts.isEmpty) return;

    final now = DateTime.now();
    final todayStr =
        "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

    // Remove any postponed workouts that were created on a previous day
    final beforeCount = _workoutProvider!.postponedWorkouts.length;
    _workoutProvider!.postponedWorkouts.removeWhere((workout) {
      try {
        final workoutDate =
            DateTime.fromMillisecondsSinceEpoch(workout.startTime).toLocal();
        final workoutDateStr =
            "${workoutDate.year}-${workoutDate.month.toString().padLeft(2, '0')}-${workoutDate.day.toString().padLeft(2, '0')}";
        return workoutDateStr != todayStr;
      } catch (_) {
        return true; // Remove if date can't be parsed
      }
    });

    if (_workoutProvider!.postponedWorkouts.length != beforeCount) {
      debugPrint(
          '[TrackerProvider] Limpou ${beforeCount - _workoutProvider!.postponedWorkouts.length} treino(s) adiado(s) de dias anteriores');
      saveState();
    }
  }

  Future<void> updateProfile(
      String id, String name, String avatar, String color) {
    if (_profileProvider == null) return Future.value();
    return _profileProvider!.updateProfile(id, name, avatar, color);
  }

  // --- INITIALIZERS FOR DEFAULT STATE ---
  PlannerState _getDefaultState() {
    return PlannerState(
      library: List.from(defaultLibraryExercises),
      routines: [],
      planner: {
        "seg": [],
        "ter": [],
        "qua": [],
        "qui": [],
        "sex": [],
        "sab": [],
        "dom": []
      },
      continuousBlocks: [],
      history: [],
      prs: {},
      exerciseNotes: {},
      medidas: [],
      settings: SettingsState(sound: true, vibration: true, prepSeconds: 5),
      diet: DietState(
        caloriesGoal: 2000,
        proteinGoal: 150.0,
        carbsGoal: 200.0,
        fatGoal: 70.0,
        waterGoalMl: 2000,
        meals: [],
        waterIntakeMl: 0,
        fasting: FastingState(history: []),
        abstinence: [],
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_handleAppResumed());
    } else if (state == AppLifecycleState.paused) {
      persistActiveWorkoutState();
      unawaited(_flushPendingSaveOnPause());
    }
  }

  Future<void> _flushPendingSaveOnPause() async {
    if (_isLoading || currentUserId.isEmpty) return;
    try {
      if (_saveDebounceTimer?.isActive == true) {
        _saveDebounceTimer?.cancel();
        await saveState(immediateSync: true);
      } else {
        await _firebaseSync.flushPendingSync();
      }
    } catch (e) {
      debugPrint('[TrackerProvider] Erro ao salvar estado ao pausar app: $e');
    }
  }

  Future<void> _handleAppResumed() async {
    if (_isLoading || currentUserId.isEmpty) return;
    checkAndResetDailyDiet();
    checkAndResetPostponedWorkouts();
    _workoutProvider?.refreshStreak();
    _workoutProvider?.advancePendingContinuousBlockOnNewDay();
    await syncWaterFromWidget(pushAfterReconcile: true);
    await syncActiveWorkoutFromWidget();
    await syncHealthMetrics();
    recalculateWorkoutElapsedTime();
    await WatchService.instance.syncWidgetData(force: true);
  }

  void persistActiveWorkoutState() {
    // Save current workout state to SharedPreferences for background recovery
    final active = _workoutProvider?.activeWorkout;
    if (active != null) {
      _persistence.saveActiveWorkoutState(active);
      debugPrint(
          '[TrackerProvider] Persisted active workout state for background recovery');
    }
  }

  void recalculateWorkoutElapsedTime() {
    // Recalculate elapsed time when returning from background
    final active = _workoutProvider?.activeWorkout;
    if (active != null && !active.paused) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final startTime = active.startTime;
      final newElapsed = ((now - startTime) / 1000).round();

      if (newElapsed != active.elapsedSeconds) {
        _workoutProvider?.updateWorkoutElapsedTime(newElapsed);
        debugPrint(
            '[TrackerProvider] Recalculated elapsed time: ${active.elapsedSeconds}s -> ${newElapsed}s');
      }
    }
  }

  void applyWaterFromWatch(
    int quantityMl, {
    String dateStr = '',
    int updatedAtMs = 0,
  }) {
    if (_dietProvider == null || _isLoading || currentUserId.isEmpty) return;
    checkAndResetDailyDiet();

    final now = DateTime.now();
    final todayStr =
        "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

    // Ignore stale messages from a previous day.
    if (dateStr.isNotEmpty && dateStr != todayStr) {
      debugPrint(
          '[TrackerProvider] Ignorando água do Watch de outro dia ($dateStr != $todayStr)');
      return;
    }

    final localTs = _dietProvider!.diet.waterUpdatedAtMs;
    if (updatedAtMs > 0 && updatedAtMs <= localTs) {
      debugPrint(
          '[TrackerProvider] Ignorando água atrasada do Watch ($updatedAtMs <= $localTs)');
      return;
    }

    _dietProvider!.updateWaterIntake(
      quantityMl,
      updatedAtMs: updatedAtMs > 0 ? updatedAtMs : now.millisecondsSinceEpoch,
      clearPendingDelta: true,
      notifyNative: true,
    );
  }

  Future<void> syncWaterFromWidget({bool pushAfterReconcile = false}) async {
    if (_dietProvider == null || currentUserId.isEmpty) return;
    try {
      checkAndResetDailyDiet();
      final shared = await WatchService.instance.getSharedWaterState();
      if (shared == null) return;

      final now = DateTime.now();
      final todayStr =
          "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

      final int sharedCurrent = (shared['current'] as num?)?.toInt() ?? 0;
      final String sharedDate = shared['date']?.toString() ?? '';
      final int sharedUpdatedAtMs =
          (shared['updatedAtMs'] as num?)?.toInt() ?? 0;
      final int pendingDelta =
          (shared['pendingDelta'] as num?)?.toInt() ?? 0;
      final String pendingDeltaDate =
          shared['pendingDeltaDate']?.toString() ?? '';
      final String source = shared['source']?.toString() ?? '';

      final int localWater = _dietProvider!.diet.waterIntakeMl;
      final int localUpdatedAtMs = _dietProvider!.diet.waterUpdatedAtMs;

      int targetWater = localWater;
      int targetTs = localUpdatedAtMs;
      bool changed = false;

      if (pendingDelta != 0 && pendingDeltaDate == todayStr) {
        // User tapped +250/+500 directly on an iOS widget today.
        final int appliedFromLocal = (localWater + pendingDelta).clamp(0, 50000);
        targetWater = (sharedDate == todayStr && sharedCurrent > appliedFromLocal)
            ? sharedCurrent
            : appliedFromLocal;
        targetTs = sharedUpdatedAtMs > localUpdatedAtMs
            ? sharedUpdatedAtMs
            : now.millisecondsSinceEpoch;
        changed = true;
      } else if (sharedDate == todayStr &&
          source == 'watch' &&
          sharedUpdatedAtMs > localUpdatedAtMs &&
          sharedCurrent != localWater) {
        // Watch pushed a newer value today while Flutter was inactive.
        targetWater = sharedCurrent;
        targetTs = sharedUpdatedAtMs;
        changed = true;
      } else if (sharedDate == todayStr &&
          sharedUpdatedAtMs > localUpdatedAtMs &&
          sharedCurrent > localWater &&
          localUpdatedAtMs == 0) {
        // Legacy fallback when local had no timestamp yet; only accept upward progress.
        targetWater = sharedCurrent;
        targetTs = sharedUpdatedAtMs;
        changed = true;
      }

      if (changed) {
        _dietProvider!.updateWaterIntake(
          targetWater,
          updatedAtMs: targetTs,
          clearPendingDelta: true,
          notifyNative: !_isLoading,
        );
        if (!_isLoading) {
          await saveState();
        }
      } else if (pushAfterReconcile && !_isLoading) {
        // App state is authoritative (e.g. App Group was stale/empty/0 after update).
        if (sharedDate != todayStr ||
            sharedCurrent != localWater ||
            pendingDelta != 0) {
          await WatchService.instance.sendWaterData(
            localWater,
            _dietProvider!.diet.waterGoalMl,
            updatedAtMs: localUpdatedAtMs > 0
                ? localUpdatedAtMs
                : now.millisecondsSinceEpoch,
            clearPendingDelta: true,
          );
        }
      }
    } catch (e) {
      debugPrint('[TrackerProvider] Erro ao sincronizar água do widget: $e');
    }
  }

  Future<void> syncActiveWorkoutFromWidget() async {
    if (_isLoading) return;
    try {
      final res = await WatchService.instance.getSharedActiveWorkout();
      if (res == null) return;

      final bool finishPending = res['finishWorkoutPending'] ?? false;
      if (finishPending) {
        final active = _workoutProvider?.activeWorkout;
        if (active != null) {
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          final computedElapsed = (!active.paused && active.startTime > 0)
              ? ((nowMs - active.startTime) / 1000).round()
              : active.elapsedSeconds;
          final durationSeconds = computedElapsed > active.elapsedSeconds
              ? computedElapsed
              : active.elapsedSeconds;
          finishWorkout(durationSeconds, 8, 'Finalizado via Dynamic Island');
        }
        WatchService.instance.sendActiveWorkoutCleared();
        return;
      }

      final String? workoutJson = res['workoutJson'];
      if (workoutJson != null) {
        final decodedMap = json.decode(workoutJson) as Map<String, dynamic>;
        final fromWidget = ActiveWorkoutState.fromJson(decodedMap);

        final current = _workoutProvider?.activeWorkout;
        if (current == null) {
          _workoutProvider!.activeWorkout = fromWidget;
          _workoutProvider!.refreshStreak();
        } else {
          final jsonCurrent = json.encode(current.toJson());
          final jsonWidget = json.encode(fromWidget.toJson());
          if (jsonCurrent != jsonWidget) {
            _workoutProvider!.activeWorkout = fromWidget;

            final rest = fromWidget.restTimer;
            if (rest != null) {
              RestTimerService.instance.start(
                endTimeMs: rest.endTime,
                seconds: rest.totalSeconds,
                prep: rest.isPrep,
                exName: rest.nextExerciseName,
                setNum: rest.nextSetNum,
                targetReps: rest.nextTargetReps,
                targetWeight: rest.nextTargetWeight,
                onCompleted: () => _workoutProvider!.clearRestTimer(),
              );
            } else {
              RestTimerService.instance.clear();
            }
            _workoutProvider!.refreshStreak();
            notifyListeners();
          }
        }
      }
    } catch (e) {
      debugPrint('[TrackerProvider] Erro ao sincronizar treino do widget: $e');
    }
  }

  Future<void> syncHealthMetrics() async {
    if (currentUserId.isEmpty) return;
    try {
      final metrics = await HealthService.instance.getDailyMetrics();
      if (metrics != null) {
        _todaySteps = metrics['steps'] ?? 0;
        _todayBurnedCalories = metrics['activeCalories'] ?? 0;
        _currentHeartRate = metrics['heartRate'] ?? 0;
        _healthAuthorized = true;
        notifyListeners();
      }

      // Auto sync recent Apple Health workouts too
      await syncAppleWorkouts();
    } catch (e) {
      debugPrint('[TrackerProvider] Erro ao sincronizar HealthKit: $e');
    }
  }

  Future<void> syncAppleWorkouts() async {
    if (currentUserId.isEmpty || _workoutProvider == null) return;
    await _workoutProvider!.syncHealthKitWorkoutsManually();
  }

  Future<void> requestHealthAuthorization() async {
    final success = await HealthService.instance.requestAuthorization();
    if (success) {
      _healthAuthorized = true;
      await syncHealthMetrics();
    }
  }
  Map<String, int> getRecentMuscleSets([int days = 7]) {
    return _workoutProvider?.getRecentMuscleSets(days) ?? {};
  }

  int? suggestContinuousIndexByFatigue([int days = 7]) {
    return _workoutProvider?.suggestContinuousIndexByFatigue(days);
  }
}
