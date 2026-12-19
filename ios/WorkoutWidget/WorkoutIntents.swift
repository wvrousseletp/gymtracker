import AppIntents
import ActivityKit
import WidgetKit
import Foundation

@available(iOS 16.1, macOS 13.0, watchOS 9.1, *)
struct CompleteSetIntent: AppIntent {
    static var title: LocalizedStringResource = "Concluir Série"

    init() {}

    func perform() async throws -> some IntentResult {
        let sharedDefaults = UserDefaults(suiteName: "group.com.vicente.losmooscles")
        guard let jsonStr = sharedDefaults?.string(forKey: "activeWorkoutJson"),
              let data = jsonStr.data(using: .utf8),
              var json = try? JSONSerialization.jsonObject(with: data, options: .mutableContainers) as? [String: Any] else {
            return .result()
        }

        let currentIndex = (json["currentExerciseIndex"] as? NSNumber)?.intValue ?? 0
        guard var exercises = json["exercises"] as? [[String: Any]],
              currentIndex >= 0,
              currentIndex < exercises.count else {
            return .result()
        }

        var exercise = exercises[currentIndex]
        guard var setsState = exercise["setsState"] as? [Bool] else {
            return .result()
        }

        if let firstIncompleteIndex = setsState.firstIndex(of: false) {
            setsState[firstIncompleteIndex] = true
            exercise["setsState"] = setsState
            exercises[currentIndex] = exercise
            json["exercises"] = exercises
            json["paused"] = false

            let isExerciseComplete = !setsState.contains(false)
            let restSeconds = max(15, (exercise["rest"] as? NSNumber)?.intValue ?? 60)

            // Verifica se está em bi-set/superset com supersetNoRest
            let supId = exercise["supersetId"] as? String
            let supNoRest = exercise["supersetNoRest"] as? Bool ?? false
            var nextExerciseIdxForSuperset: Int? = nil
            var shouldStartRest = true

            if let sid = supId, !sid.isEmpty, supNoRest {
                let groupIndices = exercises.enumerated()
                    .filter { ($0.element["supersetId"] as? String) == sid }
                    .map { $0.offset }
                if groupIndices.count > 1, let pos = groupIndices.firstIndex(of: currentIndex) {
                    // Procura próximo exercício do grupo que ainda tenha série incompleta
                    for offset in 1..<groupIndices.count {
                        let candIdx = groupIndices[(pos + offset) % groupIndices.count]
                        if let candSets = exercises[candIdx]["setsState"] as? [Bool],
                           candSets.contains(false) {
                            nextExerciseIdxForSuperset = candIdx
                            if candIdx > currentIndex {
                                // Ainda dentro do mesmo round do bi-set -> sem descanso
                                shouldStartRest = false
                            }
                            break
                        }
                    }
                }
            }

            if let nextSupIdx = nextExerciseIdxForSuperset {
                json["currentExerciseIndex"] = nextSupIdx
                if shouldStartRest {
                    let nextEx = exercises[nextSupIdx]
                    let nextCompleted = (nextEx["setsState"] as? [Bool])?.filter { $0 }.count ?? 0
                    let endTimeMs = Double(Date().timeIntervalSince1970 * 1000) + Double(restSeconds * 1000)
                    json["restTimer"] = [
                        "endTime": endTimeMs,
                        "totalSeconds": restSeconds,
                        "nextExerciseName": nextEx["name"] as? String ?? "Exercício",
                        "nextSetNum": nextCompleted + 1,
                        "isPrep": false
                    ]
                } else {
                    json["restTimer"] = NSNull()
                }
            } else if !isExerciseComplete {
                let endTimeMs = Double(Date().timeIntervalSince1970 * 1000) + Double(restSeconds * 1000)
                json["restTimer"] = [
                    "endTime": endTimeMs,
                    "totalSeconds": restSeconds,
                    "nextExerciseName": exercise["name"] as? String ?? "Exercício",
                    "nextSetNum": firstIncompleteIndex + 2,
                    "isPrep": false
                ]
            } else {
                // Exercício concluído: avança para o próximo exercício disponível
                var nextIdx: Int? = nil
                if currentIndex + 1 < exercises.count {
                    for idx in (currentIndex + 1)..<exercises.count {
                        let st = exercises[idx]["setsState"] as? [Bool] ?? []
                        if st.contains(false) {
                            nextIdx = idx
                            break
                        }
                    }
                }
                if let targetIdx = nextIdx {
                    json["currentExerciseIndex"] = targetIdx
                    let nextExercise = exercises[targetIdx]
                    let endTimeMs = Double(Date().timeIntervalSince1970 * 1000) + Double(restSeconds * 1000)
                    json["restTimer"] = [
                        "endTime": endTimeMs,
                        "totalSeconds": restSeconds,
                        "nextExerciseName": nextExercise["name"] as? String ?? "Exercício",
                        "nextSetNum": 1,
                        "isPrep": false
                    ]
                } else {
                    json["restTimer"] = NSNull()
                    sharedDefaults?.set(true, forKey: "finishWorkoutPending")
                }
            }

            if let updatedData = try? JSONSerialization.data(withJSONObject: json),
               let updatedStr = String(data: updatedData, encoding: .utf8) {
                sharedDefaults?.set(updatedStr, forKey: "activeWorkoutJson")
                sharedDefaults?.synchronize()
            }
        }

        await updateLiveActivityFromUserDefaults(jsonOverride: json)
        return .result()
    }
}

@available(iOS 16.1, macOS 13.0, watchOS 9.1, *)
struct SkipRestIntent: AppIntent {
    static var title: LocalizedStringResource = "Pular Descanso"

    init() {}

    func perform() async throws -> some IntentResult {
        let sharedDefaults = UserDefaults(suiteName: "group.com.vicente.losmooscles")
        guard let jsonStr = sharedDefaults?.string(forKey: "activeWorkoutJson"),
              let data = jsonStr.data(using: .utf8),
              var json = try? JSONSerialization.jsonObject(with: data, options: .mutableContainers) as? [String: Any] else {
            return .result()
        }

        json["restTimer"] = NSNull()

        if let updatedData = try? JSONSerialization.data(withJSONObject: json),
           let updatedStr = String(data: updatedData, encoding: .utf8) {
            sharedDefaults?.set(updatedStr, forKey: "activeWorkoutJson")
            sharedDefaults?.synchronize()
        }

        await updateLiveActivityFromUserDefaults(jsonOverride: json)
        return .result()
    }
}

@available(iOS 16.1, macOS 13.0, watchOS 9.1, *)
struct AdjustRestIntent: AppIntent {
    static var title: LocalizedStringResource = "Ajustar Descanso"

    @Parameter(title: "Segundos")
    var deltaSeconds: Int

    init() {
        self.deltaSeconds = 15
    }

    init(deltaSeconds: Int) {
        self.deltaSeconds = deltaSeconds
    }

    func perform() async throws -> some IntentResult {
        let sharedDefaults = UserDefaults(suiteName: "group.com.vicente.losmooscles")
        guard let jsonStr = sharedDefaults?.string(forKey: "activeWorkoutJson"),
              let data = jsonStr.data(using: .utf8),
              var json = try? JSONSerialization.jsonObject(with: data, options: .mutableContainers) as? [String: Any],
              var restTimer = json["restTimer"] as? [String: Any],
              let currentEndMs = (restTimer["endTime"] as? NSNumber)?.doubleValue else {
            return .result()
        }

        let nowMs = Double(Date().timeIntervalSince1970 * 1000)
        let newEndMs = currentEndMs + Double(deltaSeconds * 1000)
        if newEndMs <= nowMs {
            json["restTimer"] = NSNull()
        } else {
            restTimer["endTime"] = newEndMs
            let prevTotal = (restTimer["totalSeconds"] as? NSNumber)?.intValue ?? 60
            restTimer["totalSeconds"] = max(5, prevTotal + deltaSeconds)
            json["restTimer"] = restTimer
        }

        if let updatedData = try? JSONSerialization.data(withJSONObject: json),
           let updatedStr = String(data: updatedData, encoding: .utf8) {
            sharedDefaults?.set(updatedStr, forKey: "activeWorkoutJson")
            sharedDefaults?.synchronize()
        }

        await updateLiveActivityFromUserDefaults(jsonOverride: json)
        return .result()
    }
}

@available(iOS 16.1, macOS 13.0, watchOS 9.1, *)
struct TogglePauseIntent: AppIntent {
    static var title: LocalizedStringResource = "Pausar/Retomar Treino"

    init() {}

    func perform() async throws -> some IntentResult {
        let sharedDefaults = UserDefaults(suiteName: "group.com.vicente.losmooscles")
        guard let jsonStr = sharedDefaults?.string(forKey: "activeWorkoutJson"),
              let data = jsonStr.data(using: .utf8),
              var json = try? JSONSerialization.jsonObject(with: data, options: .mutableContainers) as? [String: Any] else {
            return .result()
        }

        let currentPaused = json["paused"] as? Bool ?? false
        json["paused"] = !currentPaused

        if let updatedData = try? JSONSerialization.data(withJSONObject: json),
           let updatedStr = String(data: updatedData, encoding: .utf8) {
            sharedDefaults?.set(updatedStr, forKey: "activeWorkoutJson")
            sharedDefaults?.synchronize()
        }

        await updateLiveActivityFromUserDefaults(jsonOverride: json)
        return .result()
    }
}

@available(iOS 16.1, macOS 13.0, watchOS 9.1, *)
struct FinishWorkoutIntent: AppIntent {
    static var title: LocalizedStringResource = "Finalizar Treino"

    init() {}

    func perform() async throws -> some IntentResult {
        let sharedDefaults = UserDefaults(suiteName: "group.com.vicente.losmooscles")
        sharedDefaults?.set(true, forKey: "finishWorkoutPending")
        sharedDefaults?.synchronize()

        for activity in Activity<WorkoutWidgetAttributes>.activities {
            if #available(iOSApplicationExtension 16.2, *) {
                await activity.end(nil, dismissalPolicy: .immediate)
            } else {
                await activity.end(dismissalPolicy: .immediate)
            }
        }

        return .result()
    }
}

@available(iOS 16.1, *)
func updateLiveActivityFromUserDefaults(jsonOverride: [String: Any]? = nil) async {
    let json: [String: Any]
    if let override = jsonOverride {
        json = override
    } else {
        let sharedDefaults = UserDefaults(suiteName: "group.com.vicente.losmooscles")
        guard let jsonStr = sharedDefaults?.string(forKey: "activeWorkoutJson"),
              let data = jsonStr.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        json = parsed
    }

    let isPaused = json["paused"] as? Bool ?? false
    var elapsedSeconds = (json["elapsedSeconds"] as? NSNumber)?.intValue ?? 0
    let startTime = (json["startTime"] as? NSNumber)?.doubleValue ?? 0

    var workoutStartDate: Date? = nil
    if !isPaused && startTime > 0 {
        let nowMs = Date().timeIntervalSince1970 * 1000
        elapsedSeconds = Int((nowMs - startTime) / 1000)
        workoutStartDate = Date(timeIntervalSince1970: startTime / 1000.0)
    } else if startTime > 0 {
        workoutStartDate = Date().addingTimeInterval(-Double(elapsedSeconds))
    }

    var exerciseName = "Nenhum exercício ativo"
    var setInfo = ""
    var restEndDate: Date? = nil
    var restTotalSeconds = 0
    var restIsPrep = false

    var completedSets = 0
    var totalSets = 0

    var isCardio = false
    var supersetBadge: String? = nil

    if let exercises = json["exercises"] as? [[String: Any]],
       let currentIndex = (json["currentExerciseIndex"] as? NSNumber)?.intValue,
       currentIndex >= 0,
       currentIndex < exercises.count {
        let currentExercise = exercises[currentIndex]
        exerciseName = currentExercise["name"] as? String ?? "Exercício"
        isCardio = currentExercise["isCardio"] as? Bool ?? false

        let sets = (currentExercise["sets"] as? NSNumber)?.intValue ?? 0
        totalSets = sets
        var completedCount = 0
        if let setsState = currentExercise["setsState"] as? [Bool] {
            completedCount = setsState.filter { $0 }.count
        }
        completedSets = completedCount

        let nextSetIdx = min(completedCount, max(0, sets - 1))
        var weight = (currentExercise["weight"] as? NSNumber)?.doubleValue ?? 0.0
        if let weightsPerSet = currentExercise["weightsPerSet"] as? [NSNumber],
           nextSetIdx < weightsPerSet.count {
            weight = weightsPerSet[nextSetIdx].doubleValue
        }

        var reps = (currentExercise["reps"] as? NSNumber)?.intValue ?? 0
        if let repsPerSet = currentExercise["repsPerSet"] as? [NSNumber],
           nextSetIdx < repsPerSet.count {
            reps = repsPerSet[nextSetIdx].intValue
        }

        let displaySetNum = min(completedCount + 1, max(1, sets))
        if weight > 0 {
            let weightFormatted = weight.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.0f", weight)
                : String(format: "%.1f", weight)
            setInfo = "Série \(displaySetNum) de \(sets) • \(weightFormatted)kg x \(reps) reps"
        } else {
            setInfo = "Série \(displaySetNum) de \(sets) • \(reps) reps"
        }

        if let supId = currentExercise["supersetId"] as? String, !supId.isEmpty {
            let groupIndices = exercises.enumerated()
                .filter { ($0.element["supersetId"] as? String) == supId }
                .map { $0.offset }
            if groupIndices.count >= 2, let pos = groupIndices.firstIndex(of: currentIndex) {
                let letters = ["A", "B", "C", "D"]
                let letter = pos < letters.count ? letters[pos] : "\(pos + 1)"
                let prefix = groupIndices.count == 2 ? "BI-SET" : "SUPERSET"
                supersetBadge = "\(prefix) \(letter)"
            }
        }
    }

    if let restTimer = json["restTimer"] as? [String: Any],
       let endTimeMs = (restTimer["endTime"] as? NSNumber)?.doubleValue,
       endTimeMs > 0 {
        restEndDate = Date(timeIntervalSince1970: endTimeMs / 1000.0)
        restTotalSeconds = (restTimer["totalSeconds"] as? NSNumber)?.intValue ?? 0
        restIsPrep = restTimer["isPrep"] as? Bool ?? false
    }

    let contentState = WorkoutWidgetAttributes.ContentState(
        exerciseName: exerciseName,
        currentSetInfo: setInfo,
        isPaused: isPaused,
        elapsedSeconds: elapsedSeconds,
        workoutStartDate: workoutStartDate,
        restTimerEndDate: restEndDate,
        restTimerTotalSeconds: restTotalSeconds,
        restIsPrep: restIsPrep,
        completedSets: completedSets,
        totalSets: totalSets,
        isCardio: isCardio,
        supersetBadge: supersetBadge
    )

    let staleDate: Date? = isPaused ? nil : restEndDate
    for activity in Activity<WorkoutWidgetAttributes>.activities {
        if #available(iOSApplicationExtension 16.2, *) {
            let content = ActivityContent(state: contentState, staleDate: staleDate)
            await activity.update(content)
        } else {
            await activity.update(using: contentState)
        }
    }
}
