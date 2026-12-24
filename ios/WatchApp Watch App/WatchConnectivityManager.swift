import Foundation
import WatchConnectivity
import Combine
import os.log
import WidgetKit
#if os(watchOS)
import WatchKit
#endif

class WatchConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {
    private let pendingOfflineCacheKey = "pending_offline_workouts"
    static let shared = WatchConnectivityManager()

    @Published var routines: [WatchRoutine] = []
    @Published var library: [WatchLibraryExercise] = []
    @Published var planner: [String: [String]] = [:]
    @Published var isReachable = false
    @Published var isLocalWorkout = false
    @Published var streak: WatchStreak = WatchStreak(currentWeekCount: 0, consecutiveWeeks: 0, lastWorkoutDate: "")
    @Published var waterIntakeCurrent: Int = 0
    @Published var waterIntakeTarget: Int = 2000
    /// Lista de exercícios com PR recém-batido – resetada após exibição da celebração
    @Published var prExerciseNames: [String] = []
    
    @Published var isSyncing: Bool = false

    @Published var activeWorkout: WatchActiveWorkoutState? {
        didSet {
            if let rt = activeWorkout?.restTimer {
                WatchHapticManager.shared.scheduleRestEndNotification(
                    endTimeMs: rt.endTime,
                    nextExerciseName: rt.nextExerciseName
                )
            } else {
                WatchHapticManager.shared.cancelRestEndNotification()
            }

            if isLocalWorkout {
                if let workout = activeWorkout {
                    WatchLocalWorkoutManager.shared.updateLocalWorkout(workout)
                }
            } else if activeWorkout == nil {
                WatchLocalWorkoutManager.shared.clearLocalWorkout()
            }
        }
    }

    private var session: WCSession?
    private var pendingHandoffToPhone = false
    /// Timeout that starts the workout locally if the iPhone doesn't confirm a Watch-initiated start.
    private var pendingStartFallback: DispatchWorkItem?
    /// When the Watch asked the iPhone to start a workout (used to adopt a late iPhone confirmation).
    private var awaitingPhoneStartSince: Date?
    
    private let cache = WatchDataCache.shared
    private let localWorkoutManager = WatchLocalWorkoutManager.shared
    private let cloudBackup = WatchCloudBackupManager.shared
    
    // Debounce timers for health metrics
    private var healthMetricsDebounceTimer: Timer?
    private var pendingHeartRate: Double?
    private var pendingCalories: Double?
    
    // Track last sent workout state for differential updates
    private var lastSentWorkoutHash: String?
    private var workoutUpdateDebounceTimer: Timer?
    
    // Batch queue for set updates
    private var pendingSetUpdates: [[String: Any]] = []
    private var setUpdateBatchTimer: Timer?
    
    // Message priority system
    enum MessagePriority: Int {
        case critical = 0  // Workout start/complete, emergency
        case high = 1      // Active workout updates, set completions
        case normal = 2    // Health metrics, water updates
        case low = 3       // Routine/library sync, planner updates
    }
    
    private var messageQueue: [(message: [String: Any], priority: MessagePriority)] = []
    private var isProcessingQueue = false
    
    // Pre-loaded today's routines cache
    private var todaysRoutines: [WatchRoutine] = []
    private var lastPreloadDate: String?

    private var lastSyncRequestTime: Date = Date.distantPast

    private override init() {
        super.init()
        
        // Immediate synchronous load of initial cache on main thread
        // to ensure frame-0 rendering with cached routines without empty-state flashing.
        let loadedRoutines = self.cache.getRoutines()
        let loadedLibrary = self.cache.getLibrary()
        let loadedPlanner = self.cache.getPlanner()
        let loadedStreak = self.cache.getStreak()
        let loadedWaterCurrent = self.cache.getWaterIntakeCurrent()
        let loadedWaterTarget = self.cache.getWaterIntakeTarget()
        let loadedIsLocal = self.cache.isLocalWorkout()
        let loadedActiveWorkout = self.cache.getLocalWorkoutState()
        
        self.routines = loadedRoutines
        self.library = loadedLibrary
        self.planner = loadedPlanner
        self.streak = loadedStreak
        self.waterIntakeCurrent = loadedWaterCurrent
        self.waterIntakeTarget = loadedWaterTarget
        self.isLocalWorkout = loadedIsLocal
        if let localWorkout = loadedActiveWorkout {
            self.activeWorkout = localWorkout
        }
        self.checkAndResetDailyWater()
        self.preloadTodaysRoutines()
        self.activateSessionIfNeeded()
    }

    private func activateSessionIfNeeded() {
        guard WCSession.isSupported() else { return }
        if session == nil {
            let defaultSession = WCSession.default
            session = defaultSession
            defaultSession.delegate = self
            defaultSession.activate()
        } else if session?.activationState == .activated {
            if let context = session?.receivedApplicationContext, !context.isEmpty {
                handleIncomingData(context)
            }
            syncOfflineWorkouts()
            syncPendingWidgetWaterIfNeeded()
        }
    }

    func syncPendingWidgetWaterIfNeeded() {
        let shared = UserDefaults(suiteName: "group.com.vicente.losmooscles") ?? UserDefaults.standard
        guard shared.bool(forKey: "watch_widget_water_pending_sync") else { return }
        let todayStr = localTodayString()
        let savedDate = shared.string(forKey: "cached_water_date") ?? ""
        let widgetWater = shared.integer(forKey: "waterIntakeCurrent")
        shared.set(false, forKey: "watch_widget_water_pending_sync")
        if savedDate == todayStr && widgetWater > 0 {
            DispatchQueue.main.async {
                self.waterIntakeCurrent = widgetWater
                self.updateWaterIntake(newAmountMl: widgetWater)
            }
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async {
            self.isReachable = session.isReachable
            if activationState == .activated {
                self.handleIncomingData(session.receivedApplicationContext)
                self.requestSync()
                self.syncOfflineWorkouts()
            }
        }
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
    #endif

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.isReachable = session.isReachable
            if session.isReachable {
                self.requestSync()
                self.syncOfflineWorkouts()

                // If we have an in-progress local workout, push its full state to the
                // iPhone so it can mirror the progress and take over control.
                if self.isLocalWorkout, let active = self.activeWorkout,
                   let data = try? JSONEncoder().encode(active),
                   let json = String(data: data, encoding: .utf8) {
                    WatchLogger.connectivity.info("Reconnected with local workout '\(active.name)' — handoff to iPhone")
                    self.pendingHandoffToPhone = true
                    session.transferUserInfo([
                        "action": "updateActiveWorkout",
                        "activeWorkout": json
                    ])
                }
            }
        }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String : Any] = [:]) {
        // Only one-off offline workout acknowledgements need FIFO userInfo delivery.
        // All state (activeWorkout, water, streak, routines, planner) arrives as a single
        // latest snapshot via applicationContext or live sendMessage, avoiding stale replay floods.
        if let action = userInfo["action"] as? String, action == "offlineWorkoutAck" {
            handleIncomingData(userInfo)
        } else {
            WatchLogger.connectivity.info("Ignoring stale queued userInfo payload (action: \(userInfo["action"] as? String ?? "none"))")
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        handleIncomingData(message)
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String : Any]) {
        handleIncomingData(applicationContext)
    }

    private func handleIncomingData(_ data: [String : Any]) {
        DispatchQueue.main.async {
            self.isSyncing = false
            var updatedRoutinesOrPlanner = false
            // 1. Process routines
            if let jsonString = data["routines"] as? String,
               let jsonData = jsonString.data(using: .utf8) {
                do {
                    let routines = try JSONDecoder().decode([WatchRoutine].self, from: jsonData)
                    self.routines = routines
                    self.cache.setRoutines(routines)
                    self.cache.seedExercisePerformanceFromRoutines(routines, library: self.library)
                    self.cloudBackup.syncToCloud()
                    updatedRoutinesOrPlanner = true
                } catch {
                    os_log("Error decoding routines: %{public}@", log: OSLog(subsystem: "com.losmooscles.watch", category: "Connectivity"), type: .error, error.localizedDescription)
                }
            }

            // 2. Process library
            if let jsonString = data["library"] as? String,
               let jsonData = jsonString.data(using: .utf8) {
                do {
                    let library = try JSONDecoder().decode([WatchLibraryExercise].self, from: jsonData)
                    self.library = library
                    self.cache.setLibrary(library)
                    self.cloudBackup.syncToCloud()
                } catch {
                    os_log("Error decoding library: %{public}@", log: OSLog(subsystem: "com.losmooscles.watch", category: "Connectivity"), type: .error, error.localizedDescription)
                }
            }

            // 2.1 Process planner
            if let jsonString = data["planner"] as? String,
               let jsonData = jsonString.data(using: .utf8) {
                do {
                    let planner = try JSONDecoder().decode([String: [String]].self, from: jsonData)
                    self.planner = planner
                    self.cache.setPlanner(planner)
                    self.cloudBackup.syncToCloud()
                    updatedRoutinesOrPlanner = true
                } catch {
                    os_log("Error decoding planner: %{public}@", log: OSLog(subsystem: "com.losmooscles.watch", category: "Connectivity"), type: .error, error.localizedDescription)
                }
            }

            if updatedRoutinesOrPlanner {
                self.lastPreloadDate = nil
                self.preloadTodaysRoutines()
            }

            // 2.2 Process water (validated by date & timestamp to prevent stale context overwrites)
            self.applyIncomingWater(data, syncCloudOnTarget: true)
            self.cache.scheduleWidgetReload(immediate: false)

            let oldWorkout = self.activeWorkout
            var receivedActiveWorkout = false

            // 3. Process active workout / clear active workout
            // 3.0 A Watch-initiated start fell back to local mode because the iPhone took too long.
            // If the iPhone's workout for that same request shows up late, adopt it (only a fresh
            // activeWorkout — never a stale clear flag from the cached application context).
            if self.isLocalWorkout, let requestedAt = self.awaitingPhoneStartSince,
               Date().timeIntervalSince(requestedAt) < 60,
               let jsonString = data["activeWorkout"] as? String,
               let jsonData = jsonString.data(using: .utf8),
               let decoded = try? JSONDecoder().decode(WatchActiveWorkoutState.self, from: jsonData),
               !decoded.postponed,
               Double(decoded.startTime) / 1000.0 >= requestedAt.timeIntervalSince1970 - 30 {
                self.awaitingPhoneStartSince = nil
                self.isLocalWorkout = false
                self.cache.setLocalWorkout(false)
                self.activeWorkout = decoded
                self.cache.setLocalWorkoutState(decoded)
                WatchLogger.connectivity.info("iPhone confirmed Watch-started workout late — switched from local to synced mode")
            } else if !self.isLocalWorkout || self.pendingHandoffToPhone {
                if let jsonString = data["activeWorkout"] as? String,
                   let jsonData = jsonString.data(using: .utf8) {
                    do {
                        let decoded = try JSONDecoder().decode(WatchActiveWorkoutState.self, from: jsonData)
                        self.activeWorkout = decoded
                        self.cache.setLocalWorkoutState(decoded)
                        receivedActiveWorkout = true
                        if !decoded.postponed, self.pendingStartFallback != nil {
                            self.pendingStartFallback?.cancel()
                            self.pendingStartFallback = nil
                            self.awaitingPhoneStartSince = nil
                        }
                        if self.pendingHandoffToPhone {
                            self.pendingHandoffToPhone = false
                            self.isLocalWorkout = false
                            self.cache.setLocalWorkout(false)
                        }
                    } catch {
                        WatchLogger.connectivity.error("Error decoding active workout: \(error.localizedDescription)")
                    }
                } else if data["clearActiveWorkout"] as? Bool == true {
                    self.activeWorkout = nil
                    self.cache.setLocalWorkoutState(nil)
                    receivedActiveWorkout = true
                }
            }

            // 4. Process action field for compatibility (e.g. workoutFinished, workoutCancelled)
            var actionStr: String? = nil
            if let action = data["action"] as? String {
                actionStr = action
                switch action {
                case "updateRoutines":
                    if let jsonString = data["routines"] as? String,
                       let jsonData = jsonString.data(using: .utf8) {
                        do {
                            let routines = try JSONDecoder().decode([WatchRoutine].self, from: jsonData)
                            self.routines = routines
                            self.cache.setRoutines(routines)
                        } catch {
                            WatchLogger.connectivity.error("Error decoding routines in action: \(error.localizedDescription)")
                        }
                    }
                case "updateLibrary":
                    if let jsonString = data["library"] as? String,
                       let jsonData = jsonString.data(using: .utf8) {
                        do {
                            let library = try JSONDecoder().decode([WatchLibraryExercise].self, from: jsonData)
                            self.library = library
                            self.cache.setLibrary(library)
                        } catch {
                            WatchLogger.connectivity.error("Error decoding library in action: \(error.localizedDescription)")
                        }
                    }
                case "updatePlanner":
                    if let jsonString = data["planner"] as? String,
                       let jsonData = jsonString.data(using: .utf8) {
                        do {
                            let planner = try JSONDecoder().decode([String: [String]].self, from: jsonData)
                            self.planner = planner
                            self.cache.setPlanner(planner)
                        } catch {
                            WatchLogger.connectivity.error("Error decoding planner in action: \(error.localizedDescription)")
                        }
                    }
                case "updateActiveWorkout":
                    if !self.isLocalWorkout {
                        if let jsonString = data["activeWorkout"] as? String,
                           let jsonData = jsonString.data(using: .utf8) {
                            do {
                                self.activeWorkout = try JSONDecoder().decode(WatchActiveWorkoutState.self, from: jsonData)
                                receivedActiveWorkout = true
                            } catch {
                                WatchLogger.connectivity.error("Error decoding active workout in action: \(error.localizedDescription)")
                            }
                        }
                    }
                case "updateWater":
                    self.applyIncomingWater(data, syncCloudOnTarget: false)
                    self.cache.scheduleWidgetReload(immediate: false)

                case "clearActiveWorkout", "workoutFinished", "workoutCancelled", "workoutPostponed":
                    if !self.isLocalWorkout {
                        self.activeWorkout = nil
                        self.cache.setLocalWorkoutState(nil)
                    }

                case "prCelebration":
                    // Dispara háptico de celebração de PR e exibe o banner
                    let names = data["exerciseNames"] as? [String] ?? []
                    if !names.isEmpty {
                        self.prExerciseNames = names
                        WatchHapticManager.shared.playPRBeaten()
                        // Reseta após 4 segundos para limpar o banner
                        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
                            self.prExerciseNames = []
                        }
                    }

                case "offlineWorkoutAck":
                    if let workoutId = data["workoutId"] as? String {
                        self.localWorkoutManager.markAsSynced(workoutId: workoutId)
                    }

                case "updateStreak":
                    if let streakJson = data["streak"] as? String,
                       let jsonData = streakJson.data(using: .utf8),
                       let decoded = try? JSONDecoder().decode(WatchStreak.self, from: jsonData) {
                        self.streak = decoded
                        self.cache.setStreak(decoded)
                        self.cache.scheduleWidgetReload(immediate: false)
                    }

                default:
                    break
                }
            }

            if !self.isLocalWorkout && (receivedActiveWorkout || actionStr == "clearActiveWorkout" || actionStr == "workoutFinished" || actionStr == "workoutCancelled" || actionStr == "workoutPostponed") {
                self.handleWorkoutSessionTransition(oldWorkout: oldWorkout, newWorkout: self.activeWorkout, action: actionStr)
            }
        }
    }

    private func handleWorkoutSessionTransition(oldWorkout: WatchActiveWorkoutState?, newWorkout: WatchActiveWorkoutState?, action: String? = nil) {
        let isNewWorkoutStarted = newWorkout != nil && !newWorkout!.postponed && (
            oldWorkout == nil ||
            oldWorkout?.startTime != newWorkout?.startTime ||
            oldWorkout?.postponed == true ||
            WorkoutManager.shared.session == nil
        )
        
        if isNewWorkoutStarted {
            // Workout started!
            if let new = newWorkout {
                WorkoutManager.shared.startWorkout(exercises: new.exercises)
            }
        } else if oldWorkout != nil && newWorkout == nil {
            // Workout ended!
            let shouldSave = (action == "workoutFinished" || action == "completeWorkout")
            WorkoutManager.shared.endWorkout(save: shouldSave)
        } else if let old = oldWorkout, let new = newWorkout {
            // Transition within workout: check pause status
            if old.paused != new.paused {
                if new.paused {
                    WorkoutManager.shared.pauseWorkout()
                } else {
                    WorkoutManager.shared.resumeWorkout()
                }
            }
            // Transition within workout: check postponed status
            if !old.postponed && new.postponed {
                WorkoutManager.shared.endWorkout(save: true)
            } else if old.postponed && !new.postponed {
                WorkoutManager.shared.startWorkout(exercises: new.exercises)
            }
        }
    }

    // MARK: - Pre-load Today's Routines
    
    private func preloadTodaysRoutines() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let todayStr = dateFormatter.string(from: today)
        
        // Check if we already preloaded today's routines
        if lastPreloadDate == todayStr && !todaysRoutines.isEmpty {
            return
        }
        
        // Filter routines for today based on planner
        if let todayRoutineIds = planner[todayStr] {
            todaysRoutines = routines.filter { routine in
                todayRoutineIds.contains(routine.id)
            }
            lastPreloadDate = todayStr
            
            os_log("Preloaded %d routines for today", log: OSLog(subsystem: "com.losmooscles.watch", category: "Connectivity"), type: .info, todaysRoutines.count)
        } else {
            todaysRoutines = []
            lastPreloadDate = todayStr
        }
    }
    
    func getTodaysRoutines() -> [WatchRoutine] {
        // Reload if date changed
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let todayStr = dateFormatter.string(from: today)
        
        if lastPreloadDate != todayStr {
            preloadTodaysRoutines()
        }
        
        return todaysRoutines
    }

    // MARK: - Actions Sent to iPhone

    func startWorkout(routineId: String, customExercises: [[String: Any]]? = nil) {
        // Clear any existing sync state to prevent infinite loading
        DispatchQueue.main.async {
            self.isSyncing = false
        }
        
        // Start the HealthKit session first to ensure isReachable becomes true if the iOS app is in the background
        WorkoutManager.shared.startWorkout()
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else { return }
            var msg: [String: Any] = [
                "action": "startWorkout",
                "routineId": routineId,
                "requestedAt": Date().timeIntervalSince1970
            ]
            if let custom = customExercises {
                msg["customExercises"] = custom
            }
            self.requestPhoneStartOrFallback(msg) { [weak self] in
                guard let self = self else { return nil }
                return self.localWorkoutManager.startLocalWorkout(routineId: routineId, customExercises: customExercises, routines: self.routines, library: self.library)
            }
        }
    }

    func startSingleExercise(exerciseId: String) {
        // Clear any existing sync state to prevent infinite loading
        DispatchQueue.main.async {
            self.isSyncing = false
        }
        
        WorkoutManager.shared.startWorkout()
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else { return }
            let msg: [String: Any] = [
                "action": "startSingleExercise",
                "exerciseId": exerciseId,
                "requestedAt": Date().timeIntervalSince1970
            ]
            self.requestPhoneStartOrFallback(msg) { [weak self] in
                guard let self = self else { return nil }
                return self.localWorkoutManager.startLocalSingleExercise(exerciseId: exerciseId, library: self.library)
            }
        }
    }

    /// Asks the iPhone to start the workout, but never lets the Watch hang on "Iniciando Treino…".
    /// If the iPhone is unreachable, or doesn't answer with the active workout within a few seconds
    /// (app suspended/killed, Flutter engine not ready, message lost), the workout starts locally on
    /// the Watch right away. A late iPhone confirmation is adopted in `handleIncomingData`.
    private func requestPhoneStartOrFallback(_ msg: [String: Any], startLocal: @escaping () -> WatchActiveWorkoutState?) {
        pendingStartFallback?.cancel()
        pendingStartFallback = nil

        let fallbackToLocal: () -> Void = { [weak self] in
            guard let self = self else { return }
            self.pendingStartFallback = nil
            // iPhone already answered — nothing to do.
            if let active = self.activeWorkout, !active.postponed { return }
            self.isLocalWorkout = true
            if let workout = startLocal() {
                self.activeWorkout = workout
            } else {
                self.isLocalWorkout = false
                self.awaitingPhoneStartSince = nil
                WorkoutManager.shared.endWorkout(save: false)
            }
        }

        guard isReachable, let session = session else {
            // Offline: start locally immediately. The finished workout is synced to the iPhone
            // later through the offline queue, so we must NOT also queue a start request
            // (that used to create a duplicate "phantom" workout on the iPhone).
            awaitingPhoneStartSince = nil
            fallbackToLocal()
            return
        }

        awaitingPhoneStartSince = Date()
        session.sendMessage(msg, replyHandler: nil) { [weak self] error in
            WatchLogger.connectivity.warning("startWorkout sendMessage failed (\(error.localizedDescription)) – starting locally")
            DispatchQueue.main.async {
                guard let self = self, self.pendingStartFallback != nil else { return }
                self.pendingStartFallback?.cancel()
                fallbackToLocal()
            }
        }

        let work = DispatchWorkItem(block: fallbackToLocal)
        pendingStartFallback = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: work)
    }

    func toggleSet(exerciseIndex: Int, setIndex: Int, isDone: Bool, isFailure: Bool, failureRep: Int?, distance: Double?, duration: Int?) {
        // Optimistic UI Update
        toggleSetLocal(exerciseIndex: exerciseIndex, setIndex: setIndex, isDone: isDone, isFailure: isFailure, failureRep: failureRep, distance: distance, duration: duration)
        
        if !isLocalWorkout {
            var msg: [String: Any] = [
                "action": "toggleSet",
                "exerciseIndex": exerciseIndex,
                "setIndex": setIndex,
                "isDone": isDone,
                "isFailure": isFailure
            ]
            if let rep = failureRep {
                msg["failureRep"] = rep
            }
            if let dist = distance {
                msg["distance"] = dist
            }
            if let dur = duration {
                msg["duration"] = dur
            }
            sendToiPhone(msg)
        }
    }
    
    private func flushSetUpdateBatch() {
        // Obsolete
    }

    func updateFailure(exerciseIndex: Int, setIndex: Int, isFailure: Bool, failureRep: Int?) {
        if var workout = activeWorkout, exerciseIndex >= 0 && exerciseIndex < workout.exercises.count {
            var ex = workout.exercises[exerciseIndex]
            if setIndex < ex.failureReport.count {
                ex.failureReport[setIndex] = isFailure
            } else if setIndex < ex.sets {
                while ex.failureReport.count <= setIndex {
                    ex.failureReport.append(false)
                }
                ex.failureReport[setIndex] = isFailure
            }
            workout.exercises[exerciseIndex] = ex
            self.activeWorkout = workout
            cache.setLocalWorkoutState(workout)
        }

        if isLocalWorkout {
            var currentIsDone = false
            if let active = self.activeWorkout, exerciseIndex < active.exercises.count {
                let ex = active.exercises[exerciseIndex]
                if setIndex < ex.setsState.count {
                    currentIsDone = ex.setsState[setIndex]
                }
            }
            toggleSetLocal(exerciseIndex: exerciseIndex, setIndex: setIndex, isDone: currentIsDone, isFailure: isFailure, failureRep: failureRep, distance: nil, duration: nil)
        } else {
            var msg: [String: Any] = [
                "action": "updateFailure",
                "exerciseIndex": exerciseIndex,
                "setIndex": setIndex,
                "isFailure": isFailure
            ]
            if let rep = failureRep {
                msg["failureRep"] = rep
            }
            sendToiPhone(msg)
        }
    }

    func addDropSet(exerciseIndex: Int, setIndex: Int, dropWeight: Double, dropReps: Int) {
        if var workout = activeWorkout, exerciseIndex >= 0 && exerciseIndex < workout.exercises.count {
            var ex = workout.exercises[exerciseIndex]
            let prevSetsCount = ex.sets
            let targetIdx = min(setIndex + 1, ex.setsState.count)

            var wps = ex.weightsPerSet ?? Array(repeating: ex.weight, count: prevSetsCount)
            while wps.count < prevSetsCount { wps.append(ex.weight) }
            wps.insert(dropWeight, at: min(targetIdx, wps.count))

            var rps = ex.repsPerSet ?? Array(repeating: ex.reps, count: prevSetsCount)
            while rps.count < prevSetsCount { rps.append(ex.reps) }
            rps.insert(dropReps, at: min(targetIdx, rps.count))

            ex.sets = prevSetsCount + 1
            ex.setsState.insert(false, at: targetIdx)
            if targetIdx <= ex.failureReport.count {
                ex.failureReport.insert(false, at: targetIdx)
            } else {
                ex.failureReport.append(false)
            }
            ex.weightsPerSet = wps
            ex.repsPerSet = rps

            workout.exercises[exerciseIndex] = ex
            self.activeWorkout = workout
            cache.setLocalWorkoutState(workout)
        }

        if !isLocalWorkout {
            let msg: [String: Any] = [
                "action": "addDropSet",
                "exerciseIndex": exerciseIndex,
                "setIndex": setIndex,
                "dropWeight": dropWeight,
                "dropReps": dropReps
            ]
            sendToiPhone(msg)
        }
    }

    func addExtraSet(exerciseIndex: Int) {
        if var workout = activeWorkout, exerciseIndex >= 0 && exerciseIndex < workout.exercises.count {
            var ex = workout.exercises[exerciseIndex]
            let prevSetsCount = ex.sets
            let lastWeight = ex.weightsPerSet?.last ?? ex.weight
            let lastReps = ex.repsPerSet?.last ?? ex.reps

            var wps = ex.weightsPerSet ?? Array(repeating: ex.weight, count: prevSetsCount)
            while wps.count < prevSetsCount { wps.append(ex.weight) }
            wps.append(lastWeight)

            var rps = ex.repsPerSet ?? Array(repeating: ex.reps, count: prevSetsCount)
            while rps.count < prevSetsCount { rps.append(ex.reps) }
            rps.append(lastReps)

            ex.sets = prevSetsCount + 1
            ex.setsState.append(false)
            ex.failureReport.append(false)
            ex.weightsPerSet = wps
            ex.repsPerSet = rps

            workout.exercises[exerciseIndex] = ex
            self.activeWorkout = workout
            cache.setLocalWorkoutState(workout)
        }

        if !isLocalWorkout {
            sendToiPhone([
                "action": "addExtraSet",
                "exerciseIndex": exerciseIndex
            ])
        }
    }

    func swapExercise(exerciseIndex: Int, newExercise: WatchLibraryExercise) {
        if var workout = activeWorkout, exerciseIndex >= 0 && exerciseIndex < workout.exercises.count {
            let oldEx = workout.exercises[exerciseIndex]
            let setsCount = max(1, oldEx.sets)
            let updatedEx = WatchActiveExercise(
                name: newExercise.name,
                muscle: newExercise.muscle,
                sets: setsCount,
                reps: oldEx.reps,
                rest: oldEx.rest,
                weight: oldEx.weight,
                setsState: Array(repeating: false, count: setsCount),
                measurementType: newExercise.measurementType,
                executionType: newExercise.executionType,
                performedCardios: Array(repeating: nil, count: setsCount),
                failureReport: Array(repeating: false, count: setsCount),
                failureReps: Array(repeating: nil, count: setsCount),
                isStationary: newExercise.isStationary,
                instanceId: newExercise.id,
                weightsPerSet: Array(repeating: oldEx.weight, count: setsCount),
                repsPerSet: Array(repeating: oldEx.reps, count: setsCount)
            )
            workout.exercises[exerciseIndex] = updatedEx
            self.activeWorkout = workout
            cache.setLocalWorkoutState(workout)
        }

        if !isLocalWorkout {
            sendToiPhone([
                "action": "swapExercise",
                "exerciseIndex": exerciseIndex,
                "newExerciseId": newExercise.id
            ])
        }
    }

    func updateExerciseWeightReps(exerciseIndex: Int, weight: Double, reps: Int) {
        // Optimistic UI Update
        updateExerciseWeightRepsLocal(exerciseIndex: exerciseIndex, weight: weight, reps: reps)
        
        if !isLocalWorkout {
            // Debounce the message to iPhone (prevents Bluetooth congestion from Digital Crown)
            workoutUpdateDebounceTimer?.invalidate()
            workoutUpdateDebounceTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
                self?.sendToiPhone([
                    "action": "updateExerciseWeightReps",
                    "exerciseIndex": exerciseIndex,
                    "weight": weight,
                    "reps": reps
                ])
            }
        }
    }

    func updateExerciseSetWeightReps(exerciseIndex: Int, setIndex: Int, weight: Double, reps: Int) {
        updateExerciseSetWeightRepsLocal(exerciseIndex: exerciseIndex, setIndex: setIndex, weight: weight, reps: reps)

        if !isLocalWorkout {
            workoutUpdateDebounceTimer?.invalidate()
            workoutUpdateDebounceTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
                self?.sendToiPhone([
                    "action": "updateExerciseSetWeightReps",
                    "exerciseIndex": exerciseIndex,
                    "setIndex": setIndex,
                    "weight": weight,
                    "reps": reps
                ])
            }
        }
    }
    
    func updateCardio(exerciseIndex: Int, setIndex: Int, distance: Double, duration: Int) {
        // Optimistic UI Update
        updateCardioLocal(exerciseIndex: exerciseIndex, setIndex: setIndex, distance: distance, duration: duration)
        
        if !isLocalWorkout {
            sendToiPhone([
                "action": "updateCardio",
                "exerciseIndex": exerciseIndex,
                "setIndex": setIndex,
                "distance": distance,
                "duration": duration
            ])
        }
    }
    
    private func updateCardioLocal(exerciseIndex: Int, setIndex: Int, distance: Double, duration: Int) {
        guard var active = activeWorkout else { return }
        guard exerciseIndex < active.exercises.count else { return }
        var exercises = active.exercises
        let ex = exercises[exerciseIndex]
        
        var performedCardios = ex.performedCardios
        if setIndex >= 0 && setIndex < performedCardios.count {
            performedCardios[setIndex] = WatchPerformedCardio(distanceKm: distance, durationSeconds: duration)
        }
        
        let updatedEx = WatchActiveExercise(
            name: ex.name,
            muscle: ex.muscle,
            sets: ex.sets,
            reps: ex.reps,
            rest: ex.rest,
            weight: ex.weight,
            setsState: ex.setsState,
            measurementType: ex.measurementType,
            executionType: ex.executionType,
            performedCardios: performedCardios,
            failureReport: ex.failureReport,
            failureReps: ex.failureReps,
            isStationary: ex.isStationary,
            instanceId: ex.instanceId,
            weightsPerSet: ex.weightsPerSet,
            repsPerSet: ex.repsPerSet
        )
        exercises[exerciseIndex] = updatedEx
        
        let elapsed = max(0, Int(clamping: Int64(Date().timeIntervalSince1970) - (active.startTime / 1000)))
        
        activeWorkout = WatchActiveWorkoutState(
            name: active.name,
            startTime: active.startTime,
            exercises: exercises,
            currentExerciseIndex: active.currentExerciseIndex,
            elapsedSeconds: elapsed,
            paused: active.paused,
            restTimer: active.restTimer,
            postponed: active.postponed
        )
    }

    func skipRest() {
        if isLocalWorkout {
            skipRestLocal()
        } else {
            // Immediately clear the local rest timer so the Watch UI transitions
            // away from RestTimerView without waiting for the iPhone to respond.
            if let active = activeWorkout {
                activeWorkout = WatchActiveWorkoutState(
                    name: active.name,
                    startTime: active.startTime,
                    exercises: active.exercises,
                    currentExerciseIndex: active.currentExerciseIndex,
                    elapsedSeconds: active.elapsedSeconds,
                    paused: active.paused,
                    restTimer: nil,
                    postponed: active.postponed
                )
            }
            sendToiPhone(["action": "skipRest"])
        }
    }
    
    func adjustRestTimer(by seconds: Int) {
        if let active = activeWorkout, let timer = active.restTimer {
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            let newEndTime = timer.endTime + Int64(seconds * 1000)
            let newTimer: WatchRestTimer?
            if newEndTime <= nowMs {
                newTimer = nil
            } else {
                let remainingSec = Int((newEndTime - nowMs) / 1000)
                let newTotalSeconds = max(max(1, remainingSec), timer.totalSeconds + seconds)
                newTimer = WatchRestTimer(
                    endTime: newEndTime,
                    totalSeconds: newTotalSeconds,
                    nextExerciseName: timer.nextExerciseName,
                    nextSetNum: timer.nextSetNum,
                    isPrep: timer.isPrep,
                    nextTargetReps: timer.nextTargetReps,
                    nextTargetWeight: timer.nextTargetWeight
                )
            }

            activeWorkout = WatchActiveWorkoutState(
                name: active.name,
                startTime: active.startTime,
                exercises: active.exercises,
                currentExerciseIndex: active.currentExerciseIndex,
                elapsedSeconds: active.elapsedSeconds,
                paused: active.paused,
                restTimer: newTimer,
                postponed: active.postponed
            )
        }

        if !isLocalWorkout {
            sendToiPhone(["action": "adjustRestTimer", "seconds": seconds])
        }
    }

    func completeWorkout(rpe: Int, notes: String) {
        if let active = activeWorkout {
            cache.recordCompletedWorkoutPerformance(active)
        }
        if isLocalWorkout {
            completeLocalWorkout(rpe: rpe, notes: notes)
        } else {
            sendToiPhone([
                "action": "completeWorkout",
                "rpe": rpe,
                "notes": notes
            ])
        }
    }

    func cancelWorkout() {
        if isLocalWorkout {
            cancelWorkoutLocal()
        } else {
            sendToiPhone(["action": "cancelWorkout"])
        }
    }

    func postponeWorkout() {
        if isLocalWorkout {
            postponeWorkoutLocal()
        } else {
            sendToiPhone(["action": "postponeWorkout"])
        }
    }

    func resumeWorkout() {
        if isLocalWorkout {
            resumeWorkoutLocal()
        } else {
            sendToiPhone(["action": "resumeWorkout"])
        }
    }

    func togglePause(currentlyPaused: Bool) {
        if isLocalWorkout {
            togglePauseLocal(currentlyPaused: currentlyPaused)
        } else {
            // Optimistic Update
            if var current = self.activeWorkout {
                current.paused = !currentlyPaused
                self.activeWorkout = current
            }
            sendToiPhone(["action": "togglePause", "paused": !currentlyPaused])
        }
    }

    func changeExercise(to index: Int) {
        if isLocalWorkout {
            changeExerciseLocal(to: index)
        } else {
            // Optimistic Update
            if var current = self.activeWorkout, index >= 0 && index < current.exercises.count {
                current.currentExerciseIndex = index
                self.activeWorkout = current
            }
            sendToiPhone(["action": "changeExercise", "exerciseIndex": index])
        }
    }

    func requestSync() {
        let now = Date()
        // Throttle sync requests if called again within 3 seconds
        guard now.timeIntervalSince(lastSyncRequestTime) > 3.0 else { return }
        lastSyncRequestTime = now

        // Check if we have cached data before requesting full sync
        let hasCachedData = !routines.isEmpty || !library.isEmpty || !planner.isEmpty
        
        DispatchQueue.main.async {
            // Only show full-screen loading UI if there is NO cached data at all
            if !hasCachedData {
                self.isSyncing = true
                // Timeout to prevent infinite loading if iPhone doesn't respond
                DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
                    if self.isSyncing {
                        WatchLogger.connectivity.warning("Sync timeout - iPhone did not respond")
                        self.isSyncing = false
                    }
                }
            }
        }
        
        // If we have cached data, request background sync
        // Otherwise request full initial sync
        if hasCachedData {
            sendToiPhone([
                "action": "requestSync",
                "hasCachedData": true
            ])
        } else {
            sendToiPhone([
                "action": "requestSync",
                "hasCachedData": false
            ])
        }
    }

    private func localTodayString(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func applyIncomingWater(_ data: [String: Any], syncCloudOnTarget: Bool) {
        let todayStr = localTodayString()

        if let waterIntakeTarget = data["waterIntakeTarget"] as? Int, waterIntakeTarget > 0 {
            self.waterIntakeTarget = waterIntakeTarget
            self.cache.setWaterIntakeTarget(waterIntakeTarget)
            if syncCloudOnTarget {
                self.cloudBackup.syncToCloud()
            }
        }

        guard let incomingCurrent = data["waterIntakeCurrent"] as? Int else { return }
        let incomingDate = data["waterIntakeDate"] as? String ?? ""
        let incomingUpdatedAtMs = (data["waterUpdatedAtMs"] as? NSNumber)?.int64Value ?? 0

        // Never apply water from a previous day onto today.
        if !incomingDate.isEmpty && incomingDate != todayStr {
            return
        }

        let localDate = self.cache.getWaterDate()
        let localUpdatedAtMs = self.cache.getWaterUpdatedAtMs()
        if localDate == todayStr && incomingUpdatedAtMs > 0 && incomingUpdatedAtMs < localUpdatedAtMs {
            // Stale applicationContext or delayed message: keep the newer local Watch value.
            return
        }

        let effectiveTs = incomingUpdatedAtMs > 0
            ? incomingUpdatedAtMs
            : Int64(Date().timeIntervalSince1970 * 1000)

        self.waterIntakeCurrent = max(0, incomingCurrent)
        self.cache.setWaterIntakeCurrent(max(0, incomingCurrent))
        self.cache.setWaterDate(todayStr)
        self.cache.setWaterUpdatedAtMs(effectiveTs)
    }

    func updateWaterIntake(newAmountMl: Int) {
        checkAndResetDailyWater()
        let safeAmount = max(0, newAmountMl)
        let todayStr = localTodayString()
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let effectiveTs = max(nowMs, cache.getWaterUpdatedAtMs() + 1)

        self.waterIntakeCurrent = safeAmount
        cache.setWaterIntakeCurrent(safeAmount)
        cache.setWaterDate(todayStr)
        cache.setWaterUpdatedAtMs(effectiveTs)
        
        self.cache.scheduleWidgetReload(immediate: false)
        
        sendToiPhone([
            "action": "updateWaterIntake",
            "waterIntakeMl": safeAmount,
            "waterIntakeDate": todayStr,
            "waterUpdatedAtMs": effectiveTs
        ])
    }

    func checkAndResetDailyWater() {
        let todayStr = localTodayString()
        let savedDate = cache.getWaterDate()

        if savedDate.isEmpty {
            cache.setWaterDate(todayStr)
            return
        }

        if savedDate != todayStr {
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            self.waterIntakeCurrent = 0
            cache.setWaterIntakeCurrent(0)
            cache.setWaterDate(todayStr)
            cache.setWaterUpdatedAtMs(nowMs)
            self.cache.scheduleWidgetReload(immediate: false)
        }
    }

    func sendHealthMetrics(heartRate: Double, calories: Double) {
        // Store pending values
        self.pendingHeartRate = heartRate
        self.pendingCalories = calories
        
        // Cancel existing timer
        healthMetricsDebounceTimer?.invalidate()
        
        // Set new timer with 1.5 second debounce
        healthMetricsDebounceTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            if let hr = self.pendingHeartRate, let cal = self.pendingCalories {
                self.sendToiPhone([
                    "action": "updateHealthMetrics",
                    "heartRate": hr,
                    "activeCalories": cal
                ])
                self.pendingHeartRate = nil
                self.pendingCalories = nil
            }
        }
    }

    private func sendToiPhone(_ message: [String: Any]) {
        guard let session = session else { return }
        
        // Determine message priority
        let priority = determinePriority(for: message)
        
        // Critical and high priority messages are sent immediately
        if priority == .critical || priority == .high {
            sendImmediate(message: message, session: session)
        } else {
            // Normal and low priority messages go through queue
            enqueueMessage(message: message, priority: priority)
        }
    }
    
    private func determinePriority(for message: [String: Any]) -> MessagePriority {
        guard let action = message["action"] as? String else { return .normal }
        
        switch action {
        case "startWorkout", "completeWorkout", "cancelWorkout", "postponeWorkout", "resumeWorkout":
            return .critical
        case "toggleSet", "updateCardio", "updateFailure", "updateActiveWorkout", "skipRest", "adjustRestTimer", "changeExercise", "updateExerciseWeightReps", "updateExerciseSetWeightReps", "addDropSet", "addExtraSet", "swapExercise":
            return .high
        case "updateHealthMetrics", "updateWaterIntake":
            return .normal
        case "updateRoutines", "updateLibrary", "updatePlanner", "requestSync":
            return .low
        default:
            return .normal
        }
    }
    
    private func sendImmediate(message: [String: Any], session: WCSession) {
        // From watchOS to iOS, we should ALWAYS try sendMessage first because it wakes up 
        // the iOS app in the background. If we only check session.isReachable, it will be false 
        // when the iPhone is locked, causing us to fallback to transferUserInfo (which queues silently).
        session.sendMessage(message, replyHandler: nil) { error in
            WatchLogger.connectivity.warning("sendMessage failed (\(error.localizedDescription)) – retrying via transferUserInfo")
            DispatchQueue.global().async {
                session.transferUserInfo(message)
            }
        }
    }
    
    private func enqueueMessage(message: [String: Any], priority: MessagePriority) {
        messageQueue.append((message, priority))
        messageQueue.sort { $0.priority.rawValue < $1.priority.rawValue }
        
        if !isProcessingQueue {
            processMessageQueue()
        }
    }
    
    private func processMessageQueue() {
        guard !messageQueue.isEmpty else {
            isProcessingQueue = false
            return
        }
        
        isProcessingQueue = true
        let (message, _) = messageQueue.removeFirst()
        
        guard let session = session else {
            // Continue processing next message
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.processMessageQueue()
            }
            return
        }
        
        sendImmediate(message: message, session: session)
        
        // Process next message after short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.processMessageQueue()
        }
    }

    // MARK: - Local Workout Implementations (Delegated to WatchLocalWorkoutManager)

    private func toggleSetLocal(exerciseIndex: Int, setIndex: Int, isDone: Bool, isFailure: Bool, failureRep: Int?, distance: Double?, duration: Int?) {
        guard let active = activeWorkout else { return }
        guard exerciseIndex < active.exercises.count else { return }
        var exercises = active.exercises
        let ex = exercises[exerciseIndex]
        
        var setsState = ex.setsState
        if setIndex < setsState.count {
            setsState[setIndex] = isDone
        }
        
        var failureReport = ex.failureReport
        if setIndex < failureReport.count {
            failureReport[setIndex] = isFailure
        }
        
        var failureReps = ex.failureReps
        if setIndex < failureReps.count {
            failureReps[setIndex] = failureRep
        }
        
        var performedCardios = ex.performedCardios
        if setIndex < performedCardios.count {
            if let dist = distance, let dur = duration {
                performedCardios[setIndex] = WatchPerformedCardio(distanceKm: dist, durationSeconds: dur)
            } else if distance != nil || duration != nil {
                performedCardios[setIndex] = WatchPerformedCardio(distanceKm: distance ?? 0.0, durationSeconds: duration ?? 0)
            }
        }
        
        let updatedEx = WatchActiveExercise(
            name: ex.name,
            muscle: ex.muscle,
            sets: ex.sets,
            reps: ex.reps,
            rest: ex.rest,
            weight: ex.weight,
            setsState: setsState,
            measurementType: ex.measurementType,
            executionType: ex.executionType,
            performedCardios: performedCardios,
            failureReport: failureReport,
            failureReps: failureReps,
            isStationary: ex.isStationary,
            instanceId: ex.instanceId,
            weightsPerSet: ex.weightsPerSet,
            repsPerSet: ex.repsPerSet,
            setTypes: ex.setTypes,
            supersetId: ex.supersetId,
            supersetNoRest: ex.supersetNoRest
        )
        exercises[exerciseIndex] = updatedEx
        
        let wasDone = setIndex < ex.setsState.count ? ex.setsState[setIndex] : false
        let isTransitionToDone = !wasDone && isDone
        
        var restTimer = active.restTimer
        var currentExIdx = active.currentExerciseIndex
        func isWarmupSet(_ exercise: WatchActiveExercise, _ sIdx: Int) -> Bool {
            guard let types = exercise.setTypes, sIdx >= 0 && sIdx < types.count else { return false }
            return types[sIdx].uppercased() == "W"
        }
        func phaseOrdinal(_ exercise: WatchActiveExercise, _ sIdx: Int) -> Int {
            let targetW = isWarmupSet(exercise, sIdx)
            var ord = 0
            for i in 0..<min(sIdx, exercise.setsState.count) {
                if isWarmupSet(exercise, i) == targetW { ord += 1 }
            }
            return ord
        }
        func setIndexForPhase(_ exercise: WatchActiveExercise, isWarmup: Bool, ordinal: Int) -> Int? {
            var ord = 0
            for i in 0..<exercise.setsState.count {
                if isWarmupSet(exercise, i) == isWarmup {
                    if ord == ordinal { return i }
                    ord += 1
                }
            }
            return nil
        }

        let completedIsWarmup = isWarmupSet(ex, setIndex)
        let baseRest = isFailure ? (ex.rest + 30) : ex.rest
        let restDuration = completedIsWarmup && baseRest > 0 ? max(15, Int((Double(baseRest) * 0.5).rounded())) : baseRest

        // Contiguous Bi-set / Superset group around exerciseIndex
        var supersetIndices: [Int] = [exerciseIndex]
        if let supId = ex.supersetId, !supId.isEmpty {
            var start = exerciseIndex
            while start > 0 && exercises[start - 1].supersetId == supId {
                start -= 1
            }
            var end = exerciseIndex
            while end + 1 < exercises.count && exercises[end + 1].supersetId == supId {
                end += 1
            }
            supersetIndices = Array(start...end)
        }
        let isInSuperset = supersetIndices.count > 1
        let groupNoRest = isInSuperset && supersetIndices.contains(where: { exercises[$0].supersetNoRest == true })

        if isTransitionToDone && isInSuperset {
            // 1. Look for uncompleted partner on the same phase & round (warmup->warmup, working->working)
            let ord = phaseOrdinal(ex, setIndex)
            var partnerIdx: Int? = nil
            for idx in supersetIndices where idx > exerciseIndex {
                if let pSet = setIndexForPhase(exercises[idx], isWarmup: completedIsWarmup, ordinal: ord),
                   pSet < exercises[idx].setsState.count && !exercises[idx].setsState[pSet] {
                    partnerIdx = idx
                    break
                }
            }
            if partnerIdx == nil {
                for idx in supersetIndices where idx < exerciseIndex {
                    if let pSet = setIndexForPhase(exercises[idx], isWarmup: completedIsWarmup, ordinal: ord),
                       pSet < exercises[idx].setsState.count && !exercises[idx].setsState[pSet] {
                        partnerIdx = idx
                        break
                    }
                }
            }

            if let pIdx = partnerIdx {
                // Direct switch to Bi-set partner with no rest
                currentExIdx = pIdx
                restTimer = nil
                #if os(watchOS)
                WKInterfaceDevice.current().play(.directionUp)
                #endif
            } else {
                // Look for pending warmups first, then any pending set in the Bi-set
                var nextRound: (exIdx: Int, setIdx: Int)? = nil
                for gIdx in supersetIndices {
                    for s in 0..<exercises[gIdx].setsState.count where !exercises[gIdx].setsState[s] && isWarmupSet(exercises[gIdx], s) {
                        nextRound = (gIdx, s)
                        break
                    }
                    if nextRound != nil { break }
                }
                if nextRound == nil {
                    for gIdx in supersetIndices {
                        if let s = exercises[gIdx].setsState.firstIndex(of: false) {
                            nextRound = (gIdx, s)
                            break
                        }
                    }
                }

                if let nr = nextRound {
                    // Finished round — back to first exercise in the Bi-set
                    let nextEx = exercises[nr.exIdx]
                    currentExIdx = nr.exIdx
                    if restDuration > 0 && !groupNoRest {
                        let endTime = Int64(Date().timeIntervalSince1970 * 1000) + Int64(restDuration * 1000)
                        restTimer = WatchRestTimer(
                            endTime: endTime,
                            totalSeconds: restDuration,
                            nextExerciseName: nextEx.name,
                            nextSetNum: nr.setIdx + 1,
                            isPrep: false,
                            nextTargetReps: nextEx.repsForSet(nr.setIdx),
                            nextTargetWeight: nextEx.weightForSet(nr.setIdx)
                        )
                    } else {
                        restTimer = nil
                        #if os(watchOS)
                        WKInterfaceDevice.current().play(.directionUp)
                        #endif
                    }
                } else {
                    // Whole Bi-set finished — advance outside group
                    let lastInGroup = supersetIndices.last ?? exerciseIndex
                    if lastInGroup + 1 < exercises.count {
                        let nextEx = exercises[lastInGroup + 1]
                        currentExIdx = lastInGroup + 1
                        if restDuration > 0 {
                            let endTime = Int64(Date().timeIntervalSince1970 * 1000) + Int64(restDuration * 1000)
                            restTimer = WatchRestTimer(
                                endTime: endTime,
                                totalSeconds: restDuration,
                                nextExerciseName: nextEx.name,
                                nextSetNum: 1,
                                isPrep: false,
                                nextTargetReps: nextEx.repsForSet(0),
                                nextTargetWeight: nextEx.weightForSet(0)
                            )
                        } else {
                            restTimer = nil
                        }
                    } else {
                        restTimer = nil
                    }
                }
            }
        } else if isTransitionToDone {
            let nextSetNum = setIndex + 2
            if restDuration > 0 {
                if nextSetNum <= ex.sets {
                    let nextIdx = nextSetNum - 1
                    let endTime = Int64(Date().timeIntervalSince1970 * 1000) + Int64(restDuration * 1000)
                    restTimer = WatchRestTimer(
                        endTime: endTime,
                        totalSeconds: restDuration,
                        nextExerciseName: ex.name,
                        nextSetNum: nextSetNum,
                        isPrep: false,
                        nextTargetReps: updatedEx.repsForSet(nextIdx),
                        nextTargetWeight: updatedEx.weightForSet(nextIdx)
                    )
                } else if exerciseIndex + 1 < exercises.count {
                    let nextEx = exercises[exerciseIndex + 1]
                    let endTime = Int64(Date().timeIntervalSince1970 * 1000) + Int64(restDuration * 1000)
                    restTimer = WatchRestTimer(
                        endTime: endTime,
                        totalSeconds: restDuration,
                        nextExerciseName: nextEx.name,
                        nextSetNum: 1,
                        isPrep: false,
                        nextTargetReps: nextEx.repsForSet(0),
                        nextTargetWeight: nextEx.weightForSet(0)
                    )
                }
            }
            if isDone && setsState.allSatisfy({ $0 }) {
                if currentExIdx + 1 < exercises.count {
                    currentExIdx += 1
                }
            }
        } else if !isDone {
            restTimer = nil
        }
        
        let elapsed = max(0, Int(clamping: Int64(Date().timeIntervalSince1970) - (active.startTime / 1000)))
        
        activeWorkout = WatchActiveWorkoutState(
            name: active.name,
            startTime: active.startTime,
            exercises: exercises,
            currentExerciseIndex: currentExIdx,
            elapsedSeconds: elapsed,
            paused: active.paused,
            restTimer: restTimer,
            postponed: active.postponed
        )

        // Mirror the updated state to iPhone via transferUserInfo so the iOS side
        // stays in sync even while we're in local/offline mode.
        // Use differential update with debounce to reduce bandwidth
        if isLocalWorkout {
            if let updatedActive = activeWorkout {
                let currentHash = generateWorkoutHash(updatedActive)
                
                // Only send if state changed significantly
                if currentHash != lastSentWorkoutHash {
                    lastSentWorkoutHash = currentHash
                    
                    // Debounce workout updates to avoid excessive messages
                    workoutUpdateDebounceTimer?.invalidate()
                    workoutUpdateDebounceTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in
                        guard let self = self else { return }
                        if let data = try? JSONEncoder().encode(updatedActive),
                           let json = String(data: data, encoding: .utf8),
                           let sess = self.session {
                            sess.transferUserInfo([
                                "action": "updateActiveWorkout",
                                "activeWorkout": json
                            ])
                        }
                    }
                }
            }
        }
    }
    
    private func generateWorkoutHash(_ workout: WatchActiveWorkoutState) -> String {
        // Create a hash of the workout state excluding frequently changing fields
        let hashString = "\(workout.name)|\(workout.startTime)|\(workout.currentExerciseIndex)|\(workout.paused)|\(workout.postponed)"
        
        // Include exercise states (setsState, weight, reps, weightsPerSet, repsPerSet)
        var exerciseStates: [String] = []
        for ex in workout.exercises {
            let wpsStr = ex.weightsPerSet?.map { String(format: "%.1f", $0) }.joined(separator: ":") ?? ""
            let rpsStr = ex.repsPerSet?.map { String($0) }.joined(separator: ":") ?? ""
            let exState = "\(ex.setsState.hashValue)|\(ex.weight)|\(ex.reps)|\(wpsStr)|\(rpsStr)|\(ex.failureReport.hashValue)"
            exerciseStates.append(exState)
        }
        
        return "\(hashString)|\(exerciseStates.joined(separator: ","))"
    }

    private func updateExerciseWeightRepsLocal(exerciseIndex: Int, weight: Double, reps: Int) {
        guard let active = activeWorkout else { return }
        guard exerciseIndex < active.exercises.count else { return }
        var exercises = active.exercises
        let ex = exercises[exerciseIndex]
        
        let updatedEx = WatchActiveExercise(
            name: ex.name,
            muscle: ex.muscle,
            sets: ex.sets,
            reps: reps,
            rest: ex.rest,
            weight: weight,
            setsState: ex.setsState,
            measurementType: ex.measurementType,
            executionType: ex.executionType,
            performedCardios: ex.performedCardios,
            failureReport: ex.failureReport,
            failureReps: ex.failureReps,
            isStationary: ex.isStationary,
            instanceId: ex.instanceId,
            weightsPerSet: ex.weightsPerSet != nil ? Array(repeating: weight, count: ex.sets) : nil,
            repsPerSet: ex.repsPerSet != nil ? Array(repeating: reps, count: ex.sets) : nil
        )
        exercises[exerciseIndex] = updatedEx
        
        let elapsed = max(0, Int(clamping: Int64(Date().timeIntervalSince1970) - (active.startTime / 1000)))
        
        activeWorkout = WatchActiveWorkoutState(
            name: active.name,
            startTime: active.startTime,
            exercises: exercises,
            currentExerciseIndex: active.currentExerciseIndex,
            elapsedSeconds: elapsed,
            paused: active.paused,
            restTimer: active.restTimer,
            postponed: active.postponed
        )
    }

    private func updateExerciseSetWeightRepsLocal(exerciseIndex: Int, setIndex: Int, weight: Double, reps: Int) {
        guard let active = activeWorkout else { return }
        guard exerciseIndex >= 0 && exerciseIndex < active.exercises.count else { return }
        var exercises = active.exercises
        let ex = exercises[exerciseIndex]
        guard setIndex >= 0 && setIndex < ex.sets else { return }

        var wps = ex.weightsPerSet ?? Array(repeating: ex.weight, count: ex.sets)
        while wps.count < ex.sets { wps.append(ex.weight) }
        wps[setIndex] = weight

        var rps = ex.repsPerSet ?? Array(repeating: ex.reps, count: ex.sets)
        while rps.count < ex.sets { rps.append(ex.reps) }
        rps[setIndex] = reps

        let updatedEx = WatchActiveExercise(
            name: ex.name,
            muscle: ex.muscle,
            sets: ex.sets,
            reps: setIndex == 0 ? reps : ex.reps,
            rest: ex.rest,
            weight: setIndex == 0 ? weight : ex.weight,
            setsState: ex.setsState,
            measurementType: ex.measurementType,
            executionType: ex.executionType,
            performedCardios: ex.performedCardios,
            failureReport: ex.failureReport,
            failureReps: ex.failureReps,
            isStationary: ex.isStationary,
            instanceId: ex.instanceId,
            weightsPerSet: wps,
            repsPerSet: rps
        )
        exercises[exerciseIndex] = updatedEx

        let elapsed = max(0, Int(clamping: Int64(Date().timeIntervalSince1970) - (active.startTime / 1000)))

        activeWorkout = WatchActiveWorkoutState(
            name: active.name,
            startTime: active.startTime,
            exercises: exercises,
            currentExerciseIndex: active.currentExerciseIndex,
            elapsedSeconds: elapsed,
            paused: active.paused,
            restTimer: active.restTimer,
            postponed: active.postponed
        )
    }

    private func skipRestLocal() {
        guard let active = activeWorkout else { return }
        
        let elapsed = max(0, Int(clamping: Int64(Date().timeIntervalSince1970) - (active.startTime / 1000)))
        
        activeWorkout = WatchActiveWorkoutState(
            name: active.name,
            startTime: active.startTime,
            exercises: active.exercises,
            currentExerciseIndex: active.currentExerciseIndex,
            elapsedSeconds: elapsed,
            paused: active.paused,
            restTimer: nil,
            postponed: active.postponed
        )
    }

    private func completeLocalWorkout(rpe: Int = 8, notes: String = "Treino concluído em modo offline via Apple Watch") {
        guard let active = activeWorkout else { return }
        
        let now = Date()
        let duration = max(0, Int(Date().timeIntervalSince1970 - Double(active.startTime / 1000)))
        
        var totalSets = 0
        var completedSets = 0
        var totalWeightVolume = 0.0
        
        var exercisesJson: [[String: Any]] = []
        
        for ex in active.exercises {
            let done = ex.setsState.filter { $0 }.count
            totalSets += ex.sets
            completedSets += done
            
            let isCardio = ex.isCardio
            var finalWeight = ex.weight
            var finalReps = ex.reps
            var loggedWeights: [Double] = []
            var loggedReps: [Int] = []
            
            var performedCardiosJson: [Any] = []
            for pc in ex.performedCardios {
                if let card = pc {
                    performedCardiosJson.append([
                        "distanceKm": card.distanceKm,
                        "durationSeconds": card.durationSeconds
                    ])
                } else {
                    performedCardiosJson.append(NSNull())
                }
            }
            
            if isCardio {
                let completedList = ex.performedCardios.compactMap { $0 }
                if !completedList.isEmpty {
                    let totalDist = completedList.reduce(0.0) { $0 + $1.distanceKm }
                    let totalDurMin = completedList.reduce(0) { $0 + ($1.durationSeconds / 60) }
                    finalWeight = totalDist / Double(completedList.count)
                    finalReps = totalDurMin / completedList.count
                }
            } else {
                var bestW = -1.0
                var bestR = 0
                for i in 0..<ex.sets {
                    let isSetDone = i < ex.setsState.count && ex.setsState[i]
                    let w = ex.weightForSet(i)
                    let plannedR = ex.repsForSet(i)
                    let isFail = i < ex.failureReport.count && ex.failureReport[i]
                    let failR = i < ex.failureReps.count ? ex.failureReps[i] : nil
                    let actualR = (isFail && (failR ?? 0) > 0) ? failR! : plannedR
                    if isSetDone {
                        loggedWeights.append(w)
                        loggedReps.append(actualR)
                        totalWeightVolume += w * Double(actualR)
                        if w > bestW || (w == bestW && actualR > bestR) {
                            bestW = w
                            bestR = actualR
                        }
                    } else {
                        loggedWeights.append(0.0)
                        loggedReps.append(0)
                    }
                }
                if bestW >= 0 {
                    finalWeight = bestW
                    finalReps = bestR
                }
            }
            
            var failureRepsJson: [Any] = []
            for rep in ex.failureReps {
                if let r = rep {
                    failureRepsJson.append(r)
                } else {
                    failureRepsJson.append(NSNull())
                }
            }
            
            var exJson: [String: Any] = [
                "name": ex.name,
                "muscle": ex.muscle,
                "sets": ex.sets,
                "completedSets": done,
                "reps": finalReps,
                "weight": finalWeight,
                "performedCardios": performedCardiosJson,
                "rpe": rpe,
                "failureReport": ex.failureReport,
                "failureReps": failureRepsJson,
                "executionType": ex.executionType ?? ""
            ]
            if !isCardio {
                exJson["weightsPerSet"] = loggedWeights
                exJson["repsPerSet"] = loggedReps
            }
            exercisesJson.append(exJson)
        }
        
        let isoFormatter = ISO8601DateFormatter()
        let dateStr = isoFormatter.string(from: now)
        
        let workoutLogJson: [String: Any] = [
            "id": "watch-log-\(Int64(now.timeIntervalSince1970 * 1000))-\(UUID().uuidString.prefix(6))",
            "name": active.name,
            "date": dateStr,
            "duration": duration,
            "completedSets": completedSets,
            "totalSets": totalSets,
            "totalWeight": totalWeightVolume,
            "rpe": rpe,
            "notes": notes,
            "exercises": exercisesJson
        ]
        
        saveOfflineWorkoutToCache(workoutLogJson)
        localWorkoutManager.addToOfflineQueue(workout: active)
        localWorkoutManager.clearLocalWorkout()
        
        self.activeWorkout = nil
        isLocalWorkout = false
        awaitingPhoneStartSince = nil
        
        WorkoutManager.shared.endWorkout(save: true)
        
        syncOfflineWorkouts()
    }

    private func cancelWorkoutLocal() {
        localWorkoutManager.clearLocalWorkout()
        activeWorkout = nil
        isLocalWorkout = false
        awaitingPhoneStartSince = nil
        WorkoutManager.shared.endWorkout(save: false)
    }

    private func postponeWorkoutLocal() {
        guard var active = activeWorkout else { return }
        
        let elapsed = max(0, Int(clamping: Int64(Date().timeIntervalSince1970) - (active.startTime / 1000)))
        
        activeWorkout = WatchActiveWorkoutState(
            name: active.name,
            startTime: active.startTime,
            exercises: active.exercises,
            currentExerciseIndex: active.currentExerciseIndex,
            elapsedSeconds: elapsed,
            paused: active.paused,
            restTimer: active.restTimer,
            postponed: true
        )
        
        WorkoutManager.shared.endWorkout(save: true)
    }

    private func resumeWorkoutLocal() {
        guard var active = activeWorkout else { return }
        
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let startTime = now - Int64(active.elapsedSeconds * 1000)
        
        activeWorkout = WatchActiveWorkoutState(
            name: active.name,
            startTime: startTime,
            exercises: active.exercises,
            currentExerciseIndex: active.currentExerciseIndex,
            elapsedSeconds: active.elapsedSeconds,
            paused: active.paused,
            restTimer: active.restTimer,
            postponed: false
        )
        
        WorkoutManager.shared.startWorkout()
    }

    private func togglePauseLocal(currentlyPaused: Bool) {
        guard var active = activeWorkout else { return }
        
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let elapsed = max(0, Int(clamping: Int64(Date().timeIntervalSince1970) - (active.startTime / 1000)))
        
        let newPaused = !currentlyPaused
        let newStartTime = newPaused ? active.startTime : (now - Int64(elapsed * 1000))
        
        activeWorkout = WatchActiveWorkoutState(
            name: active.name,
            startTime: newStartTime,
            exercises: active.exercises,
            currentExerciseIndex: active.currentExerciseIndex,
            elapsedSeconds: elapsed,
            paused: newPaused,
            restTimer: active.restTimer,
            postponed: active.postponed
        )
        
        if newPaused {
            WorkoutManager.shared.pauseWorkout()
        } else {
            WorkoutManager.shared.resumeWorkout()
        }
    }

    private func changeExerciseLocal(to index: Int) {
        guard var active = activeWorkout else { return }
        guard index >= 0 && index < active.exercises.count else { return }
        
        let elapsed = max(0, Int(clamping: Int64(Date().timeIntervalSince1970) - (active.startTime / 1000)))
        
        activeWorkout = WatchActiveWorkoutState(
            name: active.name,
            startTime: active.startTime,
            exercises: active.exercises,
            currentExerciseIndex: index,
            elapsedSeconds: elapsed,
            paused: active.paused,
            restTimer: active.restTimer,
            postponed: active.postponed
        )
    }

    private func migrateLegacyOfflineCacheIfNeeded() {
        let defaults = (UserDefaults(suiteName: "group.com.vicente.losmooscles") ?? UserDefaults.standard)
        guard defaults.array(forKey: pendingOfflineCacheKey) == nil,
              let legacy = defaults.array(forKey: "offline_workout_cache") as? [[String: Any]],
              !legacy.isEmpty else { return }
        defaults.set(legacy, forKey: pendingOfflineCacheKey)
        defaults.removeObject(forKey: "offline_workout_cache")
    }

    private func saveOfflineWorkoutToCache(_ workout: [String: Any]) {
        migrateLegacyOfflineCacheIfNeeded()
        let defaults = (UserDefaults(suiteName: "group.com.vicente.losmooscles") ?? UserDefaults.standard)
        var cachedWorkouts = defaults.array(forKey: pendingOfflineCacheKey) as? [[String: Any]] ?? []
        cachedWorkouts.append(workout)
        defaults.set(cachedWorkouts, forKey: pendingOfflineCacheKey)
        WatchLogger.connectivity.info("Saved offline workout \(workout["id"] as? String ?? "unknown") pending sync")
    }

    private func removeAcknowledgedOfflineWorkout(workoutId: String) {
        let defaults = (UserDefaults(suiteName: "group.com.vicente.losmooscles") ?? UserDefaults.standard)
        guard var cached = defaults.array(forKey: pendingOfflineCacheKey) as? [[String: Any]] else { return }
        let before = cached.count
        cached.removeAll { ($0["id"] as? String) == workoutId }
        if cached.count != before {
            defaults.set(cached, forKey: pendingOfflineCacheKey)
            WatchLogger.connectivity.info("Removed acknowledged offline workout \(workoutId)")
        }
        localWorkoutManager.markAsSynced(workoutId: workoutId)
        localWorkoutManager.clearSyncedWorkouts()
    }

    func syncOfflineWorkouts() {
        migrateLegacyOfflineCacheIfNeeded()
        let pendingWorkouts = localWorkoutManager.getPendingSyncWorkouts()
        guard !pendingWorkouts.isEmpty else { return }
        guard let session = session else { return }

        WatchLogger.connectivity.info("Attempting to sync \(pendingWorkouts.count) pending offline workouts")
        for item in pendingWorkouts {
            let message: [String: Any] = [
                "action": "syncOfflineWorkout",
                "workoutId": item.id,
                "workoutData": try? item.workoutData.toJSON()
            ]
            session.transferUserInfo(message)
        }
    }
}
