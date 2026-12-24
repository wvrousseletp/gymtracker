import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Today Routine Widget

struct TodayRoutineEntry: TimelineEntry {
    let date: Date
    let routineName: String
    let exerciseCount: Int
    let exercises: [String]
    let isCompletedToday: Bool
    let streakWeeks: Int
    let weeklyGoal: Int
    let currentWeekCount: Int
    let weekdaysTrained: [Int]
    let weekdaysRest: [Int]
    let waterCurrentMl: Int
    let waterTargetMl: Int
}

private struct ScheduledRoutinePayload: Decodable {
    let name: String
    let exerciseCount: Int
    let exercises: [String]
}

private func isSameISOWeek(_ a: Date, _ b: Date) -> Bool {
    var isoCalendar = Calendar(identifier: .iso8601)
    isoCalendar.timeZone = Calendar.current.timeZone
    let compA = isoCalendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: a)
    let compB = isoCalendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: b)
    return compA.yearForWeekOfYear == compB.yearForWeekOfYear && compA.weekOfYear == compB.weekOfYear
}

struct TodayRoutineProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayRoutineEntry {
        TodayRoutineEntry(
            date: Date(),
            routineName: "Peito e Tríceps",
            exerciseCount: 5,
            exercises: ["Supino Reto", "Tríceps Pulley", "Crucifixo Inclinado"],
            isCompletedToday: false,
            streakWeeks: 4,
            weeklyGoal: 5,
            currentWeekCount: 3,
            weekdaysTrained: [1, 2, 4],
            weekdaysRest: [3],
            waterCurrentMl: 1500,
            waterTargetMl: 3000
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayRoutineEntry) -> ()) {
        let entry = TodayRoutineEntry(
            date: Date(),
            routineName: "Peito e Tríceps",
            exerciseCount: 5,
            exercises: ["Supino Reto", "Tríceps Pulley", "Crucifixo Inclinado"],
            isCompletedToday: false,
            streakWeeks: 4,
            weeklyGoal: 5,
            currentWeekCount: 3,
            weekdaysTrained: [1, 2, 4],
            weekdaysRest: [3],
            waterCurrentMl: 1500,
            waterTargetMl: 3000
        )
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayRoutineEntry>) -> ()) {
        let sharedDefaults = UserDefaults(suiteName: "group.com.vicente.losmooscles")
        let standardDefaults = UserDefaults.standard
        let now = Date()
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        let todayStr = formatter.string(from: now)

        var upcomingSchedule: [String: ScheduledRoutinePayload]? = nil
        if let rawSchedule = sharedDefaults?.string(forKey: "widgetUpcomingSchedule"),
           let data = rawSchedule.data(using: .utf8) {
            upcomingSchedule = try? JSONDecoder().decode([String: ScheduledRoutinePayload].self, from: data)
        }

        let storedRoutineName = sharedDefaults?.string(forKey: "todayRoutineName") ?? "Dia de Descanso"
        let storedCount = sharedDefaults?.integer(forKey: "todayRoutineExerciseCount") ?? 0
        let storedExercises = sharedDefaults?.stringArray(forKey: "todayRoutineExercises") ?? []
        let savedDateStr = sharedDefaults?.string(forKey: "todayRoutineDate") ?? ""
        let savedDate = formatter.date(from: savedDateStr)
        let isSavedFromToday = (savedDateStr == todayStr)
        let isSavedInCurrentWeek: Bool = {
            guard let savedDate = savedDate else { return true }
            return isSameISOWeek(savedDate, now)
        }()

        let todayScheduled = upcomingSchedule?[todayStr]
        let routineName: String = isSavedFromToday
            ? storedRoutineName
            : (todayScheduled?.name ?? (upcomingSchedule != nil ? "Dia de Descanso" : storedRoutineName))
        let count: Int = isSavedFromToday
            ? storedCount
            : (todayScheduled?.exerciseCount ?? (upcomingSchedule != nil ? 0 : storedCount))
        let exercises: [String] = isSavedFromToday
            ? storedExercises
            : (todayScheduled?.exercises ?? (upcomingSchedule != nil ? [] : storedExercises))

        let isCompletedToday = isSavedFromToday && (sharedDefaults?.bool(forKey: "todayRoutineCompleted") ?? false)
        let streakWeeks = sharedDefaults?.integer(forKey: "widgetStreakWeeks") ?? 0
        var weeklyGoal = sharedDefaults?.integer(forKey: "widgetWeeklyGoal") ?? 5
        if weeklyGoal <= 0 { weeklyGoal = 5 }
        let storedWeekCount = sharedDefaults?.integer(forKey: "widgetCurrentWeekCount") ?? 0
        let storedWeekdaysTrained = sharedDefaults?.array(forKey: "widgetWeekdaysTrained") as? [Int] ?? []
        let storedWeekdaysRest = sharedDefaults?.array(forKey: "widgetWeekdaysRest") as? [Int] ?? []
        let plannedRestDays = sharedDefaults?.array(forKey: "widgetPlannedRestDays") as? [Int] ?? []
        let currentWeekCount = isSavedInCurrentWeek ? storedWeekCount : 0
        let weekdaysTrained = isSavedInCurrentWeek ? storedWeekdaysTrained : []
        let weekdaysRest = isSavedInCurrentWeek ? storedWeekdaysRest : plannedRestDays

        let waterDate = sharedDefaults?.string(forKey: "waterIntakeDate")
            ?? sharedDefaults?.string(forKey: "cached_water_date")
            ?? standardDefaults.string(forKey: "waterIntakeDate")
            ?? ""
        var waterCurrent = 0
        if waterDate == todayStr {
            waterCurrent = sharedDefaults?.integer(forKey: "waterIntakeCurrent") ?? 0
            if waterCurrent == 0 {
                waterCurrent = sharedDefaults?.integer(forKey: "cached_water_intake") ?? 0
            }
        }
        var waterTarget = sharedDefaults?.integer(forKey: "waterIntakeTarget") ?? 0
        if waterTarget == 0 {
            waterTarget = sharedDefaults?.integer(forKey: "cached_water_target") ?? 0
        }
        if waterTarget == 0 {
            waterTarget = 2000
        }

        var entries: [TodayRoutineEntry] = [
            TodayRoutineEntry(
                date: now,
                routineName: routineName,
                exerciseCount: count,
                exercises: exercises,
                isCompletedToday: isCompletedToday,
                streakWeeks: streakWeeks,
                weeklyGoal: weeklyGoal,
                currentWeekCount: currentWeekCount,
                weekdaysTrained: weekdaysTrained,
                weekdaysRest: weekdaysRest,
                waterCurrentMl: waterCurrent,
                waterTargetMl: waterTarget
            )
        ]

        // Pre-render the next 6 midnights so the widget rolls over automatically without opening the app.
        for dayOffset in 1...6 {
            guard let futureMidnight = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else {
                continue
            }
            let futureDateStr = formatter.string(from: futureMidnight)
            let sameWeek = isSameISOWeek(startOfToday, futureMidnight)
            let futureScheduled = upcomingSchedule?[futureDateStr]

            let fName: String
            let fCount: Int
            let fExercises: [String]
            if let scheduled = futureScheduled {
                fName = scheduled.name
                fCount = scheduled.exerciseCount
                fExercises = scheduled.exercises
            } else if upcomingSchedule != nil {
                fName = "Dia de Descanso"
                fCount = 0
                fExercises = []
            } else {
                fName = storedRoutineName
                fCount = storedCount
                fExercises = storedExercises
            }

            entries.append(TodayRoutineEntry(
                date: futureMidnight,
                routineName: fName,
                exerciseCount: fCount,
                exercises: fExercises,
                isCompletedToday: false,
                streakWeeks: streakWeeks,
                weeklyGoal: weeklyGoal,
                currentWeekCount: sameWeek ? currentWeekCount : 0,
                weekdaysTrained: sameWeek ? weekdaysTrained : [],
                weekdaysRest: sameWeek ? weekdaysRest : plannedRestDays,
                waterCurrentMl: 0,
                waterTargetMl: waterTarget
            ))
        }

        let nextMidnight = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? now.addingTimeInterval(3600)
        // Single daily refresh policy keeps battery impact near zero while rolling the 7-day window.
        let timeline = Timeline(entries: entries, policy: .after(nextMidnight))
        completion(timeline)
    }
}

struct TodayRoutineWidgetView: View {
    @Environment(\.widgetFamily) var family
    var entry: TodayRoutineProvider.Entry

    private var isRestDay: Bool {
        !entry.isCompletedToday && entry.exerciseCount == 0
    }

    private var displayRoutineTitle: String {
        if isRestDay || entry.routineName == "Nenhum treino planejado" {
            return "Dia de Descanso"
        }
        return entry.routineName
    }

    private var themeAccent: Color {
        if entry.isCompletedToday {
            return Color(red: 0.22, green: 0.85, blue: 0.52)
        } else if isRestDay {
            return Color(red: 0.45, green: 0.68, blue: 1.0)
        } else {
            return Color(red: 1.0, green: 0.62, blue: 0.16)
        }
    }

    private var widgetGradient: LinearGradient {
        if entry.isCompletedToday {
            return LinearGradient(
                colors: [Color(red: 0.05, green: 0.09, blue: 0.07), Color(red: 0.04, green: 0.14, blue: 0.09)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else if isRestDay {
            return LinearGradient(
                colors: [Color(red: 0.06, green: 0.08, blue: 0.15), Color(red: 0.08, green: 0.10, blue: 0.20)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            return LinearGradient(
                colors: [Color(red: 0.07, green: 0.07, blue: 0.09), Color(red: 0.11, green: 0.08, blue: 0.05)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var todayIsoWeekday: Int {
        // Calendar.weekday: 1=Sun, 2=Mon..7=Sat -> Dart weekday: 1=Mon..7=Sun
        let cal = Calendar.current.component(.weekday, from: entry.date)
        return cal == 1 ? 7 : cal - 1
    }

    @ViewBuilder
    private var miniWeekStrip: some View {
        let letters = ["S", "T", "Q", "Q", "S", "S", "D"]
        HStack(spacing: 3) {
            ForEach(0..<7, id: \.self) { idx in
                let wd = idx + 1
                let trained = entry.weekdaysTrained.contains(wd)
                let isRest = !trained && entry.weekdaysRest.contains(wd)
                let isToday = wd == todayIsoWeekday
                let restBlue = Color(red: 0.28, green: 0.62, blue: 1.0)
                ZStack {
                    Circle()
                        .fill(trained ? themeAccent.opacity(0.24) : (isRest ? restBlue.opacity(0.24) : Color.white.opacity(0.06)))
                        .frame(width: 15.5, height: 15.5)
                    if isRest {
                        Circle()
                            .stroke(restBlue.opacity(0.75), lineWidth: 1)
                            .frame(width: 15.5, height: 15.5)
                    } else if isToday && !trained {
                        Circle()
                            .stroke(themeAccent.opacity(0.65), lineWidth: 1)
                            .frame(width: 15.5, height: 15.5)
                    }
                    Text(letters[idx])
                        .font(.system(size: 7.5, weight: (trained || isRest) ? .black : .bold, design: .rounded))
                        .foregroundColor(trained ? themeAccent : (isRest ? restBlue : .white.opacity(0.45)))
                }
            }
        }
    }

    var body: some View {
        let waterRawPct: Double = entry.waterTargetMl > 0
            ? Double(entry.waterCurrentMl) / Double(entry.waterTargetMl)
            : 0.0
        let waterPct: Double = min(max(waterRawPct, 0.0), 1.0)
        let waterGoalReached = entry.waterTargetMl > 0 && entry.waterCurrentMl >= entry.waterTargetMl
        let waterAccent = waterGoalReached
            ? Color(red: 0.18, green: 0.85, blue: 0.55)
            : Color(red: 0.22, green: 0.74, blue: 0.98)

        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: entry.isCompletedToday ? "checkmark.seal.fill" : (isRestDay ? "moon.stars.fill" : "figure.strengthtraining.traditional"))
                        .font(.system(size: 10))
                        .foregroundColor(themeAccent)
                    Text(entry.isCompletedToday ? "FEITO HOJE" : (isRestDay ? "DESCANSO" : "HOJE"))
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(themeAccent)
                }
                Text(displayRoutineTitle)
                    .font(.system(size: 12, weight: .black))
                    .lineLimit(1)
                Text(entry.isCompletedToday ? "Treino concluído ✓" : (isRestDay ? "Recuperação • \(entry.currentWeekCount)/\(entry.weeklyGoal) sem." : "\(entry.exerciseCount) Exercícios"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(entry.isCompletedToday ? .green : .secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Text(entry.isCompletedToday ? "✅ Feito: \(entry.routineName)" : (isRestDay ? "🌙 Dia de Descanso" : "Treino: \(entry.routineName)"))
        case .accessoryCircular:
            Gauge(value: entry.isCompletedToday ? 1.0 : (entry.exerciseCount > 0 ? 0.5 : 0.0)) {
                Image(systemName: entry.isCompletedToday ? "checkmark" : (isRestDay ? "moon.stars.fill" : "figure.strengthtraining.traditional"))
                    .foregroundColor(themeAccent)
            } currentValueLabel: {
                Text(entry.isCompletedToday ? "✓" : (isRestDay ? "Zzz" : "\(entry.exerciseCount)"))
                    .font(.system(size: 10, weight: .bold))
            }
            .gaugeStyle(.accessoryCircular)
            .tint(themeAccent)
        #if os(watchOS)
        case .accessoryCorner:
            Image(systemName: entry.isCompletedToday ? "checkmark.seal.fill" : (isRestDay ? "moon.stars.fill" : "figure.strengthtraining.traditional"))
                .foregroundColor(themeAccent)
                .widgetLabel {
                    Text(entry.isCompletedToday ? "Feito!" : displayRoutineTitle)
                }
        #endif
        case .systemMedium:
            HStack(spacing: 10) {
                // Left: Today Workout / Rest / Done + Streak + Week Strip
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Image(systemName: entry.isCompletedToday ? "checkmark.seal.fill" : (isRestDay ? "moon.stars.fill" : "flame.fill"))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(themeAccent)
                        Text(entry.isCompletedToday ? "CONCLUÍDO" : (isRestDay ? "DESCANSO" : "HOJE"))
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .tracking(0.5)
                            .foregroundColor(themeAccent)
                        Spacer(minLength: 4)
                        Text("🔥 \(entry.streakWeeks) sem")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundColor(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.16))
                            .clipShape(Capsule())
                    }

                    Text(displayRoutineTitle)
                        .font(.system(size: 15.5, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    if entry.isCompletedToday {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundColor(themeAccent)
                            Text("Treino do dia feito!")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .foregroundColor(themeAccent)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(themeAccent.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    } else if isRestDay {
                        Text("Recupere os músculos e mantenha a hidratação.")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.62))
                            .lineLimit(2)
                    } else {
                        Text(entry.exerciseCount == 1 ? "1 exercício" : "\(entry.exerciseCount) exercícios")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(themeAccent)
                        ForEach(entry.exercises.prefix(3), id: \.self) { ex in
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(themeAccent.opacity(0.75))
                                    .frame(width: 4, height: 4)
                                Text(ex)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.72))
                                    .lineLimit(1)
                            }
                        }
                    }

                    Spacer(minLength: 0)

                    HStack(spacing: 4) {
                        miniWeekStrip
                        Spacer(minLength: 2)
                        Text("\(entry.currentWeekCount)/\(entry.weeklyGoal)")
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundColor(.white.opacity(0.55))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 1)

                // Right: Harmonized Interactive Water Control
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        Image(systemName: waterGoalReached ? "drop.fill" : "drop.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(waterAccent)
                        Text("ÁGUA")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .tracking(0.5)
                            .foregroundColor(.white.opacity(0.72))
                        Spacer()
                        Text(String(format: "%.0f%%", waterRawPct * 100))
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundColor(waterAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(waterAccent.opacity(0.16))
                            .clipShape(Capsule())
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("\(entry.waterCurrentMl)")
                                .font(.system(size: 18, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text("ml")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundColor(waterAccent)
                        }
                        Text(waterGoalReached ? "Meta atingida!" : "Meta \(entry.waterTargetMl) ml")
                            .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                            .foregroundColor(waterGoalReached ? waterAccent.opacity(0.95) : .white.opacity(0.5))
                            .lineLimit(1)
                    }

                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.1))
                                .frame(height: 6)
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: waterGoalReached
                                            ? [Color(red: 0.16, green: 0.85, blue: 0.55), Color(red: 0.08, green: 0.72, blue: 0.45)]
                                            : [Color(red: 0.22, green: 0.78, blue: 1.0), Color(red: 0.12, green: 0.48, blue: 0.98)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(
                                    width: max(waterPct > 0 ? 6 : 0, min(geometry.size.width * CGFloat(waterPct), geometry.size.width)),
                                    height: 6
                                )
                        }
                    }
                    .frame(height: 6)

                    Spacer(minLength: 0)

                    #if compiler(>=5.9)
                    if #available(iOS 17.0, *) {
                        WaterIntakeButtonsView(accentColor: waterAccent)
                    }
                    #endif
                }
                .frame(width: 126, alignment: .leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gymWidgetBackground(widgetGradient)
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: entry.isCompletedToday ? "checkmark.seal.fill" : (isRestDay ? "moon.stars.fill" : "flame.fill"))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(themeAccent)
                    Text(entry.isCompletedToday ? "CONCLUÍDO" : (isRestDay ? "DESCANSO" : "HOJE"))
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundColor(themeAccent)
                    Spacer()
                    Text("🔥 \(entry.streakWeeks)")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundColor(.orange)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.16))
                        .clipShape(Capsule())
                }

                Text(displayRoutineTitle)
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)

                if entry.isCompletedToday {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundColor(themeAccent)
                        Text("Treino do dia feito!")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundColor(themeAccent)
                    }
                    Spacer()
                } else if isRestDay {
                    Text("Recupere os músculos e hidrate-se bem.")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.62))
                        .lineLimit(2)
                    Spacer()
                } else {
                    Text("\(entry.exerciseCount) exercícios")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(themeAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(entry.exercises.prefix(3), id: \.self) { ex in
                            Text("• \(ex)")
                                .font(.system(size: 9.5))
                                .foregroundColor(.white.opacity(0.7))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }

                HStack {
                    Text("Semana: \(entry.currentWeekCount)/\(entry.weeklyGoal) dias")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.55))
                    Spacer()
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gymWidgetBackground(widgetGradient)
        }
    }
}

struct TodayRoutineWidget: Widget {
    let kind: String = "TodayRoutineWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodayRoutineProvider()) { entry in
            TodayRoutineWidgetView(entry: entry)
        }
        .configurationDisplayName("Treino de Hoje")
        .description("Acompanhe seu treino planejado para o dia.")
        .gymContentMarginsDisabled()
        .supportedFamilies({
            #if os(watchOS)
            return [
                .accessoryRectangular,
                .accessoryInline,
                .accessoryCircular,
                .accessoryCorner
            ]
            #else
            return [
                .systemSmall,
                .systemMedium,
                .accessoryRectangular,
                .accessoryInline,
                .accessoryCircular
            ]
            #endif
        }())
    }
}

// MARK: - Water Intake Widget

struct WaterIntakeEntry: TimelineEntry {
    let date: Date
    let currentMl: Int
    let targetMl: Int
}

struct WaterIntakeProvider: TimelineProvider {
    func placeholder(in context: Context) -> WaterIntakeEntry {
        WaterIntakeEntry(date: Date(), currentMl: 1500, targetMl: 3000)
    }

    func getSnapshot(in context: Context, completion: @escaping (WaterIntakeEntry) -> ()) {
        let entry = WaterIntakeEntry(date: Date(), currentMl: 1500, targetMl: 3000)
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterIntakeEntry>) -> ()) {
        let sharedDefaults = UserDefaults(suiteName: "group.com.vicente.losmooscles")
        let standardDefaults = UserDefaults.standard

        let now = Date()
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        let todayStr = formatter.string(from: now)
        let savedDate = sharedDefaults?.string(forKey: "waterIntakeDate")
            ?? sharedDefaults?.string(forKey: "cached_water_date")
            ?? standardDefaults.string(forKey: "waterIntakeDate")
            ?? ""

        // 1. Try reading current water intake (reset to 0 automatically after midnight)
        var current = 0
        if savedDate == todayStr {
            current = sharedDefaults?.integer(forKey: "waterIntakeCurrent") ?? 0
            if current == 0 {
                current = sharedDefaults?.integer(forKey: "cached_water_intake") ?? 0
            }
            if current == 0 {
                current = standardDefaults.integer(forKey: "waterIntakeCurrent")
            }
            if current == 0 {
                current = standardDefaults.integer(forKey: "cached_water_intake")
            }
        }

        // 2. Try reading target goal from App Group
        var target = sharedDefaults?.integer(forKey: "waterIntakeTarget") ?? 0
        if target == 0 {
            target = sharedDefaults?.integer(forKey: "cached_water_target") ?? 0
        }

        // 3. Fallback target to Standard Local defaults
        if target == 0 {
            target = standardDefaults.integer(forKey: "waterIntakeTarget")
        }
        if target == 0 {
            target = standardDefaults.integer(forKey: "cached_water_target")
        }

        // 4. Default backup target if everything is missing
        if target == 0 {
            target = 2000
        }

        var entries: [WaterIntakeEntry] = [
            WaterIntakeEntry(date: now, currentMl: current, targetMl: target)
        ]
        for dayOffset in 1...6 {
            if let futureMidnight = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) {
                entries.append(WaterIntakeEntry(date: futureMidnight, currentMl: 0, targetMl: target))
            }
        }

        let nextMidnight = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? now.addingTimeInterval(3600)
        let timeline = Timeline(entries: entries, policy: .after(nextMidnight))
        completion(timeline)
    }
}

struct WaterIntakeWidgetView: View {
    @Environment(\.widgetFamily) var family
    var entry: WaterIntakeProvider.Entry

    var rawPercent: Double {
        entry.targetMl > 0 ? Double(entry.currentMl) / Double(entry.targetMl) : 0.0
    }

    var clampedPercent: Double {
        min(max(rawPercent, 0.0), 1.0)
    }

    var isGoalReached: Bool {
        entry.targetMl > 0 && entry.currentMl >= entry.targetMl
    }

    var accentCyan: Color {
        isGoalReached
            ? Color(red: 0.18, green: 0.85, blue: 0.55)
            : Color(red: 0.22, green: 0.74, blue: 0.98)
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: clampedPercent) {
                Image(systemName: "drop.fill")
            } currentValueLabel: {
                Text(String(format: "%.0f%%", rawPercent * 100))
                    .font(.system(size: 8, weight: .bold))
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryInline:
            Text("Água: \(entry.currentMl) ml")
        default:
            VStack(alignment: .leading, spacing: 0) {
                // Header: Ícone + Título + Badge %
                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(accentCyan.opacity(0.18))
                            .frame(width: 22, height: 22)
                        Image(systemName: isGoalReached ? "drop.fill" : "drop.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(accentCyan)
                    }

                    Text("ÁGUA")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(0.6)
                        .foregroundColor(.white.opacity(0.72))

                    Spacer(minLength: 4)

                    Text(String(format: "%.0f%%", rawPercent * 100))
                        .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundColor(accentCyan)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(accentCyan.opacity(0.16))
                        .clipShape(Capsule())
                }

                Spacer(minLength: 4)

                // Valor principal sem truncar
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(entry.currentMl)")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Text("ml")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(accentCyan)
                }

                Text(isGoalReached ? "Meta atingida!" : "Meta: \(entry.targetMl) ml")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(isGoalReached ? accentCyan.opacity(0.95) : .white.opacity(0.5))
                    .lineLimit(1)
                    .padding(.top, 1)

                Spacer(minLength: 6)

                // Barra de progresso gradiente
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.1))
                            .frame(height: 7)

                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: isGoalReached
                                        ? [Color(red: 0.16, green: 0.85, blue: 0.55), Color(red: 0.08, green: 0.72, blue: 0.45)]
                                        : [Color(red: 0.22, green: 0.78, blue: 1.0), Color(red: 0.12, green: 0.48, blue: 0.98)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(
                                width: max(clampedPercent > 0 ? 7 : 0, min(geometry.size.width * CGFloat(clampedPercent), geometry.size.width)),
                                height: 7
                            )
                    }
                }
                .frame(height: 7)

                Spacer(minLength: 8)

                // Botões interativos iOS 17+
                #if compiler(>=5.9)
                if #available(iOS 17.0, *) {
                    WaterIntakeButtonsView(accentColor: accentCyan)
                }
                #endif
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gymWidgetBackground(
                LinearGradient(
                    colors: [
                        Color(red: 0.06, green: 0.08, blue: 0.13),
                        Color(red: 0.04, green: 0.12, blue: 0.21)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        }
    }
}

#if compiler(>=5.9)
@available(iOS 17.0, *)
struct WaterIntakeButtonsView: View {
    var accentColor: Color = Color(red: 0.22, green: 0.74, blue: 0.98)

    var body: some View {
        HStack(spacing: 6) {
            Button(intent: AddWaterIntent(amount: 250)) {
                Text("+250 ml")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .background(accentColor.opacity(0.16))
                    .foregroundColor(accentColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(accentColor.opacity(0.32), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            Button(intent: AddWaterIntent(amount: 500)) {
                Text("+500 ml")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .background(accentColor.opacity(0.24))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }
}
#endif

struct WaterIntakeWidget: Widget {
    let kind: String = "WaterIntakeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WaterIntakeProvider()) { entry in
            WaterIntakeWidgetView(entry: entry)
        }
        .configurationDisplayName("Ingestão de Água")
        .description("Monitore seu consumo de água diário.")
        .gymContentMarginsDisabled()
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryInline])
    }
}

extension View {
    @ViewBuilder
    func gymWidgetBackground<Background: View>(_ background: Background) -> some View {
        if #available(iOS 17.0, watchOS 10.0, *) {
            self.containerBackground(for: .widget) {
                background
            }
        } else {
            self.background(background)
        }
    }
}

extension WidgetConfiguration {
    func gymContentMarginsDisabled() -> some WidgetConfiguration {
        if #available(iOS 17.0, watchOS 10.0, *) {
            return self.contentMarginsDisabled()
        } else {
            return self
        }
    }
}
