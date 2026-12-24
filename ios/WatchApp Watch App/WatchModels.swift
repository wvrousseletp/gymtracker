import Foundation

// MARK: - Decodable Models

struct WatchRoutine: Codable, Identifiable {
    let id: String
    let name: String
    let defaultRest: Int
    let exercises: [WatchRoutineExercise]

    enum CodingKeys: String, CodingKey {
        case id, name, defaultRest, exercises
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? container.decode(String.self, forKey: .name)) ?? "Rotina"
        
        if let val = try? container.decode(Int.self, forKey: .defaultRest) {
            defaultRest = val
        } else if let val = try? container.decode(Double.self, forKey: .defaultRest) {
            defaultRest = Int(val)
        } else {
            defaultRest = 60
        }

        exercises = (try? container.decode([WatchRoutineExercise].self, forKey: .exercises)) ?? []
    }
}

struct WatchRoutineExercise: Codable, Identifiable {
    var id: String { exerciseId }
    let exerciseId: String
    let sets: Int
    let reps: Int
    let rest: Int
    let weight: Double
    let weightsPerSet: [Double]?
    let repsPerSet: [Int]?
    let supersetId: String?
    let supersetNoRest: Bool?

    enum CodingKeys: String, CodingKey {
        case exerciseId, sets, reps, rest, weight, weightsPerSet, repsPerSet, supersetId, supersetNoRest
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        exerciseId = try container.decode(String.self, forKey: .exerciseId)
        
        if let val = try? container.decode(Int.self, forKey: .sets) {
            sets = val
        } else if let val = try? container.decode(Double.self, forKey: .sets) {
            sets = Int(val)
        } else {
            sets = 3
        }

        if let val = try? container.decode(Int.self, forKey: .reps) {
            reps = val
        } else if let val = try? container.decode(Double.self, forKey: .reps) {
            reps = Int(val)
        } else {
            reps = 10
        }

        if let val = try? container.decode(Int.self, forKey: .rest) {
            rest = val
        } else if let val = try? container.decode(Double.self, forKey: .rest) {
            rest = Int(val)
        } else {
            rest = 60
        }

        if let val = try? container.decode(Double.self, forKey: .weight) {
            weight = val
        } else if let val = try? container.decode(Int.self, forKey: .weight) {
            weight = Double(val)
        } else {
            weight = 0.0
        }

        weightsPerSet = try? container.decodeIfPresent([Double].self, forKey: .weightsPerSet)
        if let intReps = try? container.decodeIfPresent([Int].self, forKey: .repsPerSet) {
            repsPerSet = intReps
        } else if let dblReps = try? container.decodeIfPresent([Double].self, forKey: .repsPerSet) {
            repsPerSet = dblReps.map { Int($0) }
        } else {
            repsPerSet = nil
        }
        supersetId = try? container.decodeIfPresent(String.self, forKey: .supersetId)
        supersetNoRest = try? container.decodeIfPresent(Bool.self, forKey: .supersetNoRest)
    }
}

struct WatchLibraryExercise: Codable, Identifiable {
    let id: String
    let name: String
    let muscle: String
    let executionType: String
    let measurementType: String
    let isStationary: Bool

    var isCardio: Bool {
        let nameLower = name.lowercased()
        let muscleLower = muscle.lowercased()
        let execLower = executionType.lowercased()
        return muscleLower.contains("cardio") ||
               execLower.contains("cardio") ||
               nameLower.contains("cardio") ||
               nameLower.contains("corrida") ||
               nameLower.contains("esteira") ||
               nameLower.contains("bicicleta") ||
               nameLower.contains("bike") ||
               nameLower.contains("elíptico") ||
               nameLower.contains("eliptico") ||
               nameLower.contains("caminhada") ||
               measurementType == "time"
    }

    enum CodingKeys: String, CodingKey {
        case id, name, muscle, executionType, measurementType, isStationary
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? container.decode(String.self, forKey: .name)) ?? "Exercício"
        muscle = (try? container.decode(String.self, forKey: .muscle)) ?? "Geral"
        executionType = (try? container.decode(String.self, forKey: .executionType)) ?? "Livre"
        measurementType = (try? container.decode(String.self, forKey: .measurementType)) ?? "reps"
        isStationary = (try? container.decode(Bool.self, forKey: .isStationary)) ?? false
    }
}

struct WatchRestTimer: Codable {
    let endTime: Int64
    let totalSeconds: Int
    let nextExerciseName: String
    let nextSetNum: Int
    let nextTargetReps: Int?
    let nextTargetWeight: Double?
    let isPrep: Bool

    enum CodingKeys: String, CodingKey {
        case endTime, totalSeconds, nextExerciseName, nextSetNum, nextTargetReps, nextTargetWeight, isPrep
    }

    init(endTime: Int64, totalSeconds: Int, nextExerciseName: String, nextSetNum: Int, isPrep: Bool, nextTargetReps: Int? = nil, nextTargetWeight: Double? = nil) {
        self.endTime = endTime
        self.totalSeconds = totalSeconds
        self.nextExerciseName = nextExerciseName
        self.nextSetNum = nextSetNum
        self.isPrep = isPrep
        self.nextTargetReps = nextTargetReps
        self.nextTargetWeight = nextTargetWeight
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        if let val = try? container.decode(Int64.self, forKey: .endTime) {
            endTime = val
        } else if let val = try? container.decode(Double.self, forKey: .endTime) {
            endTime = Int64(val)
        } else {
            endTime = 0
        }

        if let val = try? container.decode(Int.self, forKey: .totalSeconds) {
            totalSeconds = val
        } else if let val = try? container.decode(Double.self, forKey: .totalSeconds) {
            totalSeconds = Int(val)
        } else {
            totalSeconds = 0
        }

        nextExerciseName = (try? container.decode(String.self, forKey: .nextExerciseName)) ?? ""
        
        if let val = try? container.decode(Int.self, forKey: .nextSetNum) {
            nextSetNum = val
        } else if let val = try? container.decode(Double.self, forKey: .nextSetNum) {
            nextSetNum = Int(val)
        } else {
            nextSetNum = 0
        }

        if let val = try? container.decodeIfPresent(Int.self, forKey: .nextTargetReps) {
            nextTargetReps = val
        } else if let val = try? container.decodeIfPresent(Double.self, forKey: .nextTargetReps) {
            nextTargetReps = Int(val)
        } else {
            nextTargetReps = nil
        }
        
        nextTargetWeight = try? container.decodeIfPresent(Double.self, forKey: .nextTargetWeight)

        isPrep = (try? container.decode(Bool.self, forKey: .isPrep)) ?? false
    }
    
    func toJSON() -> [String: Any] {
        var dict: [String: Any] = [
            "endTime": endTime,
            "totalSeconds": totalSeconds,
            "nextExerciseName": nextExerciseName,
            "nextSetNum": nextSetNum,
            "isPrep": isPrep
        ]
        if let reps = nextTargetReps { dict["nextTargetReps"] = reps }
        if let weight = nextTargetWeight { dict["nextTargetWeight"] = weight }
        return dict
    }
}

struct WatchPerformedCardio: Codable {
    let distanceKm: Double
    let durationSeconds: Int
    
    enum CodingKeys: String, CodingKey {
        case distanceKm, durationSeconds
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let val = try? container.decode(Double.self, forKey: .distanceKm) {
            distanceKm = val
        } else if let val = try? container.decode(Int.self, forKey: .distanceKm) {
            distanceKm = Double(val)
        } else {
            distanceKm = 0.0
        }
        
        if let val = try? container.decode(Int.self, forKey: .durationSeconds) {
            durationSeconds = val
        } else if let val = try? container.decode(Double.self, forKey: .durationSeconds) {
            durationSeconds = Int(val)
        } else {
            durationSeconds = 0
        }
    }
    
    init(distanceKm: Double, durationSeconds: Int) {
        self.distanceKm = distanceKm
        self.durationSeconds = durationSeconds
    }
    
    func toJSON() -> [String: Any] {
        return [
            "distanceKm": distanceKm,
            "durationSeconds": durationSeconds
        ]
    }
}

struct WatchActiveWorkoutState: Codable {
    let name: String
    let startTime: Int64
    var exercises: [WatchActiveExercise]
    var currentExerciseIndex: Int
    let elapsedSeconds: Int
    var paused: Bool
    let restTimer: WatchRestTimer?
    let postponed: Bool

    enum CodingKeys: String, CodingKey {
        case name, startTime, exercises, currentExerciseIndex, elapsedSeconds, paused, restTimer, postponed
    }

    init(name: String, startTime: Int64, exercises: [WatchActiveExercise], currentExerciseIndex: Int, elapsedSeconds: Int, paused: Bool, restTimer: WatchRestTimer?, postponed: Bool) {
        self.name = name
        self.startTime = startTime
        self.exercises = exercises
        self.currentExerciseIndex = currentExerciseIndex
        self.elapsedSeconds = elapsedSeconds
        self.paused = paused
        self.restTimer = restTimer
        self.postponed = postponed
    }

    var routineName: String {
        return name
    }

    var exerciseName: String {
        guard currentExerciseIndex >= 0 && currentExerciseIndex < exercises.count else {
            return "Exercício"
        }
        return exercises[currentExerciseIndex].name
    }

    var totalSets: Int {
        guard currentExerciseIndex >= 0 && currentExerciseIndex < exercises.count else {
            return 0
        }
        return exercises[currentExerciseIndex].sets
    }

    var completedSets: Int {
        guard currentExerciseIndex >= 0 && currentExerciseIndex < exercises.count else {
            return 0
        }
        return exercises[currentExerciseIndex].setsState.filter { $0 }.count
    }

    var currentSetIndex: Int {
        guard currentExerciseIndex >= 0 && currentExerciseIndex < exercises.count else {
            return 0
        }
        let ex = exercises[currentExerciseIndex]
        if let idx = ex.setsState.firstIndex(of: false) {
            return idx
        }
        return max(0, ex.sets - 1)
    }

    var isPaused: Bool {
        return paused
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = (try? container.decode(String.self, forKey: .name)) ?? ""
        
        if let val = try? container.decode(Int64.self, forKey: .startTime) {
            startTime = val
        } else if let val = try? container.decode(Double.self, forKey: .startTime) {
            startTime = Int64(val)
        } else {
            startTime = 0
        }

        exercises = (try? container.decode([WatchActiveExercise].self, forKey: .exercises)) ?? []
        
        if let val = try? container.decode(Int.self, forKey: .currentExerciseIndex) {
            currentExerciseIndex = val
        } else if let val = try? container.decode(Double.self, forKey: .currentExerciseIndex) {
            currentExerciseIndex = Int(val)
        } else {
            currentExerciseIndex = 0
        }

        if let val = try? container.decode(Int.self, forKey: .elapsedSeconds) {
            elapsedSeconds = val
        } else if let val = try? container.decode(Double.self, forKey: .elapsedSeconds) {
            elapsedSeconds = Int(val)
        } else {
            elapsedSeconds = 0
        }

        paused = (try? container.decode(Bool.self, forKey: .paused)) ?? false
        restTimer = try? container.decodeIfPresent(WatchRestTimer.self, forKey: .restTimer)
        postponed = (try? container.decode(Bool.self, forKey: .postponed)) ?? false
    }
    
    func toJSON() -> [String: Any] {
        var dict: [String: Any] = [
            "name": name,
            "startTime": startTime,
            "currentExerciseIndex": currentExerciseIndex,
            "elapsedSeconds": elapsedSeconds,
            "paused": paused,
            "postponed": postponed
        ]
        
        dict["exercises"] = exercises.map { $0.toJSON() }
        
        if let restTimer = restTimer {
            dict["restTimer"] = restTimer.toJSON()
        }
        
        return dict
    }
}

struct WatchActiveExercise: Codable, Identifiable {
    let instanceId: String
    var id: String { instanceId }
    let name: String
    let muscle: String
    var sets: Int
    var reps: Int
    let rest: Int
    var weight: Double
    var weightsPerSet: [Double]?
    var repsPerSet: [Int]?
    var setTypes: [String]?
    var setsState: [Bool]
    let measurementType: String
    let executionType: String?
    let performedCardios: [WatchPerformedCardio?]
    var failureReport: [Bool]
    let failureReps: [Int?]
    let isStationary: Bool
    let supersetId: String?
    let supersetNoRest: Bool?

    func isWarmupSet(_ index: Int) -> Bool {
        if let types = setTypes, index >= 0 && index < types.count {
            return types[index].uppercased() == "W"
        }
        return false
    }

    func weightForSet(_ index: Int) -> Double {
        if let list = weightsPerSet, index >= 0 && index < list.count {
            return list[index]
        }
        return weight
    }

    func repsForSet(_ index: Int) -> Int {
        if let list = repsPerSet, index >= 0 && index < list.count {
            return list[index]
        }
        return reps
    }

    var isCardio: Bool {
        let nameLower = name.lowercased()
        let muscleLower = muscle.lowercased()
        let execLower = (executionType ?? "").lowercased()
        return muscleLower.contains("cardio") ||
               execLower.contains("cardio") ||
               nameLower.contains("cardio") ||
               nameLower.contains("corrida") ||
               nameLower.contains("esteira") ||
               nameLower.contains("bicicleta") ||
               nameLower.contains("bike") ||
               nameLower.contains("elíptico") ||
               nameLower.contains("eliptico") ||
               nameLower.contains("caminhada") ||
               performedCardios.contains(where: { $0 != nil })
    }

    enum CodingKeys: String, CodingKey {
        case instanceId, name, muscle, sets, reps, rest, weight, weightsPerSet, repsPerSet, setTypes, setsState, measurementType, executionType, performedCardios, failureReport, failureReps, isStationary, supersetId, supersetNoRest
    }

    private enum ExtraKeys: String, CodingKey {
        case id
    }

    init(name: String, muscle: String, sets: Int, reps: Int, rest: Int, weight: Double, setsState: [Bool], measurementType: String, executionType: String?, performedCardios: [WatchPerformedCardio?], failureReport: [Bool], failureReps: [Int?], isStationary: Bool = false, instanceId: String = UUID().uuidString, weightsPerSet: [Double]? = nil, repsPerSet: [Int]? = nil, setTypes: [String]? = nil, supersetId: String? = nil, supersetNoRest: Bool? = nil) {
        self.instanceId = instanceId
        self.name = name
        self.muscle = muscle
        self.sets = sets
        self.reps = reps
        self.rest = rest
        self.weight = weight
        self.weightsPerSet = weightsPerSet
        self.repsPerSet = repsPerSet
        self.setTypes = setTypes
        self.setsState = setsState
        self.measurementType = measurementType
        self.executionType = executionType
        self.performedCardios = performedCardios
        self.failureReport = failureReport
        self.failureReps = failureReps
        self.isStationary = isStationary
        self.supersetId = supersetId
        self.supersetNoRest = supersetNoRest
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let extraContainer = try? decoder.container(keyedBy: ExtraKeys.self)
        instanceId = (try? container.decode(String.self, forKey: .instanceId)) ?? (try? extraContainer?.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? container.decode(String.self, forKey: .name)) ?? "Exercício"
        muscle = (try? container.decode(String.self, forKey: .muscle)) ?? "Geral"
        setTypes = try? container.decodeIfPresent([String].self, forKey: .setTypes)
        setsState = (try? container.decode([Bool].self, forKey: .setsState)) ?? []
        let isCardioName = name.lowercased().contains("corrida") || name.lowercased().contains("esteira") || name.lowercased().contains("bicicleta") || name.lowercased().contains("bike") || name.lowercased().contains("elíptico") || name.lowercased().contains("caminhada") || name.lowercased().contains("cardio") || muscle.lowercased().contains("cardio")
        measurementType = (try? container.decode(String.self, forKey: .measurementType)) ?? (isCardioName ? "time" : "reps")
        executionType = try? container.decodeIfPresent(String.self, forKey: .executionType)
        isStationary = (try? container.decode(Bool.self, forKey: .isStationary)) ?? false
        supersetId = try? container.decodeIfPresent(String.self, forKey: .supersetId)
        supersetNoRest = try? container.decodeIfPresent(Bool.self, forKey: .supersetNoRest)

        if let val = try? container.decode(Int.self, forKey: .sets) {
            sets = val
        } else if let val = try? container.decode(Double.self, forKey: .sets) {
            sets = Int(val)
        } else {
            sets = max(1, setsState.count)
        }

        if let val = try? container.decode(Int.self, forKey: .reps) {
            reps = val
        } else if let val = try? container.decode(Double.self, forKey: .reps) {
            reps = Int(val)
        } else {
            reps = 10
        }

        if let val = try? container.decode(Int.self, forKey: .rest) {
            rest = val
        } else if let val = try? container.decode(Double.self, forKey: .rest) {
            rest = Int(val)
        } else {
            rest = 60
        }

        if let val = try? container.decode(Double.self, forKey: .weight) {
            weight = val
        } else if let val = try? container.decode(Int.self, forKey: .weight) {
            weight = Double(val)
        } else {
            weight = 0.0
        }

        weightsPerSet = try? container.decodeIfPresent([Double].self, forKey: .weightsPerSet)
        if let intReps = try? container.decodeIfPresent([Int].self, forKey: .repsPerSet) {
            repsPerSet = intReps
        } else if let dblReps = try? container.decodeIfPresent([Double].self, forKey: .repsPerSet) {
            repsPerSet = dblReps.map { Int($0) }
        } else {
            repsPerSet = nil
        }

        if let cardiosArray = try? container.decode([WatchPerformedCardio?].self, forKey: .performedCardios) {
            performedCardios = cardiosArray
        } else {
            performedCardios = Array(repeating: nil, count: setsState.count)
        }

        failureReport = (try? container.decode([Bool].self, forKey: .failureReport)) ?? Array(repeating: false, count: setsState.count)
        
        if let repsArray = try? container.decode([Int?].self, forKey: .failureReps) {
            failureReps = repsArray
        } else {
            failureReps = Array(repeating: nil, count: setsState.count)
        }
    }
    
    func toJSON() -> [String: Any] {
        var dict: [String: Any] = [
            "instanceId": instanceId,
            "name": name,
            "muscle": muscle,
            "sets": sets,
            "reps": reps,
            "rest": rest,
            "weight": weight,
            "setsState": setsState,
            "measurementType": measurementType,
            "executionType": executionType ?? "Livre",
            "performedCardios": performedCardios.map { $0?.toJSON() ?? [:] },
            "failureReport": failureReport,
            "failureReps": failureReps.map { $0 ?? 0 },
            "isStationary": isStationary
        ]
        if let wps = weightsPerSet { dict["weightsPerSet"] = wps }
        if let rps = repsPerSet { dict["repsPerSet"] = rps }
        return dict
    }
}

// MARK: - Streak Model

struct WatchStreak: Codable {
    let currentWeekCount: Int
    let consecutiveWeeks: Int
    let lastWorkoutDate: String
    let weekdaysTrained: [Int]
    let completedTodayRoutines: [String]
    var weeklyGoal: Int?
    var availableFreezes: Int?
    var weeklyCardioMinutes: Int?
    var last4WeeksCounts: [Int]?
    var plannedRestDays: [Int]?
    var weekdaysRest: [Int]?

    enum CodingKeys: String, CodingKey {
        case currentWeekCount, consecutiveWeeks, lastWorkoutDate, weekdaysTrained, completedTodayRoutines, weeklyGoal, availableFreezes, weeklyCardioMinutes, last4WeeksCounts, plannedRestDays, weekdaysRest
    }

    init(currentWeekCount: Int, consecutiveWeeks: Int, lastWorkoutDate: String, weekdaysTrained: [Int] = [], completedTodayRoutines: [String] = [], weeklyGoal: Int? = nil, availableFreezes: Int? = nil, weeklyCardioMinutes: Int? = nil, last4WeeksCounts: [Int]? = nil, plannedRestDays: [Int]? = nil, weekdaysRest: [Int]? = nil) {
        self.currentWeekCount = currentWeekCount
        self.consecutiveWeeks = consecutiveWeeks
        self.lastWorkoutDate = lastWorkoutDate
        self.weekdaysTrained = weekdaysTrained
        self.completedTodayRoutines = completedTodayRoutines
        self.weeklyGoal = weeklyGoal
        self.availableFreezes = availableFreezes
        self.weeklyCardioMinutes = weeklyCardioMinutes
        self.last4WeeksCounts = last4WeeksCounts
        self.plannedRestDays = plannedRestDays
        self.weekdaysRest = weekdaysRest
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.weeklyGoal = try container.decodeIfPresent(Int.self, forKey: .weeklyGoal)
        self.availableFreezes = try container.decodeIfPresent(Int.self, forKey: .availableFreezes)
        self.weeklyCardioMinutes = try container.decodeIfPresent(Int.self, forKey: .weeklyCardioMinutes)
        self.last4WeeksCounts = try? container.decodeIfPresent([Int].self, forKey: .last4WeeksCounts)
        self.plannedRestDays = try? container.decodeIfPresent([Int].self, forKey: .plannedRestDays)
        self.weekdaysRest = try? container.decodeIfPresent([Int].self, forKey: .weekdaysRest)
        currentWeekCount = (try? container.decode(Int.self, forKey: .currentWeekCount)) ?? 0
        consecutiveWeeks = (try? container.decode(Int.self, forKey: .consecutiveWeeks)) ?? 0
        lastWorkoutDate = (try? container.decode(String.self, forKey: .lastWorkoutDate)) ?? ""
        weekdaysTrained = (try? container.decode([Int].self, forKey: .weekdaysTrained)) ?? []
        completedTodayRoutines = (try? container.decode([String].self, forKey: .completedTodayRoutines)) ?? []
    }
}
