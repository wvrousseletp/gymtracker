import Foundation
import os.log
import WidgetKit

class WatchDataCache {
    static let shared = WatchDataCache()
    
    let userDefaults: UserDefaults
    private let cacheQueue = DispatchQueue(label: "com.losmooscles.watch.cache", qos: .utility)
    
    // In-memory cache with debouncing
    private var memoryCache: [String: Any] = [:]
    private var pendingWrites: [String: Any] = [:]
    private var debounceWorkItem: DispatchWorkItem?
    
    private init() {
        // Try to use app group UserDefaults, fall back to standard if it fails
        if let suiteDefaults = UserDefaults(suiteName: "group.com.vicente.losmooscles") {
            self.userDefaults = suiteDefaults
        } else {
            print("[WatchDataCache] App group not available, using standard UserDefaults")
            self.userDefaults = UserDefaults.standard
        }
    }
    
    // MARK: - Public API
    
    func getRoutines() -> [WatchRoutine] {
        if let cached = memoryCache["routines"] as? [WatchRoutine] {
            return cached
        }
        
        guard let jsonString = userDefaults.string(forKey: "cached_routines"),
              let jsonData = jsonString.data(using: .utf8) else {
            return []
        }
        
        do {
            let routines = try JSONDecoder().decode([WatchRoutine].self, from: jsonData)
            memoryCache["routines"] = routines
            return routines
        } catch {
            os_log("Failed to decode routines: %{public}@", log: OSLog(subsystem: "com.losmooscles.watch", category: "Cache"), type: .error, error.localizedDescription)
            return []
        }
    }
    
    func setRoutines(_ routines: [WatchRoutine]) {
        memoryCache["routines"] = routines
        if let data = try? JSONEncoder().encode(routines),
           let str = String(data: data, encoding: .utf8) {
            scheduleWrite(key: "cached_routines", value: str)
        }
    }
    
    func getLibrary() -> [WatchLibraryExercise] {
        if let cached = memoryCache["library"] as? [WatchLibraryExercise] {
            return cached
        }
        
        guard let jsonString = userDefaults.string(forKey: "cached_library"),
              let jsonData = jsonString.data(using: .utf8) else {
            return []
        }
        
        do {
            let library = try JSONDecoder().decode([WatchLibraryExercise].self, from: jsonData)
            memoryCache["library"] = library
            return library
        } catch {
            os_log("Failed to decode library: %{public}@", log: OSLog(subsystem: "com.losmooscles.watch", category: "Cache"), type: .error, error.localizedDescription)
            return []
        }
    }
    
    func setLibrary(_ library: [WatchLibraryExercise]) {
        memoryCache["library"] = library
        if let data = try? JSONEncoder().encode(library),
           let str = String(data: data, encoding: .utf8) {
            scheduleWrite(key: "cached_library", value: str)
        }
    }
    
    func getPlanner() -> [String: [String]] {
        if let cached = memoryCache["planner"] as? [String: [String]] {
            return cached
        }
        
        guard let jsonString = userDefaults.string(forKey: "cached_planner"),
              let jsonData = jsonString.data(using: .utf8) else {
            return [:]
        }
        
        do {
            let planner = try JSONDecoder().decode([String: [String]].self, from: jsonData)
            memoryCache["planner"] = planner
            return planner
        } catch {
            os_log("Failed to decode planner: %{public}@", log: OSLog(subsystem: "com.losmooscles.watch", category: "Cache"), type: .error, error.localizedDescription)
            return [:]
        }
    }
    
    func setPlanner(_ planner: [String: [String]]) {
        memoryCache["planner"] = planner
        if let data = try? JSONEncoder().encode(planner),
           let str = String(data: data, encoding: .utf8) {
            scheduleWrite(key: "cached_planner", value: str)
        }
    }
    
    func getStreak() -> WatchStreak {
        if let cached = memoryCache["streak"] as? WatchStreak {
            return cached
        }
        
        guard let jsonString = userDefaults.string(forKey: "cached_streak"),
              let jsonData = jsonString.data(using: .utf8) else {
            return WatchStreak(currentWeekCount: 0, consecutiveWeeks: 0, lastWorkoutDate: "")
        }
        
        do {
            let streak = try JSONDecoder().decode(WatchStreak.self, from: jsonData)
            memoryCache["streak"] = streak
            return streak
        } catch {
            os_log("Failed to decode streak: %{public}@", log: OSLog(subsystem: "com.losmooscles.watch", category: "Cache"), type: .error, error.localizedDescription)
            return WatchStreak(currentWeekCount: 0, consecutiveWeeks: 0, lastWorkoutDate: "")
        }
    }
    
    func setStreak(_ streak: WatchStreak) {
        memoryCache["streak"] = streak
        if let data = try? JSONEncoder().encode(streak),
           let str = String(data: data, encoding: .utf8) {
            scheduleWrite(key: "cached_streak", value: str)
        }
    }
    
    func getWaterIntakeCurrent() -> Int {
        if let cached = memoryCache["water_current"] as? Int {
            return cached
        }
        return userDefaults.integer(forKey: "cached_water_intake")
    }
    
    func setWaterIntakeCurrent(_ value: Int) {
        memoryCache["water_current"] = value
        scheduleWrite(key: "cached_water_intake", value: value)
        scheduleWrite(key: "waterIntakeCurrent", value: value)
    }
    
    func getWaterIntakeTarget() -> Int {
        if let cached = memoryCache["water_target"] as? Int {
            return cached
        }
        let cached = userDefaults.integer(forKey: "cached_water_target")
        return cached > 0 ? cached : 2000
    }
    
    func setWaterIntakeTarget(_ value: Int) {
        memoryCache["water_target"] = value
        scheduleWrite(key: "cached_water_target", value: value)
        scheduleWrite(key: "waterIntakeTarget", value: value)
    }
    
    func getWaterDate() -> String {
        if let cached = memoryCache["water_date"] as? String {
            return cached
        }
        let stored = userDefaults.string(forKey: "cached_water_date")
            ?? userDefaults.string(forKey: "waterIntakeDate")
            ?? ""
        if !stored.isEmpty {
            memoryCache["water_date"] = stored
        }
        return stored
    }
    
    func setWaterDate(_ date: String) {
        memoryCache["water_date"] = date
        scheduleWrite(key: "cached_water_date", value: date)
        scheduleWrite(key: "waterIntakeDate", value: date)
    }

    func getWaterUpdatedAtMs() -> Int64 {
        if let cached = memoryCache["water_updated_at_ms"] as? Int64 {
            return cached
        }
        let stored = (userDefaults.object(forKey: "waterUpdatedAtMs") as? NSNumber)?.int64Value ?? 0
        memoryCache["water_updated_at_ms"] = stored
        return stored
    }

    func setWaterUpdatedAtMs(_ ts: Int64) {
        memoryCache["water_updated_at_ms"] = ts
        scheduleWrite(key: "waterUpdatedAtMs", value: ts)
    }
    
    func getLocalWorkoutState() -> WatchActiveWorkoutState? {
        guard let savedData = userDefaults.data(forKey: "local_workout_state") else {
            return nil
        }
        
        do {
            return try JSONDecoder().decode(WatchActiveWorkoutState.self, from: savedData)
        } catch {
            os_log("Failed to decode local workout: %{public}@", log: OSLog(subsystem: "com.losmooscles.watch", category: "Cache"), type: .error, error.localizedDescription)
            return nil
        }
    }
    
    func setLocalWorkoutState(_ state: WatchActiveWorkoutState?) {
        cacheQueue.async { [weak self] in
            guard let self = self else { return }
            self.pendingWrites.removeValue(forKey: "local_workout_state")
            if let state = state, let encoded = try? JSONEncoder().encode(state) {
                self.userDefaults.set(encoded, forKey: "local_workout_state")
            } else {
                self.userDefaults.removeObject(forKey: "local_workout_state")
            }
            DispatchQueue.main.async {
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
    
    func isLocalWorkout() -> Bool {
        return userDefaults.bool(forKey: "local_workout_is_local")
    }
    
    func setLocalWorkout(_ isLocal: Bool) {
        scheduleWrite(key: "local_workout_is_local", value: isLocal)
    }

    // MARK: - Last Performance & Volume History (for Watch progressive overload & summary comparison)

    func recordCompletedWorkoutPerformance(_ workout: WatchActiveWorkoutState) {
        var perfMap = (userDefaults.dictionary(forKey: "watch_last_exercise_perf") as? [String: [String: Double]]) ?? [:]
        var totalVolume: Double = 0

        for ex in workout.exercises where !ex.isCardio {
            var bestWeight: Double = 0
            var bestReps: Int = 0
            var hadCompletedSet = false

            for idx in 0..<ex.setsState.count where ex.setsState[idx] {
                hadCompletedSet = true
                let w = ex.weightForSet(idx)
                let r = ex.repsForSet(idx)
                totalVolume += w * Double(r)
                if w > bestWeight || (w == bestWeight && r > bestReps) {
                    bestWeight = w
                    bestReps = r
                }
            }

            if hadCompletedSet && (bestWeight > 0 || bestReps > 0) {
                let key = ex.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                perfMap[key] = ["weight": bestWeight, "reps": Double(bestReps)]
            }
        }

        userDefaults.set(perfMap, forKey: "watch_last_exercise_perf")

        if totalVolume > 0 {
            var volMap = (userDefaults.dictionary(forKey: "watch_last_workout_volume") as? [String: Double]) ?? [:]
            let routineKey = workout.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            volMap[routineKey] = totalVolume
            userDefaults.set(volMap, forKey: "watch_last_workout_volume")
        }
    }

    func getLastExercisePerformance(exerciseName: String) -> (weight: Double, reps: Int)? {
        let key = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let perfMap = userDefaults.dictionary(forKey: "watch_last_exercise_perf") as? [String: [String: Double]],
              let entry = perfMap[key],
              let w = entry["weight"],
              let r = entry["reps"],
              (w > 0 || r > 0) else {
            return nil
        }
        return (weight: w, reps: Int(r))
    }

    func getLastWorkoutVolume(routineName: String) -> Double? {
        let key = routineName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let volMap = userDefaults.dictionary(forKey: "watch_last_workout_volume") as? [String: Double],
              let vol = volMap[key], vol > 0 else {
            return nil
        }
        return vol
    }

    func seedExercisePerformanceFromRoutines(_ routines: [WatchRoutine], library: [WatchLibraryExercise]) {
        var perfMap = (userDefaults.dictionary(forKey: "watch_last_exercise_perf") as? [String: [String: Double]]) ?? [:]
        var changed = false
        let libById = Dictionary(uniqueKeysWithValues: library.map { ($0.id, $0) })

        for routine in routines {
            for ex in routine.exercises {
                guard let resolvedName = libById[ex.exerciseId]?.name else { continue }
                let key = resolvedName.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).lowercased()
                guard !key.isEmpty, perfMap[key] == nil, (ex.weight > 0 || ex.reps > 0) else { continue }
                perfMap[key] = ["weight": ex.weight, "reps": Double(ex.reps)]
                changed = true
            }
        }

        if changed {
            userDefaults.set(perfMap, forKey: "watch_last_exercise_perf")
        }
    }
    
    // MARK: - Private Methods
    
    private func scheduleWrite(key: String, value: Any?) {
        cacheQueue.async { [weak self] in
            guard let self = self else { return }
            // Use NSNull() sentinel so nil values actually trigger removeObject(forKey:)
            self.pendingWrites[key] = value ?? NSNull()
            self.debounceWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak self] in
                self?.flushPendingWrites()
            }
            self.debounceWorkItem = workItem
            self.cacheQueue.asyncAfter(deadline: .now() + 0.5, execute: workItem)
        }
    }
    
    private var widgetReloadWorkItem: DispatchWorkItem?

    func scheduleWidgetReload(immediate: Bool = false) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.widgetReloadWorkItem?.cancel()
            if immediate {
                WidgetCenter.shared.reloadAllTimelines()
                return
            }
            let item = DispatchWorkItem {
                WidgetCenter.shared.reloadAllTimelines()
            }
            self.widgetReloadWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: item)
        }
    }

    private func flushPendingWrites() {
        cacheQueue.async { [weak self] in
            guard let self = self else { return }
            guard !self.pendingWrites.isEmpty else { return }
            
            let writes = self.pendingWrites
            self.pendingWrites.removeAll()
            
            for (key, value) in writes {
                if value is NSNull {
                    self.userDefaults.removeObject(forKey: key)
                } else if let stringValue = value as? String {
                    self.userDefaults.set(stringValue, forKey: key)
                } else if let intValue = value as? Int {
                    self.userDefaults.set(intValue, forKey: key)
                } else if let boolValue = value as? Bool {
                    self.userDefaults.set(boolValue, forKey: key)
                } else if let dataValue = value as? Data {
                    self.userDefaults.set(dataValue, forKey: key)
                } else if let codable = value as? Encodable {
                    if let encoded = try? JSONEncoder().encode(codable),
                       let jsonString = String(data: encoded, encoding: .utf8) {
                        self.userDefaults.set(jsonString, forKey: key)
                    }
                } else {
                    self.userDefaults.removeObject(forKey: key)
                }
            }
            self.scheduleWidgetReload(immediate: false)
        }
    }
    
    func flushImmediately() {
        flushPendingWrites()
    }
    
    func clearAllCache() {
        memoryCache.removeAll()
        cacheQueue.async { [weak self] in
            guard let self = self else { return }
            self.pendingWrites.removeAll()
            self.debounceWorkItem?.cancel()
            self.userDefaults.removeObject(forKey: "cached_routines")
            self.userDefaults.removeObject(forKey: "cached_library")
            self.userDefaults.removeObject(forKey: "cached_planner")
            self.userDefaults.removeObject(forKey: "cached_streak")
            self.userDefaults.removeObject(forKey: "cached_water_intake")
            self.userDefaults.removeObject(forKey: "cached_water_target")
            self.userDefaults.removeObject(forKey: "cached_water_date")
            self.userDefaults.removeObject(forKey: "local_workout_state")
            self.userDefaults.removeObject(forKey: "local_workout_is_local")
            os_log("Cleared all cache", log: OSLog(subsystem: "com.losmooscles.watch", category: "Cache"), type: .info)
        }
    }
}
