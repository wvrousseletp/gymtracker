import SwiftUI
import Combine
#if canImport(WatchKit)
import WatchKit
#endif
#if os(watchOS)
import CoreMotion
#endif

struct PRCelebrationBanner: View {
    let exerciseNames: [String]
    @StateObject var batterySaver = WatchBatterySaverManager.shared
    @State private var glowOpacity: Double = 0.3

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.yellow)
                .shadow(color: .yellow.opacity(0.8), radius: 6)
                .scaleEffect(batterySaver.isBatterySaverEnabled ? 1.0 : (glowOpacity > 0.5 ? 1.1 : 1.0))

            Text("NOVO RECORDE!")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundColor(.yellow)

            if let first = exerciseNames.first {
                Text(first)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.yellow.opacity(0.8))
                    .lineLimit(1)
                if exerciseNames.count > 1 {
                    Text("+\(exerciseNames.count - 1) mais")
                        .font(.system(size: 8))
                        .foregroundColor(.yellow.opacity(0.6))
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.black.opacity(0.88))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(
                            LinearGradient(
                                colors: [Color.yellow.opacity(0.9), Color.orange.opacity(0.6)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.5
                        )
                )
        )
        .shadow(color: .yellow.opacity(batterySaver.isBatterySaverEnabled ? 0.3 : glowOpacity), radius: 12)
        .onAppear {
            if !batterySaver.isBatterySaverEnabled {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                    glowOpacity = 0.9
                }
            }
        }
    }
}

struct ActiveWorkoutView: View {
    @StateObject var connectivityManager = WatchConnectivityManager.shared
    @StateObject var workoutManager = WorkoutManager.shared
    @StateObject var batterySaver = WatchBatterySaverManager.shared
    private let hapticManager = WatchHapticManager.shared
    
    @State private var syncIndicatorOpacity: Double = 0.0
    @State private var fontSizeScale: Double = 1.0
    @State private var cinemaModeEnabled: Bool = false
    @State private var crownFeedbackScale: CGFloat = 1.0
    @State private var crownFeedbackColor: Color = .white
    
    @FocusState private var tabViewFocus: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isLuminanceReduced) var isLuminanceReduced
    
    @State private var showingCancelAlert = false
    @State private var showSummary: Bool = false
    @State private var showingFinishSheet = false
    @State private var showPlateCalculator: Bool = false
    @State private var showNotesSheet: Bool = false
    @State private var showSetOptionsSheet: Bool = false
    @State private var showSwapExerciseSheet: Bool = false
    @State private var showInactivitySheet: Bool = false
    @State private var lastActivityDate: Date = Date()
    @State private var inactivityAlertedOnce: Bool = false
    @State private var hapticModeLabel: String = WatchHapticManager.shared.currentModeLabel()
    @State private var isRestTimerMinimized: Bool = false
    @State private var activeWorkoutPage: Int = 1
    @State private var elapsedSeconds: Int = 0
    @State private var selectedSetIndexMap: [String: Int] = [:] // exerciseId -> selectedSetIndex
    @State private var crownValue: Double = 0
    @State private var lastCrownValue: Double = 0
    @State private var crownAccumulator: Double = 0.0
    @State private var timerCancellable: Cancellable?
    @State private var isLongWorkout: Bool = false
    @State private var uiRefreshInterval: Double = 1.0
    @State private var pulsingFailureSetIndex: String? = nil
    @State private var isCrownLongPressed = false
    
    // Cardio/Isometria state
    @State private var selectedCardioField: String = "distance"
    @State private var isTimeTimerRunning: Bool = false
    @State private var timeTimerElapsed: Int = 0

    let stopwatchTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private func muscleColor(for muscle: String) -> Color {
        let lower = muscle.lowercased()
        if lower.contains("peito") || lower.contains("tríc") {
            return Color.orange
        } else if lower.contains("costa") || lower.contains("dorsal") || lower.contains("bíceps") {
            return Color.blue
        } else if lower.contains("perna") || lower.contains("quadrí") || lower.contains("glút") || lower.contains("panturrilha") {
            return Color.green
        } else if lower.contains("ombro") || lower.contains("deltoide") || lower.contains("trapézio") {
            return Color.purple
        } else if lower.contains("abdômen") || lower.contains("core") {
            return Color.yellow
        } else if lower.contains("cardio") || lower.contains("corrida") {
            return Color.cyan
        }
        return Color.orange
    }

    private func resetTimeTimer() {
        isTimeTimerRunning = false
        timeTimerElapsed = 0
    }

    private func formatDuration(_ seconds: Int) -> String {
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        let s = seconds % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        } else {
            return String(format: "%02d:%02d", m, s)
        }
    }

    private func getSelectedSetIndex(for exercise: WatchActiveExercise, index: Int) -> Int {
        let key = "\(exercise.name)_\(index)"
        let count = exercise.setsState.count
        guard count > 0 else { return 0 }
        
        if let selected = selectedSetIndexMap[key] {
            return max(0, min(selected, count - 1))
        }
        if let firstUncompleted = exercise.setsState.firstIndex(of: false) {
            return firstUncompleted
        }
        return 0
    }

    private func setSelectedSetIndex(for exercise: WatchActiveExercise, index: Int, setIndex: Int) {
        let key = "\(exercise.name)_\(index)"
        selectedSetIndexMap[key] = setIndex
    }

    private func supersetGroupIndices(for exIndex: Int, in exercises: [WatchActiveExercise]) -> [Int] {
        guard exIndex >= 0 && exIndex < exercises.count,
              let supId = exercises[exIndex].supersetId,
              !supId.isEmpty else {
            return [exIndex]
        }
        var start = exIndex
        while start > 0 && exercises[start - 1].supersetId == supId {
            start -= 1
        }
        var end = exIndex
        while end + 1 < exercises.count && exercises[end + 1].supersetId == supId {
            end += 1
        }
        return Array(start...end)
    }

    private func nextBiSetPartnerName(for exIndex: Int, setIdx: Int, in exercises: [WatchActiveExercise]) -> String? {
        let group = supersetGroupIndices(for: exIndex, in: exercises)
        guard group.count > 1 else { return nil }
        for idx in group where idx > exIndex {
            if setIdx < exercises[idx].setsState.count && !exercises[idx].setsState[setIdx] {
                return exercises[idx].name
            }
        }
        for idx in group where idx < exIndex {
            if setIdx < exercises[idx].setsState.count && !exercises[idx].setsState[setIdx] {
                return exercises[idx].name
            }
        }
        let groupNoRest = group.contains(where: { exercises[$0].supersetNoRest == true })
        if groupNoRest {
            let hasMore = group.contains { gIdx in
                exercises[gIdx].setsState.enumerated().contains { s, done in
                    !(gIdx == exIndex && s == setIdx) && !done
                }
            }
            if hasMore, let firstIdx = group.first {
                return exercises[firstIdx].name
            }
        }
        return nil
    }

    private func checkAllSetsCompleted(activeWorkout: WatchActiveWorkoutState, overridingSet: (exIdx: Int, setIdx: Int, isDone: Bool)?) -> Bool {
        for (exIdx, exercise) in activeWorkout.exercises.enumerated() {
            for (setIdx, isDone) in exercise.setsState.enumerated() {
                var state = isDone
                if let override = overridingSet, override.exIdx == exIdx, override.setIdx == setIdx {
                    state = override.isDone
                }
                if !state {
                    return false
                }
            }
        }
        return true
    }

    // MARK: - Sub-Views for Page 1 (Current Exercise)

    private func cardioControls(exercise: WatchActiveExercise, exIndex: Int, selectedSetIdx: Int) -> some View {
        let pc = (selectedSetIdx >= 0 && selectedSetIdx < exercise.performedCardios.count) ? exercise.performedCardios[selectedSetIdx] : nil
        let distance = pc?.distanceKm ?? 0.0
        let durationSec = pc?.durationSeconds ?? 0
        let durationMin = durationSec / 60
        let isStationary = exercise.isStationary

        return VStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("DISTÂNCIA")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(selectedCardioField == "distance" ? .orange : .gray)
                    
                    Spacer()
                    
                    if !isStationary && workoutManager.distance > 0 {
                        Button(action: {
                            let gpsDist = workoutManager.distance / 1000.0
                            connectivityManager.updateCardio(exerciseIndex: exIndex, setIndex: selectedSetIdx, distance: gpsDist, duration: durationSec)
                        }) {
                            Text(String(format: "GPS: %.2f km", workoutManager.distance / 1000.0))
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(.blue)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.blue.opacity(0.15))
                                .cornerRadius(4)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                
                HStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Button(action: {
                            let newDist = max(0.0, distance - 0.1)
                            connectivityManager.updateCardio(exerciseIndex: exIndex, setIndex: selectedSetIdx, distance: newDist, duration: durationSec)
                        }) {
                            Image(systemName: "minus")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 32, height: 32)
                                .background(Color.white.opacity(0.1))
                                .clipShape(Circle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .accessibilityLabel("Diminuir distância")
                        .accessibilityHint("Diminui 0.1 km")
                        
                        Text(String(format: "%.1f km", distance))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundColor(selectedCardioField == "distance" ? crownFeedbackColor : .white)
                            .scaleEffect(selectedCardioField == "distance" ? crownFeedbackScale : 1.0)
                            .animation(.spring(response: 0.2, dampingFraction: 0.5), value: crownFeedbackScale)
                            .frame(minWidth: 48, alignment: .center)
                        
                        Button(action: {
                            let newDist = distance + 0.1
                            connectivityManager.updateCardio(exerciseIndex: exIndex, setIndex: selectedSetIdx, distance: newDist, duration: durationSec)
                        }) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 32, height: 32)
                                .background(Color.white.opacity(0.1))
                                .clipShape(Circle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .accessibilityLabel("Aumentar distância")
                        .accessibilityHint("Aumenta 0.1 km")
                    }
                    .padding(3)
                    .background(selectedCardioField == "distance" ? Color.orange.opacity(0.1) : Color.white.opacity(0.04))
                    .cornerRadius(14)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(selectedCardioField == "distance" ? Color.orange.opacity(0.4) : Color.white.opacity(0.08), lineWidth: 1)
                    )
                    Spacer()
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                selectedCardioField = "distance"
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("DURAÇÃO")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(selectedCardioField == "duration" ? .orange : .gray)
                
                HStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Button(action: {
                            let newDur = max(0, durationMin - 1)
                            connectivityManager.updateCardio(exerciseIndex: exIndex, setIndex: selectedSetIdx, distance: distance, duration: newDur * 60)
                        }) {
                            Image(systemName: "minus")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 32, height: 32)
                                .background(Color.white.opacity(0.1))
                                .clipShape(Circle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .accessibilityLabel("Diminuir duração")
                        .accessibilityHint("Diminui 1 minuto")
                        
                        Text("\(durationMin) min")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundColor(selectedCardioField == "duration" ? crownFeedbackColor : .white)
                            .scaleEffect(selectedCardioField == "duration" ? crownFeedbackScale : 1.0)
                            .animation(.spring(response: 0.2, dampingFraction: 0.5), value: crownFeedbackScale)
                            .frame(minWidth: 48, alignment: .center)
                        
                        Button(action: {
                            let newDur = durationMin + 1
                            connectivityManager.updateCardio(exerciseIndex: exIndex, setIndex: selectedSetIdx, distance: distance, duration: newDur * 60)
                        }) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 32, height: 32)
                                .background(Color.white.opacity(0.1))
                                .clipShape(Circle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .accessibilityLabel("Aumentar duração")
                        .accessibilityHint("Aumenta 1 minuto")
                    }
                    .padding(3)
                    .background(selectedCardioField == "duration" ? Color.orange.opacity(0.1) : Color.white.opacity(0.04))
                    .cornerRadius(14)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(selectedCardioField == "duration" ? Color.orange.opacity(0.4) : Color.white.opacity(0.08), lineWidth: 1)
                    )
                    Spacer()
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                selectedCardioField = "duration"
            }
        }
    }

    private func getHeartRateZone(bpm: Double) -> (name: String, color: Color, level: Int) {
        if bpm <= 0 { return ("--", .gray, 0) }
        if bpm < 115 { return ("Z1 Recup", .blue, 1) }
        if bpm < 138 { return ("Z2 Queima", .green, 2) }
        if bpm < 156 { return ("Z3 Cardio", .yellow, 3) }
        if bpm < 175 { return ("Z4 Limiar", .orange, 4) }
        return ("Z5 Pico", .red, 5)
    }

    private func strengthSummaryControls(exercise: WatchActiveExercise, exIndex: Int, selectedSetIdx: Int) -> some View {
        let setWeight = exercise.weightForSet(selectedSetIdx)
        let setReps = exercise.repsForSet(selectedSetIdx)
        let lastPerf = WatchDataCache.shared.getLastExercisePerformance(exerciseName: exercise.name)

        return VStack(spacing: 3) {
            HStack(spacing: 6) {
                // Weight Info Block (Tappable for Plate Calculator)
                Button(action: {
                    showPlateCalculator = true
                    #if canImport(WatchKit)
                    hapticManager.play(.light)
                    #endif
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "dumbbell.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.orange)
                        Text(String(format: "%.1f kg", setWeight))
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundColor(crownFeedbackColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .scaleEffect(crownFeedbackScale)
                            .animation(.spring(response: 0.2, dampingFraction: 0.5), value: crownFeedbackScale)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 6)
                    .background(Color.white.opacity(0.07))
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.orange.opacity(0.28), lineWidth: 0.6)
                    )
                }
                .buttonStyle(PlainButtonStyle())

                // Reps / Time Info Block
                HStack(spacing: 4) {
                    Image(systemName: exercise.measurementType == "time" ? "timer" : "arrow.3.trianglepath")
                        .font(.system(size: 10))
                        .foregroundColor(.orange)
                    Text(exercise.measurementType == "time" ? "\(setReps)s" : "\(setReps) reps")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .padding(.horizontal, 6)
                .background(Color.white.opacity(0.07))
                .cornerRadius(10)
            }

            if let prev = lastPerf, exercise.measurementType != "time" {
                let prevW = prev.weight.truncatingRemainder(dividingBy: 1) == 0
                    ? String(format: "%.0f", prev.weight)
                    : String(format: "%.1f", prev.weight)
                let beatingPrev = setWeight > prev.weight || (setWeight == prev.weight && setReps > prev.reps)
                HStack(spacing: 3) {
                    Text("Última: \(prevW)kg × \(prev.reps)")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundColor(.gray)
                    if beatingPrev {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 9))
                            .foregroundColor(.green)
                    }
                }
            }
        }
    }

    private func strengthAdjustControls(exercise: WatchActiveExercise, exIndex: Int, selectedSetIdx: Int) -> some View {
        let isFailure = (selectedSetIdx >= 0 && selectedSetIdx < exercise.failureReport.count) ? exercise.failureReport[selectedSetIdx] : false
        let failureRep = (selectedSetIdx >= 0 && selectedSetIdx < exercise.failureReps.count) ? exercise.failureReps[selectedSetIdx] : nil
        let setWeight = exercise.weightForSet(selectedSetIdx)
        let setReps = exercise.repsForSet(selectedSetIdx)

        return VStack(spacing: 6) {
            // Fast Touch Controls for Weight & Reps
            if exercise.measurementType != "time" {
                VStack(spacing: 3) {
                    // Weight Fast Increment/Decrement (-2.5, -1.0, +1.0, +2.5 kg)
                    HStack(spacing: 3) {
                        Button(action: {
                            let newW = max(0.0, setWeight - 2.5)
                            connectivityManager.updateExerciseSetWeightReps(exerciseIndex: exIndex, setIndex: selectedSetIdx, weight: newW, reps: setReps)
                            #if canImport(WatchKit)
                            hapticManager.play(.light)
                            #endif
                        }) {
                            Text("-2.5")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.orange)
                                .frame(maxWidth: .infinity)
                                .frame(height: 24)
                                .background(Color.orange.opacity(0.12))
                                .cornerRadius(6)
                        }
                        .buttonStyle(PlainButtonStyle())

                        Button(action: {
                            let newW = max(0.0, setWeight - 1.0)
                            connectivityManager.updateExerciseSetWeightReps(exerciseIndex: exIndex, setIndex: selectedSetIdx, weight: newW, reps: setReps)
                            #if canImport(WatchKit)
                            hapticManager.play(.light)
                            #endif
                        }) {
                            Text("-1.0")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.orange)
                                .frame(maxWidth: .infinity)
                                .frame(height: 24)
                                .background(Color.orange.opacity(0.12))
                                .cornerRadius(6)
                        }
                        .buttonStyle(PlainButtonStyle())

                        Button(action: {
                            let newW = setWeight + 1.0
                            connectivityManager.updateExerciseSetWeightReps(exerciseIndex: exIndex, setIndex: selectedSetIdx, weight: newW, reps: setReps)
                            #if canImport(WatchKit)
                            hapticManager.play(.light)
                            #endif
                        }) {
                            Text("+1.0")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.orange)
                                .frame(maxWidth: .infinity)
                                .frame(height: 24)
                                .background(Color.orange.opacity(0.12))
                                .cornerRadius(6)
                        }
                        .buttonStyle(PlainButtonStyle())

                        Button(action: {
                            let newW = setWeight + 2.5
                            connectivityManager.updateExerciseSetWeightReps(exerciseIndex: exIndex, setIndex: selectedSetIdx, weight: newW, reps: setReps)
                            #if canImport(WatchKit)
                            hapticManager.play(.light)
                            #endif
                        }) {
                            Text("+2.5")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.orange)
                                .frame(maxWidth: .infinity)
                                .frame(height: 24)
                                .background(Color.orange.opacity(0.12))
                                .cornerRadius(6)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }

                    // Reps Fast Increment/Decrement (-1, +1 rep)
                    HStack(spacing: 4) {
                        Button(action: {
                            let newR = max(1, setReps - 1)
                            connectivityManager.updateExerciseSetWeightReps(exerciseIndex: exIndex, setIndex: selectedSetIdx, weight: setWeight, reps: newR)
                            #if canImport(WatchKit)
                            hapticManager.play(.light)
                            #endif
                        }) {
                            HStack(spacing: 2) {
                                Image(systemName: "minus")
                                    .font(.system(size: 8, weight: .bold))
                                Text("1 rep")
                                    .font(.system(size: 8, weight: .bold))
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 22)
                            .background(Color.white.opacity(0.08))
                            .cornerRadius(6)
                        }
                        .buttonStyle(PlainButtonStyle())

                        Button(action: {
                            let newR = setReps + 1
                            connectivityManager.updateExerciseSetWeightReps(exerciseIndex: exIndex, setIndex: selectedSetIdx, weight: setWeight, reps: newR)
                            #if canImport(WatchKit)
                            hapticManager.play(.light)
                            #endif
                        }) {
                            HStack(spacing: 2) {
                                Image(systemName: "plus")
                                    .font(.system(size: 8, weight: .bold))
                                Text("1 rep")
                                    .font(.system(size: 8, weight: .bold))
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 22)
                            .background(Color.white.opacity(0.08))
                            .cornerRadius(6)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }

            // Quick Copy Previous Set Button (when on set 2+)
            if selectedSetIdx > 0 && exercise.measurementType != "time" {
                let prevWeight = exercise.weightForSet(selectedSetIdx - 1)
                let prevReps = exercise.repsForSet(selectedSetIdx - 1)
                Button(action: {
                    connectivityManager.updateExerciseSetWeightReps(
                        exerciseIndex: exIndex,
                        setIndex: selectedSetIdx,
                        weight: prevWeight,
                        reps: prevReps
                    )
                    hapticManager.play(.light)
                }) {
                    HStack(spacing: 3) {
                        Image(systemName: "doc.on.doc.fill")
                            .font(.system(size: 8))
                        Text("Repetir S\(selectedSetIdx) (\(String(format: "%.1f", prevWeight))kg × \(prevReps))")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .foregroundColor(.orange)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.orange.opacity(0.12))
                    .cornerRadius(6)
                }
                .buttonStyle(PlainButtonStyle())
            }
            
            if exercise.measurementType == "time" {
                HStack(spacing: 6) {
                    Button(action: {
                        isTimeTimerRunning.toggle()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: isTimeTimerRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(isTimeTimerRunning ? .orange : .green)
                            
                            let timeToShow = timeTimerElapsed > 0 ? timeTimerElapsed : setReps
                            Text(String(format: "%02d:%02d", timeToShow / 60, timeToShow % 60))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.08))
                        .cornerRadius(6)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    if timeTimerElapsed > 0 {
                        Button(action: {
                            resetTimeTimer()
                        }) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.gray)
                                .frame(width: 24, height: 22)
                                .background(Color.white.opacity(0.08))
                                .cornerRadius(6)
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        Button(action: {
                            // Record time
                            connectivityManager.updateExerciseSetWeightReps(exerciseIndex: exIndex, setIndex: selectedSetIdx, weight: setWeight, reps: timeTimerElapsed)
                            #if canImport(WatchKit)
                            hapticManager.playSetCompleted()
                            #endif
                            resetTimeTimer()
                        }) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.green)
                                .frame(width: 24, height: 22)
                                .background(Color.white.opacity(0.08))
                                .cornerRadius(6)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.top, 2)
            }
            
            // Compact Failure Toggle
            Button(action: {
                #if canImport(WatchKit)
                if !isFailure {
                    hapticManager.playFailureRegistered()
                } else {
                    hapticManager.playFailureRemoved()
                }
                #endif
                connectivityManager.updateFailure(exerciseIndex: exIndex, setIndex: selectedSetIdx, isFailure: !isFailure, failureRep: nil)
            }) {
                HStack(spacing: 4) {
                    Image(systemName: isFailure ? "xmark.octagon.fill" : "xmark.octagon")
                        .font(.system(size: 9))
                    Text(isFailure ? "FALHA REGISTRADA" : "REGISTRAR FALHA")
                        .font(.system(size: 9, weight: .black))
                }
                .foregroundColor(isFailure ? .red : .gray)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(isFailure ? Color.red.opacity(0.12) : Color.white.opacity(0.04))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isFailure ? Color.red.opacity(0.3) : Color.white.opacity(0.06), lineWidth: 1)
                )
            }
            .buttonStyle(PlainButtonStyle())
            .accessibilityLabel(isFailure ? "Falha registrada" : "Registrar falha")
            .accessibilityHint(isFailure ? "Toque para remover falha" : "Toque para registrar falha nesta série")
            
            if isFailure {
                VStack(alignment: .leading, spacing: 2) {
                    Text("REPETIÇÃO DA FALHA")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(.red)
                    
                    HStack {
                        Spacer()
                        HStack(spacing: 8) {
                            Button(action: {
                                let current = failureRep ?? setReps
                                let newR = max(1, current - 1)
                                connectivityManager.updateFailure(exerciseIndex: exIndex, setIndex: selectedSetIdx, isFailure: true, failureRep: newR)
                            }) {
                                Image(systemName: "minus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.red)
                                    .frame(width: 32, height: 32)
                                    .background(Color.red.opacity(0.1))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            Text("\(failureRep ?? setReps)")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .frame(minWidth: 48, alignment: .center)
                            
                            Button(action: {
                                let current = failureRep ?? setReps
                                let newR = current + 1
                                connectivityManager.updateFailure(exerciseIndex: exIndex, setIndex: selectedSetIdx, isFailure: true, failureRep: newR)
                            }) {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.red)
                                    .frame(width: 32, height: 32)
                                    .background(Color.red.opacity(0.1))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        .padding(3)
                        .background(Color.red.opacity(0.12))
                        .cornerRadius(14)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(Color.red.opacity(0.3), lineWidth: 1)
                        )
                        Spacer()
                    }
                }
            }
        }
    }
    
    // MARK: - Battery Indicator View
    
    private func batteryIndicatorView() -> some View {
        HStack(spacing: 4) {
            Image(systemName: batterySaver.batteryState == .charging ? "battery.charging.fill" : "battery.fill")
                .font(.system(size: 8))
                .foregroundColor(batteryColor())
            
            Text("\(batterySaver.batteryPercentage)%")
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(batteryColor())
            
            if batterySaver.isBatterySaverEnabled {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 7))
                    .foregroundColor(.yellow)
            }
            
            // Sync indicator
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 7))
                .foregroundColor(.blue)
                .opacity(syncIndicatorOpacity)
                .rotationEffect(.degrees(syncIndicatorOpacity > 0 ? 360 : 0))
                .animation(syncIndicatorOpacity > 0 ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: syncIndicatorOpacity)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(batterySaver.isCriticalBattery ? Color.red.opacity(0.2) : Color.white.opacity(0.05))
        .cornerRadius(6)
        .accessibilityLabel(accessibilityLabelForBattery())
        .accessibilityHint(batterySaver.isBatterySaverEnabled ? "Modo economia de bateria ativado" : "")
    }
    
    private func accessibilityLabelForBattery() -> String {
        var label = "Bateria: \(batterySaver.batteryPercentage)%"
        if batterySaver.batteryState == .charging {
            label += ", carregando"
        }
        if batterySaver.isCriticalBattery {
            label += ", bateria crítica"
        } else if batterySaver.isLowBattery {
            label += ", bateria baixa"
        }
        return label
    }
    
    private func batteryColor() -> Color {
        if batterySaver.isCriticalBattery {
            return .red
        } else if batterySaver.isLowBattery {
            return .orange
        } else if batterySaver.isBatterySaverEnabled {
            return .yellow
        } else {
            return .green
        }
    }
    
    private func showSyncIndicator() {
        withAnimation {
            syncIndicatorOpacity = 1.0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation {
                syncIndicatorOpacity = 0.0
            }
        }
    }
    
    // MARK: - Accessibility Helpers
    
    private func accessibilityLabelForSet(setIndex: Int, isCompleted: Bool, isFailure: Bool, isSelected: Bool) -> String {
        var label = "Série \(setIndex + 1)"
        if isCompleted {
            label += ", concluída"
        }
        if isFailure {
            label += ", falha registrada"
        }
        if isSelected {
            label += ", selecionada"
        }
        return label
    }
    
    // MARK: - Workout Progress Indicator
    
    private func workoutProgressView(activeWorkout: WatchActiveWorkoutState) -> some View {
        let totalExercises = activeWorkout.exercises.count
        let currentExerciseIndex = activeWorkout.currentExerciseIndex + 1
        let totalSets = activeWorkout.exercises.reduce(0) { $0 + $1.sets }
        let completedSets = activeWorkout.exercises.reduce(0) { $0 + $1.setsState.filter { $0 }.count }
        let progress = totalSets > 0 ? Double(completedSets) / Double(totalSets) : 0.0
        
        return VStack(spacing: 3) {
            HStack(spacing: 8) {
                // Exercise progress
                HStack(spacing: 3) {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(.orange)
                    Text("\(currentExerciseIndex)/\(totalExercises)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white.opacity(0.9))
                }

                Spacer()

                // Sets progress
                HStack(spacing: 3) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(.green)
                    Text("\(completedSets)/\(totalSets)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white.opacity(0.9))
                }
            }

            // Progress bar
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                        .frame(height: 4)

                    Capsule()
                        .fill(LinearGradient(
                            colors: [Color.orange, Color.green],
                            startPoint: .leading,
                            endPoint: .trailing
                        ))
                        .frame(width: max(0, geometry.size.width * progress), height: 4)
                        .animation(.easeInOut(duration: 0.25), value: progress)
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 4)
        .accessibilityLabel("Progresso do treino: exercício \(currentExerciseIndex) de \(totalExercises), \(completedSets) de \(totalSets) séries concluídas")
        .accessibilityValue("\(Int(progress * 100))%")
    }

    private func currentExercisePageView(activeWorkout: WatchActiveWorkoutState) -> some View {
        let exIndex = activeWorkout.currentExerciseIndex
        
        return ScrollView {
            VStack(spacing: 5) {
            // Battery Indicator (only show when low, critical, or power-saver to keep top compact)
            if !isLuminanceReduced && (batterySaver.isLowBattery || batterySaver.isCriticalBattery || batterySaver.isBatterySaverEnabled) {
                batteryIndicatorView()
                    .padding(.horizontal, 4)
                    .padding(.top, 1)
            }
            
            // Workout Progress
            workoutProgressView(activeWorkout: activeWorkout)
                .padding(.bottom, 1)
            
            if exIndex >= 0 && exIndex < activeWorkout.exercises.count {
                let exercise = activeWorkout.exercises[exIndex]
                let isCardio = exercise.isCardio
                let themeAccent = muscleColor(for: exercise.muscle)
                
                VStack(spacing: 4) {
                    // 1. Exercise Info Header with Navigation Chevrons & Notes button
                    HStack(alignment: .center) {
                        Button(action: {
                            connectivityManager.changeExercise(to: exIndex - 1)
                        }) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(themeAccent)
                        }
                        .disabled(exIndex == 0 || isLuminanceReduced)
                        .opacity(isLuminanceReduced ? 0.0 : (exIndex == 0 ? 0.2 : 1.0))
                        .buttonStyle(PlainButtonStyle())
                        .frame(width: 24, height: 24)
                        
                        Spacer()
                        
                        VStack(alignment: .center, spacing: 1) {
                            HStack(spacing: 4) {
                                Text(exercise.name)
                                    .font(.system(size: 14, weight: .heavy))
                                    .foregroundColor(themeAccent)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                
                                Button(action: {
                                    showNotesSheet = true
                                    #if canImport(WatchKit)
                                    hapticManager.play(.light)
                                    #endif
                                }) {
                                    Image(systemName: "square.and.pencil")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(.gray)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            
                            HStack(spacing: 4) {
                                Text(exercise.muscle)
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundColor(.gray)
                                
                                if let exec = exercise.executionType, !exec.isEmpty {
                                    Text("•")
                                        .font(.system(size: 9))
                                        .foregroundColor(.gray)
                                    Text(exec)
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundColor(.blue)
                                }
                            }
                        }
                        
                        Spacer()
                        
                        Button(action: {
                            connectivityManager.changeExercise(to: exIndex + 1)
                        }) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(themeAccent)
                        }
                        .disabled(exIndex + 1 >= activeWorkout.exercises.count || isLuminanceReduced)
                        .opacity(isLuminanceReduced ? 0.0 : (exIndex + 1 >= activeWorkout.exercises.count ? 0.2 : 1.0))
                        .buttonStyle(PlainButtonStyle())
                        .frame(width: 24, height: 24)
                    }
                    .padding(.horizontal, 2)
                    .gesture(
                        DragGesture()
                            .onEnded { value in
                                let threshold: CGFloat = 50
                                if value.translation.width > threshold && exIndex > 0 {
                                    // Swipe right - previous exercise
                                    connectivityManager.changeExercise(to: exIndex - 1)
                                } else if value.translation.width < -threshold && exIndex + 1 < activeWorkout.exercises.count {
                                    // Swipe left - next exercise
                                    connectivityManager.changeExercise(to: exIndex + 1)
                                }
                            }
                    )
                    
                    // 1.5 Bi-set badge when exercise belongs to a superset group
                    let supersetIndices = supersetGroupIndices(for: exIndex, in: activeWorkout.exercises)
                    if supersetIndices.count > 1,
                       let posInGroup = supersetIndices.firstIndex(of: exIndex) {
                        let nextPartnerIdx = supersetIndices[(posInGroup + 1) % supersetIndices.count]
                        let partnerName = activeWorkout.exercises[nextPartnerIdx].name
                        HStack(spacing: 4) {
                            Image(systemName: "link")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.cyan)
                            Text("BI-SET \(posInGroup + 1)/\(supersetIndices.count) • \(partnerName)")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(.cyan)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.cyan.opacity(0.16))
                        .cornerRadius(7)
                    }

                    // 2. Compact Horizontal Sets Row (Tappable circles/capsules)
                    let activeSetIdx = getSelectedSetIndex(for: exercise, index: exIndex)
                    
                    HStack(spacing: 4) {
                        ForEach(0..<exercise.sets, id: \.self) { setIndex in
                            let isCompleted = setIndex < exercise.setsState.count ? exercise.setsState[setIndex] : false
                            let isSelected = setIndex == activeSetIdx
                            let isFailure = setIndex < exercise.failureReport.count ? exercise.failureReport[setIndex] : false
                            let checkmarkColor = isCardio ? Color.blue : Color.green
                            
                            Button(action: {
                                // Tap selects the set. If already selected, taps toggle/complete it!
                                if isSelected {
                                    let failureRep = (activeSetIdx >= 0 && activeSetIdx < exercise.failureReps.count) ? exercise.failureReps[activeSetIdx] : nil
                                    let pc = (activeSetIdx >= 0 && activeSetIdx < exercise.performedCardios.count) ? exercise.performedCardios[activeSetIdx] : nil
                                    
                                    #if canImport(WatchKit)
                                    if !isCompleted {
                                        if isFailure {
                                            hapticManager.playFailureRegistered()
                                        } else {
                                            hapticManager.playSetCompleted()
                                        }
                                    } else {
                                        hapticManager.playSetUncompleted()
                                    }
                                    #endif

                                    connectivityManager.toggleSet(
                                        exerciseIndex: exIndex,
                                        setIndex: setIndex,
                                        isDone: !isCompleted,
                                        isFailure: isFailure,
                                        failureRep: failureRep,
                                        distance: pc?.distanceKm,
                                        duration: pc?.durationSeconds
                                    )
                                    
                                    showSyncIndicator()
                                    
                                    // Trigger pulse effect when failure is registered
                                    if !isCompleted && isFailure {
                                        let key = "\(exercise.name)_\(exIndex)_\(setIndex)"
                                        pulsingFailureSetIndex = key
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                            pulsingFailureSetIndex = nil
                                        }
                                    }
                                    
                                    if !isCompleted {
                                        let willCompleteWorkout = checkAllSetsCompleted(activeWorkout: activeWorkout, overridingSet: (exIdx: exIndex, setIdx: setIndex, isDone: true))
                                        if willCompleteWorkout {
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                                showSummary = true
                                            }
                                        }
                                    }
                                } else {
                                    setSelectedSetIndex(for: exercise, index: exIndex, setIndex: setIndex)
                                }
                            }) {
                                let key = "\(exercise.name)_\(exIndex)_\(setIndex)"
                                let isPulsing = pulsingFailureSetIndex == key
                                setButtonView(
                                    setIndex: setIndex,
                                    isSelected: isSelected,
                                    isCompleted: isCompleted,
                                    isFailure: isFailure,
                                    isCardio: isCardio,
                                    isPulsing: isPulsing,
                                    checkmarkColor: checkmarkColor
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        
                        // 3 Pontinhos Button for Set Options (Falha / Drop Set)
                        Button(action: {
                            showSetOptionsSheet = true
                            #if canImport(WatchKit)
                            hapticManager.play(.light)
                            #endif
                        }) {
                            Image(systemName: "ellipsis.circle.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.orange)
                                .padding(.leading, 2)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    .padding(.vertical, 2)
                    
                    // 3. Summary (Weight/Reps or Cardio) + Primary CONCLUIR SÉRIE CTA above the fold
                    VStack(spacing: 6) {
                        if isCardio {
                            cardioControls(exercise: exercise, exIndex: exIndex, selectedSetIdx: activeSetIdx)
                        } else {
                            strengthSummaryControls(exercise: exercise, exIndex: exIndex, selectedSetIdx: activeSetIdx)
                        }
                        
                        if !isLuminanceReduced {
                            Button(action: {
                                let isCompleted = (activeSetIdx >= 0 && activeSetIdx < exercise.setsState.count) ? exercise.setsState[activeSetIdx] : false
                                let isFailure = (activeSetIdx >= 0 && activeSetIdx < exercise.failureReport.count) ? exercise.failureReport[activeSetIdx] : false
                                let failureRep = (activeSetIdx >= 0 && activeSetIdx < exercise.failureReps.count) ? exercise.failureReps[activeSetIdx] : nil
                                let pc = (activeSetIdx >= 0 && activeSetIdx < exercise.performedCardios.count) ? exercise.performedCardios[activeSetIdx] : nil
                                
                                #if canImport(WatchKit)
                                if !isCompleted {
                                    if isFailure {
                                        hapticManager.playFailureRegistered()
                                    } else {
                                        hapticManager.playSetCompleted()
                                    }
                                } else {
                                    hapticManager.playSetUncompleted()
                                }
                                #endif

                                connectivityManager.toggleSet(
                                    exerciseIndex: exIndex,
                                    setIndex: activeSetIdx,
                                    isDone: !isCompleted,
                                    isFailure: isFailure,
                                    failureRep: failureRep,
                                    distance: pc?.distanceKm,
                                    duration: pc?.durationSeconds
                                )
                                        
                                if !isCompleted {
                                    let willCompleteWorkout = checkAllSetsCompleted(activeWorkout: activeWorkout, overridingSet: (exIdx: exIndex, setIdx: activeSetIdx, isDone: true))
                                    if willCompleteWorkout {
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                            showSummary = true
                                        }
                                    }
                                }
                            }) {
                                let isCompleted = (activeSetIdx >= 0 && activeSetIdx < exercise.setsState.count) ? exercise.setsState[activeSetIdx] : false
                                let isWarmup = exercise.isWarmupSet(activeSetIdx)
                                let ctaColor: Color = isCompleted ? Color.gray.opacity(0.32) : (isWarmup ? Color.orange : Color.green)
                                let supersetPartnerName = nextBiSetPartnerName(
                                    for: exIndex,
                                    setIdx: activeSetIdx,
                                    in: activeWorkout.exercises
                                )
                                let ctaTitle: String = {
                                    if isWarmup {
                                        return isCompleted ? "AQUEC. FEITO" : "CONCLUIR AQUEC."
                                    }
                                    if isCompleted {
                                        return "SÉRIE \(activeSetIdx + 1) FEITA"
                                    }
                                    if let partner = supersetPartnerName {
                                        return "IR P/ \(partner.uppercased())"
                                    }
                                    if supersetIndices.count > 1 {
                                        return "CONCLUIR RODADA"
                                    }
                                    return "CONCLUIR SÉRIE \(activeSetIdx + 1)"
                                }()
                                HStack(spacing: 5) {
                                    Image(systemName: isCompleted ? "checkmark.circle.fill" : (isWarmup ? "flame.fill" : "checkmark"))
                                        .font(.system(size: 12, weight: .black))
                                        .foregroundColor(isCompleted ? .white : .black)
                                    Text(ctaTitle)
                                        .font(.system(size: 12, weight: .black))
                                        .foregroundColor(isCompleted ? .white : .black)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(ctaColor)
                                .cornerRadius(14)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .primaryDoubleTapShortcut()
                        }

                        // 4. Fine-tuning adjustments (below CONCLUIR SÉRIE, revealed on scroll)
                        if !isCardio && !isLuminanceReduced {
                            Divider()
                                .background(Color.white.opacity(0.08))
                                .padding(.top, 2)
                            strengthAdjustControls(exercise: exercise, exIndex: exIndex, selectedSetIdx: activeSetIdx)
                        }
                    }
                }
                .padding(.horizontal, 4)
            } else {
                Text("Nenhum exercício ativo")
                    .foregroundColor(.gray)
                    .font(.caption)
            }
        }
        .padding(.bottom, 15) // Extra padding for digital crown / scroll comfortably
        }
        .focusable()
    }

    private func workoutControlsPageView(activeWorkout: WatchActiveWorkoutState) -> some View {
        let hrZone = getHeartRateZone(bpm: workoutManager.heartRate)
        
        return ScrollView {
            VStack(spacing: 8) {
                HStack(spacing: 12) {
                    VStack(spacing: 1) {
                        Text(formatDuration(elapsedSeconds))
                            .font(.system(size: 20, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                        Text(activeWorkout.paused ? "PAUSADO" : "TEMPO")
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .foregroundColor(activeWorkout.paused ? .orange : .green)
                    }
                    
                    Spacer()
                    
                    // HealthKit Metrics
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 2) {
                                Image(systemName: "heart.fill")
                                    .foregroundColor(.red)
                                    .font(.system(size: 10))
                                Text("BPM")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.gray)
                            }
                            HStack(spacing: 3) {
                                Text(workoutManager.heartRate > 0 ? "\(Int(workoutManager.heartRate))" : "--")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                if workoutManager.heartRate > 0 {
                                    Text(hrZone.name)
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(hrZone.color)
                                        .padding(.horizontal, 3)
                                        .padding(.vertical, 1)
                                        .background(hrZone.color.opacity(0.15))
                                        .cornerRadius(3)
                                }
                            }
                            if workoutManager.heartRate > 0 {
                                HRZoneBar(level: hrZone.level)
                                    .padding(.top, 2)
                                    .frame(maxWidth: 80)
                            }
                        }
                        
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 2) {
                                Image(systemName: "flame.fill")
                                    .foregroundColor(.orange)
                                    .font(.system(size: 10))
                                Text("CALORIAS")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.gray)
                            }
                            Text(workoutManager.activeCalories > 0 ? "\(Int(workoutManager.activeCalories))" : "--")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.top, 10)
                
                Divider().background(Color.white.opacity(0.1))
                
                VStack(spacing: 8) {
                    // Row 1: Pausar/Retomar + Finalizar
                    HStack(spacing: 8) {
                        controlTile(
                            icon: activeWorkout.paused ? "play.fill" : "pause.fill",
                            label: activeWorkout.paused ? "Retomar" : "Pausar",
                            color: activeWorkout.paused ? .green : .orange
                        ) {
                            lastActivityDate = Date()
                            inactivityAlertedOnce = false
                            connectivityManager.togglePause(currentlyPaused: activeWorkout.paused)
                        }

                        controlTile(
                            icon: "checkmark.seal.fill",
                            label: "Finalizar",
                            color: .green
                        ) {
                            showingFinishSheet = true
                        }
                    }

                    // Row 2: + Série + Trocar Exercício
                    HStack(spacing: 8) {
                        controlTile(
                            icon: "plus.circle.fill",
                            label: "+ Série",
                            color: .cyan
                        ) {
                            let exIdx = activeWorkout.currentExerciseIndex
                            if exIdx >= 0 && exIdx < activeWorkout.exercises.count {
                                hapticManager.playSetCompleted()
                                connectivityManager.addExtraSet(exerciseIndex: exIdx)
                                lastActivityDate = Date()
                                inactivityAlertedOnce = false
                                withAnimation { activeWorkoutPage = 1 }
                            }
                        }

                        controlTile(
                            icon: "arrow.left.arrow.right",
                            label: "Trocar",
                            color: .purple
                        ) {
                            lastActivityDate = Date()
                            inactivityAlertedOnce = false
                            showSwapExerciseSheet = true
                        }
                    }

                    // Row 3: Vibração + Adiar
                    HStack(spacing: 8) {
                        controlTile(
                            icon: hapticManager.areHapticsEnabled() ? "iphone.radiowaves.left.and.right" : "speaker.slash.fill",
                            label: hapticModeLabel,
                            color: hapticManager.areHapticsEnabled() ? .yellow : .gray
                        ) {
                            hapticModeLabel = hapticManager.cycleHapticMode()
                            lastActivityDate = Date()
                        }

                        controlTile(
                            icon: "snooze",
                            label: "Adiar",
                            color: .blue
                        ) {
                            connectivityManager.postponeWorkout()
                        }
                    }

                    // Compact Cancelar button
                    Button(action: {
                        showingCancelAlert = true
                    }) {
                        HStack(spacing: 5) {
                            Image(systemName: "trash.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text("Cancelar Treino")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.red.opacity(0.12))
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.red.opacity(0.28), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 16)
            }
        }
        .focusable()
    }

    private func controlTile(icon: String, label: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .bold))
                Text(label)
                    .font(.system(size: 11, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 4)
            .background(color.opacity(0.14))
            .cornerRadius(14)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(color.opacity(0.3), lineWidth: 0.6)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }

    @ViewBuilder
    private func activeWorkoutMainView(activeWorkout: WatchActiveWorkoutState) -> some View {
        let exIndex = activeWorkout.currentExerciseIndex
        let currentMuscle = (exIndex >= 0 && exIndex < activeWorkout.exercises.count) ? activeWorkout.exercises[exIndex].muscle : ""
        let glowColor = muscleColor(for: currentMuscle)

        ZStack {
            if !isLuminanceReduced {
                RadialGradient(
                    colors: [glowColor.opacity(0.12), Color.black],
                    center: .top,
                    startRadius: 10,
                    endRadius: 180
                )
                .ignoresSafeArea()
            }

            TabView(selection: $activeWorkoutPage) {
                // Page 0: Controles do Treino (Padrão Apple Workout: controles à esquerda)
                if !isLuminanceReduced {
                    workoutControlsPageView(activeWorkout: activeWorkout)
                        .tag(0)
                }
                
                // Page 1: Exercício Ativo & Séries (Principal no centro)
                currentExercisePageView(activeWorkout: activeWorkout)
                    .tag(1)
                
                // Page 2: Controles de Música (NowPlaying à direita)
                #if os(watchOS)
                if !isLuminanceReduced {
                    NowPlayingView()
                        .tag(2)
                }
                #endif
            }
            .tabViewStyle(.page(indexDisplayMode: .automatic))
            .focusable()
            .focused($tabViewFocus)
            .digitalCrownRotation($crownValue, from: -10000.0, through: 10000.0, sensitivity: .low, isContinuous: true, isHapticFeedbackEnabled: true)
            .onChange(of: crownValue) { newValue in
                let diff = newValue - lastCrownValue
                lastCrownValue = newValue
                
                crownAccumulator += diff
                if abs(crownAccumulator) >= 1.0 {
                    let steps = Int(crownAccumulator)
                    crownAccumulator -= Double(steps)
                    handleCrownStep(steps: steps, activeWorkout: activeWorkout)
                }
            }
            .onAppear {
                tabViewFocus = true
            }
            .onChange(of: activeWorkoutPage) { _ in
                tabViewFocus = true
            }
            
            // Floating Rest Timer
            if let restTimer = activeWorkout.restTimer, isRestTimerMinimized {
                VStack {
                    FloatingRestTimerView(restTimer: restTimer) {
                        withAnimation(.spring()) {
                            isRestTimerMinimized = false
                        }
                    }
                    .padding(.top, 2)
                    Spacer()
                }
            }
        }
    }
    
    private func handleCrownStep(steps: Int, activeWorkout: WatchActiveWorkoutState) {
        guard steps != 0 else { return }
        
        guard activeWorkout.currentExerciseIndex >= 0 && activeWorkout.currentExerciseIndex < activeWorkout.exercises.count else { return }
        let exercise = activeWorkout.exercises[activeWorkout.currentExerciseIndex]
        let isCardio = exercise.isCardio
        
        if isCardio {
            let activeSetIdx = getSelectedSetIndex(for: exercise, index: activeWorkout.currentExerciseIndex)
            let pc = activeSetIdx >= 0 && activeSetIdx < exercise.performedCardios.count ? exercise.performedCardios[activeSetIdx] : nil
            let currentDistance = pc?.distanceKm ?? 0.0
            let currentDuration = pc?.durationSeconds ?? 0
            
            if selectedCardioField == "distance" {
                let newDistance = max(0.0, currentDistance + Double(steps) * 0.1)
                connectivityManager.updateCardio(exerciseIndex: activeWorkout.currentExerciseIndex, setIndex: activeSetIdx, distance: newDistance, duration: currentDuration)
            } else {
                let newDuration = max(0, currentDuration + steps * 15) // Scroll shifts by 15s
                connectivityManager.updateCardio(exerciseIndex: activeWorkout.currentExerciseIndex, setIndex: activeSetIdx, distance: currentDistance, duration: newDuration)
            }
        } else {
            // Adjust weight by 0.5kg per step for the selected set
            let activeSetIdx = getSelectedSetIndex(for: exercise, index: activeWorkout.currentExerciseIndex)
            let currentWeight = exercise.weightForSet(activeSetIdx)
            let currentReps = exercise.repsForSet(activeSetIdx)
            let newWeight = max(0.0, (currentWeight + Double(steps) * 0.5 * 2.0).rounded() / 2.0)
            connectivityManager.updateExerciseSetWeightReps(
                exerciseIndex: activeWorkout.currentExerciseIndex,
                setIndex: activeSetIdx,
                weight: newWeight,
                reps: currentReps
            )
        }
        
        withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) {
            crownFeedbackScale = 1.15
            crownFeedbackColor = .green
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeOut(duration: 0.2)) {
                crownFeedbackScale = 1.0
                crownFeedbackColor = .white
            }
        }
    }
    
    private func handleCrownLongPress(activeWorkout: WatchActiveWorkoutState) {
        // Long press on crown toggles pause/resume
        connectivityManager.togglePause(currentlyPaused: activeWorkout.paused)
        
        #if canImport(WatchKit)
        WatchHapticManager.shared.playRestTimerFinished()
        #endif
    }
    
    // MARK: - Font Size Adjustment
    
    private func adjustFontSize(delta: Double) {
        let newScale = max(0.8, min(1.3, fontSizeScale + delta * 0.05))
        fontSizeScale = newScale
        
        // Save to UserDefaults
        UserDefaults.standard.set(fontSizeScale, forKey: "font_size_scale")
    }
    
    private func loadFontSizeScale() {
        let savedScale = UserDefaults.standard.double(forKey: "font_size_scale")
        if savedScale > 0 {
            fontSizeScale = savedScale
        }
    }
    
    // MARK: - Cinema Mode (Accelerometer-based)
    
    #if os(watchOS)
    private let motionManager = CMMotionManager()
    @State private var motionUpdateTimer: Timer?
    #endif
    
    @ViewBuilder
    private func setButtonView(
        setIndex: Int,
        isSelected: Bool,
        isCompleted: Bool,
        isFailure: Bool,
        isCardio: Bool,
        isPulsing: Bool,
        checkmarkColor: Color
    ) -> some View {
        let bgColor: Color = isSelected 
            ? (isCompleted ? .green : .orange) 
            : (isCompleted ? .green.opacity(0.15) : .white.opacity(0.04))
        let strokeColor: Color = isFailure && isPulsing 
            ? .red.opacity(0.8) 
            : (isSelected ? .white.opacity(0.8) : .white.opacity(0.06))
        
        VStack(spacing: 2) {
            Text("\(setIndex + 1)")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(isSelected ? .black : .white)
            
            if isFailure && !isCardio {
                Image(systemName: "xmark.octagon.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.red)
            } else if isCompleted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 10, weight: .bold)) // increased from 8
                    .foregroundColor(isSelected ? .black : checkmarkColor)
            } else {
                Image(systemName: "circle")
                    .font(.system(size: 10)) // increased from 8
                    .foregroundColor(isSelected ? .black.opacity(0.4) : .white.opacity(0.3))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8) // increased from 4
        .background(bgColor)
        .cornerRadius(8) // increased from 6
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(strokeColor, lineWidth: isFailure && isPulsing ? 2 : 1)
        )
        .contentShape(Rectangle()) // Makes the whole area tappable
        .accessibilityLabel(accessibilityLabelForSet(setIndex: setIndex, isCompleted: isCompleted, isFailure: isFailure, isSelected: isSelected))
    }

    private func startCinemaModeMonitoring() {
        #if os(watchOS)
        guard motionManager.isAccelerometerAvailable else { return }
        
        motionManager.accelerometerUpdateInterval = 0.5
        motionManager.startAccelerometerUpdates(to: .main) { data, error in
            guard let acceleration = data?.acceleration else { return }
            
            // Detect if wrist is down (negative z acceleration)
            let isWristDown = acceleration.z < -0.5
            
            // Enable cinema mode when wrist is down and battery saver is active
            if isWristDown && batterySaver.isBatterySaverEnabled {
                if !cinemaModeEnabled {
                    cinemaModeEnabled = true
                }
            } else {
                if cinemaModeEnabled {
                    cinemaModeEnabled = false
                }
            }
        }
        #endif
    }
    
    private func stopCinemaModeMonitoring() {
        #if os(watchOS)
        motionManager.stopAccelerometerUpdates()
        motionUpdateTimer?.invalidate()
        motionUpdateTimer = nil
        
        // Restore normal brightness
        if cinemaModeEnabled {
            cinemaModeEnabled = false
        }
        #endif
    }
    

    @ViewBuilder
    private var emptyWorkoutView: some View {
        VStack(spacing: 12) {
            Image(systemName: "figure.walk")
                .font(.system(size: 32))
                .foregroundColor(.orange)
            Text("Nenhum treino ativo")
                .foregroundColor(.gray)
                .font(.caption)
            Text("Inicie um treino no iPhone\nou nesta tela.")
                .font(.system(size: 10))
                .foregroundColor(.gray.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        .padding()
    }

    private func handleStopwatchTick() {
        if !isLuminanceReduced {
            updateStopwatch()
        }
        if let activeWorkout = connectivityManager.activeWorkout {
            if !activeWorkout.paused &&
                activeWorkout.restTimer == nil &&
                !showInactivitySheet &&
                !showingFinishSheet &&
                !inactivityAlertedOnce &&
                Date().timeIntervalSince(lastActivityDate) >= 600 {
                inactivityAlertedOnce = true
                hapticManager.playRestTimerFinished()
                showInactivitySheet = true
            }
        }
        if isTimeTimerRunning {
            timeTimerElapsed += 1
            if let activeWorkout = connectivityManager.activeWorkout {
                let exIdx = activeWorkout.currentExerciseIndex
                if exIdx >= 0 && exIdx < activeWorkout.exercises.count {
                    let exercise = activeWorkout.exercises[exIdx]
                    if timeTimerElapsed == exercise.reps {
                        hapticManager.playIsometryFinished()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var finishSheetContent: some View {
        let active = connectivityManager.activeWorkout
        let totalSets = active?.exercises.reduce(0) { $0 + $1.setsState.count } ?? 0
        let completedSets = active?.exercises.reduce(0) { $0 + $1.setsState.filter { $0 }.count } ?? 0
        FinishWorkoutSheet(
            isPresented: $showingFinishSheet,
            workoutName: active?.name ?? "",
            durationText: formatDuration(elapsedSeconds),
            completedSets: completedSets,
            totalSets: totalSets,
            onConfirm: { rpe, notes in
                hapticManager.playWorkoutFinish()
                connectivityManager.completeWorkout(rpe: rpe, notes: notes)
            },
            onDiscard: {
                showingCancelAlert = true
            }
        )
    }

    @ViewBuilder
    private var swapExerciseSheetContent: some View {
        if let activeWorkout = connectivityManager.activeWorkout,
           activeWorkout.currentExerciseIndex >= 0 && activeWorkout.currentExerciseIndex < activeWorkout.exercises.count {
            let exIdx = activeWorkout.currentExerciseIndex
            let currentEx = activeWorkout.exercises[exIdx]
            WatchSwapExerciseSheet(
                isPresented: $showSwapExerciseSheet,
                currentExerciseName: currentEx.name,
                currentMuscle: currentEx.muscle,
                library: connectivityManager.library,
                onSelect: { newEx in
                    hapticManager.playExerciseChange()
                    connectivityManager.swapExercise(exerciseIndex: exIdx, newExercise: newEx)
                    lastActivityDate = Date()
                    inactivityAlertedOnce = false
                    withAnimation { activeWorkoutPage = 1 }
                }
            )
        }
    }

    @ViewBuilder
    private var inactivitySheetContent: some View {
        WatchInactivitySheet(
            isPresented: $showInactivitySheet,
            onContinue: {
                lastActivityDate = Date()
                inactivityAlertedOnce = false
            },
            onPause: {
                if let active = connectivityManager.activeWorkout, !active.paused {
                    connectivityManager.togglePause(currentlyPaused: false)
                }
                lastActivityDate = Date()
            },
            onFinish: {
                showingFinishSheet = true
            }
        )
    }

    var body: some View {
        Group {
            if showSummary, let activeWorkout = connectivityManager.activeWorkout {
                WorkoutSummaryView(activeWorkout: activeWorkout)
            } else if let activeWorkout = connectivityManager.activeWorkout {
                if let restTimer = activeWorkout.restTimer, !isRestTimerMinimized {
                    RestTimerView(restTimer: restTimer, onMinimize: {
                        withAnimation(.spring()) {
                            isRestTimerMinimized = true
                        }
                    })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    activeWorkoutMainView(activeWorkout: activeWorkout)
                        .onAppear {
                            timerCancellable = stopwatchTimer.sink { _ in
                                elapsedSeconds += 1
                            }
                            loadFontSizeScale()
                            startCinemaModeMonitoring()
                        }
                        .onDisappear {
                            timerCancellable?.cancel()
                            stopCinemaModeMonitoring()
                        }
                }
            } else {
                emptyWorkoutView
            }
        }
        .navigationBarHidden(true) // Remove "Treino" text from the top of watch screens
        .alert(isPresented: $showingCancelAlert) {
            Alert(
                title: Text("Cancelar Treino?"),
                message: Text("Isso apagará o progresso do treino atual."),
                primaryButton: .destructive(Text("Sim")) {
                    connectivityManager.cancelWorkout()
                },
                secondaryButton: .cancel(Text("Não"))
            )
        }
        .sheet(isPresented: $showingFinishSheet) {
            finishSheetContent
        }
        .sheet(isPresented: $showPlateCalculator) {
            if let activeWorkout = connectivityManager.activeWorkout,
               activeWorkout.currentExerciseIndex >= 0 && activeWorkout.currentExerciseIndex < activeWorkout.exercises.count {
                let exercise = activeWorkout.exercises[activeWorkout.currentExerciseIndex]
                let activeSetIdx = getSelectedSetIndex(for: exercise, index: activeWorkout.currentExerciseIndex)
                let currentWeight = exercise.weightForSet(activeSetIdx)
                WatchPlateCalculatorView(targetWeight: currentWeight)
            }
        }
        .sheet(isPresented: $showNotesSheet) {
            if let activeWorkout = connectivityManager.activeWorkout,
               activeWorkout.currentExerciseIndex >= 0 && activeWorkout.currentExerciseIndex < activeWorkout.exercises.count {
                let exercise = activeWorkout.exercises[activeWorkout.currentExerciseIndex]
                WatchExerciseNotesView(
                    exerciseName: exercise.name,
                    existingNote: "",
                    onSave: { note in
                        // Future: Sync exercise specific notes
                    }
                )
            }
        }
        .sheet(isPresented: $showSetOptionsSheet) {
            if let activeWorkout = connectivityManager.activeWorkout,
               activeWorkout.currentExerciseIndex >= 0 && activeWorkout.currentExerciseIndex < activeWorkout.exercises.count {
                let exIdx = activeWorkout.currentExerciseIndex
                let exercise = activeWorkout.exercises[exIdx]
                let activeSetIdx = getSelectedSetIndex(for: exercise, index: exIdx)
                SetOptionsSheet(
                    isPresented: $showSetOptionsSheet,
                    exerciseIndex: exIdx,
                    setIndex: activeSetIdx,
                    exercise: exercise
                )
            }
        }
        .onChange(of: connectivityManager.activeWorkout?.restTimer == nil) { isFinished in
            if isFinished {
                isRestTimerMinimized = false
            }
        }
        .overlay(
            Group {
                if !connectivityManager.prExerciseNames.isEmpty {
                    VStack {
                        PRCelebrationBanner(exerciseNames: connectivityManager.prExerciseNames)
                            .transition(.asymmetric(
                                insertion: .move(edge: .top).combined(with: .opacity),
                                removal: .opacity
                            ))
                        Spacer()
                    }
                    .padding(.top, 4)
                    .animation(.spring(response: 0.4, dampingFraction: 0.7), value: connectivityManager.prExerciseNames)
                }
            }
        )
        .onAppear {
            connectivityManager.requestSync()
            updateStopwatch()
            tabViewFocus = true
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                tabViewFocus = true
            }
        }
        .onChange(of: connectivityManager.activeWorkout?.currentExerciseIndex) { _ in
            resetTimeTimer()
        }
        .onReceive(stopwatchTimer) { _ in
            handleStopwatchTick()
        }
        .onReceive(connectivityManager.$activeWorkout) { _ in
            lastActivityDate = Date()
            inactivityAlertedOnce = false
        }
        .sheet(isPresented: $showSwapExerciseSheet) {
            swapExerciseSheetContent
        }
        .sheet(isPresented: $showInactivitySheet) {
            inactivitySheetContent
        }
        .onChange(of: isLuminanceReduced) { reduced in
            if !reduced {
                updateStopwatch()
            }
        }
        .onChange(of: connectivityManager.prExerciseNames) { names in
            if !names.isEmpty {
                #if canImport(WatchKit)
                WatchHapticManager.shared.play(.warning, bypassThrottle: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    WatchHapticManager.shared.play(.success, bypassThrottle: true)
                }
                #endif
            }
        }
    }

    private func updateStopwatch() {
        if let activeWorkout = connectivityManager.activeWorkout, !activeWorkout.paused {
            let currentTimeMs = Int64(Date().timeIntervalSince1970 * 1000)
            let diff = currentTimeMs - activeWorkout.startTime
            let seconds = Int(clamping: diff / 1000)
            
            // Auto-adjust refresh interval for long workouts to save battery
            if seconds > 1800 && !isLongWorkout {
                isLongWorkout = true
                uiRefreshInterval = 5.0 // Update UI every 5 seconds for long workouts
            } else if seconds <= 1800 && isLongWorkout {
                isLongWorkout = false
                uiRefreshInterval = 1.0 // Restore normal refresh rate
            }
            
            // Only update UI if enough time has passed based on refresh interval
            let shouldUpdateUI = seconds % max(1, Int(uiRefreshInterval)) == 0
            
            if shouldUpdateUI {
                elapsedSeconds = max(0, seconds)
            }
        } else if let activeWorkout = connectivityManager.activeWorkout {
            elapsedSeconds = activeWorkout.elapsedSeconds
        }
    }
}
import SwiftUI

extension View {
    @ViewBuilder
    func primaryDoubleTapShortcut() -> some View {
        if #available(watchOS 11.0, *) {
            self.handGestureShortcut(.primaryAction)
        } else {
            self
        }
    }
}

struct WorkoutSummaryView: View {
    let activeWorkout: WatchActiveWorkoutState
    @StateObject var connectivityManager = WatchConnectivityManager.shared
    
    // Calcula o volume total usando o peso e reps reais de cada série concluída
    private var totalVolume: Double {
        var vol: Double = 0
        for exercise in activeWorkout.exercises where !exercise.isCardio {
            for idx in 0..<exercise.setsState.count where exercise.setsState[idx] && !exercise.isWarmupSet(idx) {
                vol += exercise.weightForSet(idx) * Double(exercise.repsForSet(idx))
            }
        }
        return vol
    }

    private var previousVolume: Double? {
        WatchDataCache.shared.getLastWorkoutVolume(routineName: activeWorkout.name)
    }

    private var volumeDeltaPercent: Int? {
        guard let prev = previousVolume, prev > 0, totalVolume > 0 else { return nil }
        return Int(round(((totalVolume - prev) / prev) * 100.0))
    }
    
    // Calcula as calorias estimadas (bem básico)
    private var estimatedCalories: Int {
        let durationMinutes = Double(activeWorkout.elapsedSeconds) / 60.0
        return Int(durationMinutes * 6.5) // ~6.5 kcal por minuto
    }
    
    private func formatDuration(_ seconds: Int) -> String {
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        if h > 0 {
            return "\(h)h \(m)m"
        } else {
            return "\(m) min"
        }
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                // Header
                VStack(spacing: 4) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 30))
                        .foregroundColor(.yellow)
                        .padding(.top, 8)
                    
                    Text("TREINO CONCLUÍDO!")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                    
                    Text(activeWorkout.name)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)

                    if let delta = volumeDeltaPercent {
                        let isUp = delta > 0
                        let isSame = delta == 0
                        let badgeColor: Color = isUp ? .green : (isSame ? .cyan : .orange)
                        let badgeText = isUp
                            ? "↑ +\(delta)% volume vs anterior"
                            : (isSame ? "= Mesmo volume do anterior" : "↓ \(delta)% volume vs anterior")

                        Text(badgeText)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(badgeColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(badgeColor.opacity(0.15))
                            .cornerRadius(8)
                            .padding(.top, 2)
                    }

                    if !connectivityManager.prExerciseNames.isEmpty {
                        let prCount = connectivityManager.prExerciseNames.count
                        Text("🏆 \(prCount) \(prCount == 1 ? "novo recorde!" : "novos recordes!")")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundColor(.yellow)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.yellow.opacity(0.16))
                            .cornerRadius(8)
                    }
                }
                .padding(.bottom, 4)
                
                // Stats Grid
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    StatCard(title: "Tempo", value: formatDuration(activeWorkout.elapsedSeconds), icon: "timer", color: .blue)
                    StatCard(title: "Calorias", value: "\(estimatedCalories) kcal", icon: "flame.fill", color: .orange)
                    StatCard(title: "Volume", value: String(format: "%.0f kg", totalVolume), icon: "scalemass.fill", color: .purple)
                    
                    let completedExercises = activeWorkout.exercises.filter { ex in !ex.setsState.contains(false) }.count
                    StatCard(title: "Exercícios", value: "\(completedExercises)/\(activeWorkout.exercises.count)", icon: "figure.strengthtraining.traditional", color: .green)
                }
                
                // Botão Finalizar
                Button(action: {
                    #if canImport(WatchKit)
                    WatchHapticManager.shared.play(.success)
                    #endif
                    connectivityManager.completeWorkout(rpe: 8, notes: "Concluído no Watch")
                }) {
                    Text("Finalizar Treino")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Color.green)
                        .cornerRadius(22)
                }
                .buttonStyle(PlainButtonStyle())
                .primaryDoubleTapShortcut()
                .padding(.vertical, 8)
            }
            .padding(.horizontal, 4)
        }
        .onAppear {
            #if canImport(WatchKit)
            WatchHapticManager.shared.playWorkoutFinish()
            #endif
        }
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                    .foregroundColor(color)
                Text(title)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .minimumScaleFactor(0.8)
                .lineLimit(1)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.1))
        .cornerRadius(10)
    }
}

// MARK: - Watch Plate Calculator View

struct WatchPlateCalculatorView: View {
    @Environment(\.dismiss) private var dismiss
    let targetWeight: Double
    
    @State private var barWeight: Double = 20.0 // Default Olympic bar 20kg
    
    // Standard available plates (in kg)
    let availablePlates: [Double] = [25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25]
    
    // Calculates plates needed per side
    private var platesPerSide: [(weight: Double, count: Int)] {
        let weightForPlates = max(0, targetWeight - barWeight)
        var weightPerSide = weightForPlates / 2.0
        
        var result: [(weight: Double, count: Int)] = []
        
        for plate in availablePlates {
            if weightPerSide >= plate {
                let count = Int(weightPerSide / plate)
                if count > 0 {
                    result.append((weight: plate, count: count))
                    weightPerSide -= Double(count) * plate
                }
            }
        }
        return result
    }
    
    private func plateColor(for weight: Double) -> Color {
        switch weight {
        case 25.0: return .red
        case 20.0: return .blue
        case 15.0: return .yellow
        case 10.0: return .green
        case 5.0: return .white
        case 2.5: return .orange
        case 1.25: return .purple
        default: return .gray
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("CALCULADORA DE ANILHAS")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.gray)
                        Text(String(format: "%.1f kg Total", targetWeight))
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundColor(.orange)
                    }
                    Spacer()
                }
                .padding(.horizontal, 4)
                
                // Bar selector
                HStack(spacing: 4) {
                    Button(action: {
                        barWeight = 20.0
                        #if canImport(WatchKit)
                        WatchHapticManager.shared.play(.light)
                        #endif
                    }) {
                        Text("20kg")
                            .font(.system(size: 9, weight: barWeight == 20.0 ? .bold : .regular))
                            .foregroundColor(barWeight == 20.0 ? .white : .gray)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(barWeight == 20.0 ? Color.orange.opacity(0.3) : Color.white.opacity(0.06))
                            .cornerRadius(6)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    Button(action: {
                        barWeight = 10.0
                        #if canImport(WatchKit)
                        WatchHapticManager.shared.play(.light)
                        #endif
                    }) {
                        Text("10kg")
                            .font(.system(size: 9, weight: barWeight == 10.0 ? .bold : .regular))
                            .foregroundColor(barWeight == 10.0 ? .white : .gray)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(barWeight == 10.0 ? Color.orange.opacity(0.3) : Color.white.opacity(0.06))
                            .cornerRadius(6)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    Button(action: {
                        barWeight = 0.0
                        #if canImport(WatchKit)
                        WatchHapticManager.shared.play(.light)
                        #endif
                    }) {
                        Text("Sem Barra")
                            .font(.system(size: 9, weight: barWeight == 0.0 ? .bold : .regular))
                            .foregroundColor(barWeight == 0.0 ? .white : .gray)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(barWeight == 0.0 ? Color.orange.opacity(0.3) : Color.white.opacity(0.06))
                            .cornerRadius(6)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                
                Divider().background(Color.white.opacity(0.1))
                
                // Plates Breakdown
                VStack(alignment: .leading, spacing: 4) {
                    Text("POR LADO DA BARRA:")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(.gray)
                    
                    if platesPerSide.isEmpty {
                        Text(targetWeight <= barWeight ? "Apenas o peso da barra" : "Carga muito leve para anilhas")
                            .font(.system(size: 10))
                            .foregroundColor(.gray)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(platesPerSide, id: \.weight) { item in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(plateColor(for: item.weight))
                                    .frame(width: 10, height: 10)
                                
                                Text("\(item.count)x")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                
                                Text(String(format: "%.2f kg", item.weight))
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white)
                                
                                Spacer()
                                
                                Text(String(format: "= %.1f kg", item.weight * Double(item.count)))
                                    .font(.system(size: 9))
                                    .foregroundColor(.gray)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.04))
                            .cornerRadius(6)
                        }
                    }
                }
                
                // Dismiss Button
                Button(action: {
                    dismiss()
                }) {
                    Text("Fechar")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.12))
                        .cornerRadius(8)
                }
                .buttonStyle(PlainButtonStyle())
                .padding(.top, 4)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 6)
        }
        .navigationTitle("Anilhas")
    }
}

// MARK: - Watch Exercise Notes View

struct WatchExerciseNotesView: View {
    @Environment(\.dismiss) private var dismiss
    let exerciseName: String
    let existingNote: String
    let onSave: (String) -> Void
    
    @State private var noteText: String = ""
    
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("NOTA DO EXERCÍCIO")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.gray)
                        Text(exerciseName)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.orange)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(.horizontal, 4)
                
                TextField("Fale ou digite sua nota...", text: $noteText)
                    .font(.system(size: 11))
                    .padding(6)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(8)
                
                // Quick preset tags
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        quickTagButton("Subir carga")
                        quickTagButton("Leve")
                        quickTagButton("Pesado")
                    }
                    HStack(spacing: 4) {
                        quickTagButton("Dor leve")
                        quickTagButton("Execução boa")
                    }
                }
                .padding(.top, 2)
                
                HStack(spacing: 6) {
                    Button(action: {
                        dismiss()
                    }) {
                        Text("Cancelar")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.gray)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.08))
                            .cornerRadius(8)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    Button(action: {
                        onSave(noteText)
                        #if canImport(WatchKit)
                        WatchHapticManager.shared.play(.success)
                        #endif
                        dismiss()
                    }) {
                        Text("Salvar")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(Color.orange)
                            .cornerRadius(8)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 6)
        }
        .navigationTitle("Nota")
        .onAppear {
            noteText = existingNote
        }
    }
    
    private func quickTagButton(_ tag: String) -> some View {
        Button(action: {
            if noteText.isEmpty {
                noteText = tag
            } else {
                noteText += ", \(tag)"
            }
            #if canImport(WatchKit)
            WatchHapticManager.shared.play(.light)
            #endif
        }) {
            Text(tag)
                .font(.system(size: 8, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.06))
                .cornerRadius(6)
        }
        .buttonStyle(PlainButtonStyle())
    }
}
struct FloatingRestTimerView: View {
    let restTimer: WatchRestTimer
    let onMaximize: () -> Void
    @StateObject var connectivityManager = WatchConnectivityManager.shared
    @State private var timeRemaining: Int = 0
    @State private var timer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onMaximize) {
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.orange)
                    Text("\(timeRemaining / 60):\(String(format: "%02d", timeRemaining % 60))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                }
            }
            .buttonStyle(PlainButtonStyle())

            Spacer()

            Button(action: {
                connectivityManager.adjustRestTimer(by: -15)
                #if canImport(WatchKit)
                WatchHapticManager.shared.play(.light)
                #endif
            }) {
                Text("-15")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.15))
                    .cornerRadius(6)
            }
            .buttonStyle(PlainButtonStyle())

            Button(action: {
                connectivityManager.adjustRestTimer(by: 15)
                #if canImport(WatchKit)
                WatchHapticManager.shared.play(.light)
                #endif
            }) {
                Text("+15")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.15))
                    .cornerRadius(6)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.7))
        .background(Color.orange.opacity(0.18))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.orange.opacity(0.35), lineWidth: 0.5)
        )
        .padding(.horizontal, 4)
        .onAppear { updateTimeRemaining() }
        .onReceive(timer) { _ in updateTimeRemaining() }
    }

    private func updateTimeRemaining() {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let diff = restTimer.endTime - now
        timeRemaining = max(0, Int(round(Double(diff) / 1000.0)))
    }
}
struct HRZoneBar: View {
    let level: Int
    
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { i in
                Rectangle()
                    .fill(i <= level ? zoneColor(for: i) : Color.white.opacity(0.1))
                    .frame(height: 4)
                    .cornerRadius(2)
            }
        }
    }
    
    private func zoneColor(for level: Int) -> Color {
        switch level {
        case 1: return .blue
        case 2: return .green
        case 3: return .yellow
        case 4: return .orange
        case 5: return .red
        default: return .gray
        }
    }
}

// MARK: - Set Options Sheet (3 Pontinhos)

struct SetOptionsSheet: View {
    @Binding var isPresented: Bool
    let exerciseIndex: Int
    let setIndex: Int
    let exercise: WatchActiveExercise
    @StateObject var connectivityManager = WatchConnectivityManager.shared
    let hapticManager = WatchHapticManager.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Opções - Série \(setIndex + 1)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.top, 4)

                let safeSetIndex = max(0, min(setIndex, exercise.sets - 1))
                let isFailure = (safeSetIndex >= 0 && safeSetIndex < exercise.failureReport.count) ? exercise.failureReport[safeSetIndex] : false

                // Toggle Failure Button
                Button(action: {
                    let newFailure = !isFailure
                    connectivityManager.updateFailure(
                        exerciseIndex: exerciseIndex,
                        setIndex: safeSetIndex,
                        isFailure: newFailure,
                        failureRep: newFailure ? exercise.reps : nil
                    )
                    #if canImport(WatchKit)
                    if newFailure {
                        hapticManager.playFailureRegistered()
                    } else {
                        hapticManager.playSetUncompleted()
                    }
                    #endif
                    isPresented = false
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: isFailure ? "xmark.octagon.fill" : "flame.fill")
                            .font(.system(size: 12))
                            .foregroundColor(isFailure ? .red : .orange)
                        Text(isFailure ? "Remover Falha" : "Marcar Falha")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(isFailure ? Color.red.opacity(0.18) : Color.orange.opacity(0.18))
                    .cornerRadius(8)
                }
                .buttonStyle(PlainButtonStyle())

                // Add Drop Set Button
                Button(action: {
                    let baseWeight = exercise.weightForSet(safeSetIndex)
                    let dropWeight = max(0.5, (baseWeight * 0.8 * 2.0).rounded() / 2.0)
                    let dropReps = exercise.repsForSet(safeSetIndex)
                    connectivityManager.addDropSet(
                        exerciseIndex: exerciseIndex,
                        setIndex: safeSetIndex,
                        dropWeight: dropWeight,
                        dropReps: dropReps
                    )
                    #if canImport(WatchKit)
                    hapticManager.play(.medium)
                    #endif
                    isPresented = false
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.forward.square.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.purple)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Adicionar Drop Set")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                            let baseW = exercise.weightForSet(safeSetIndex)
                            let dropW = max(0.5, (baseW * 0.8 * 2.0).rounded() / 2.0)
                            Text("Carga: \(String(format: "%.1f", dropW))kg (-20%)")
                                .font(.system(size: 8))
                                .foregroundColor(.purple.opacity(0.8))
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.purple.opacity(0.18))
                    .cornerRadius(8)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 4)
        }
    }
}

struct WatchSwapExerciseSheet: View {
    @Binding var isPresented: Bool
    let currentExerciseName: String
    let currentMuscle: String
    let library: [WatchLibraryExercise]
    let onSelect: (WatchLibraryExercise) -> Void

    private var alternatives: [WatchLibraryExercise] {
        let sameMuscle = library.filter {
            $0.muscle.lowercased() == currentMuscle.lowercased() &&
            $0.name.lowercased() != currentExerciseName.lowercased()
        }
        if !sameMuscle.isEmpty { return sameMuscle }
        return library.filter { $0.name.lowercased() != currentExerciseName.lowercased() }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text("Trocar Exercício")
                    .font(.system(size: 13, weight: .black))
                    .foregroundColor(.white)
                Text(currentMuscle.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.purple)

                if alternatives.isEmpty {
                    Text("Nenhuma alternativa sincronizada.")
                        .font(.system(size: 10))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 12)
                } else {
                    ForEach(alternatives) { ex in
                        Button(action: {
                            onSelect(ex)
                            isPresented = false
                        }) {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(ex.name)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(.white)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Text(ex.muscle)
                                        .font(.system(size: 8))
                                        .foregroundColor(.gray)
                                }
                                Spacer()
                                Image(systemName: "arrow.right.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundColor(.purple)
                            }
                            .padding(8)
                            .background(Color.white.opacity(0.06))
                            .cornerRadius(10)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

struct WatchInactivitySheet: View {
    @Binding var isPresented: Bool
    let onContinue: () -> Void
    let onPause: () -> Void
    let onFinish: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 20))
                    .foregroundColor(.orange)
                Text("Ainda treinando?")
                    .font(.system(size: 14, weight: .black))
                    .foregroundColor(.white)
                Text("Faz 10 min sem registrar séries.")
                    .font(.system(size: 10))
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)

                Button(action: {
                    onContinue()
                    isPresented = false
                }) {
                    Text("Continuar")
                        .font(.system(size: 12, weight: .black))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.green)
                        .cornerRadius(12)
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: {
                    onPause()
                    isPresented = false
                }) {
                    Text("Pausar Treino")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.orange)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.orange.opacity(0.15))
                        .cornerRadius(10)
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: {
                    isPresented = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        onFinish()
                    }
                }) {
                    Text("Finalizar")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.12))
                        .cornerRadius(10)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(8)
        }
    }
}
