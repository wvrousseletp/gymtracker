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
    let waterCurrentMl: Int
    let waterTargetMl: Int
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
            waterCurrentMl: 1500,
            waterTargetMl: 3000
        )
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayRoutineEntry>) -> ()) {
        let sharedDefaults = UserDefaults(suiteName: "group.com.vicente.losmooscles")
        let standardDefaults = UserDefaults.standard
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let todayStr = formatter.string(from: Date())

        let routineName = sharedDefaults?.string(forKey: "todayRoutineName") ?? "Nenhum treino planejado"
        let count = sharedDefaults?.integer(forKey: "todayRoutineExerciseCount") ?? 0
        let exercises = sharedDefaults?.stringArray(forKey: "todayRoutineExercises") ?? []
        let savedDate = sharedDefaults?.string(forKey: "todayRoutineDate") ?? ""
        let isCompletedToday = (savedDate == todayStr) && (sharedDefaults?.bool(forKey: "todayRoutineCompleted") ?? false)
        let streakWeeks = sharedDefaults?.integer(forKey: "widgetStreakWeeks") ?? 0

        let waterDate = sharedDefaults?.string(forKey: "waterIntakeDate")
            ?? sharedDefaults?.string(forKey: "cached_water_date")
            ?? standardDefaults.string(forKey: "waterIntakeDate")
            ?? ""
        var waterCurrent = 0
        if waterDate.isEmpty || waterDate == todayStr {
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

        let entry = TodayRoutineEntry(
            date: Date(),
            routineName: routineName,
            exerciseCount: count,
            exercises: exercises,
            isCompletedToday: isCompletedToday,
            streakWeeks: streakWeeks,
            waterCurrentMl: waterCurrent,
            waterTargetMl: waterTarget
        )
        let startOfToday = Calendar.current.startOfDay(for: Date())
        let nextMidnight = Calendar.current.date(byAdding: .day, value: 1, to: startOfToday) ?? Date().addingTimeInterval(3600)
        let timeline = Timeline(entries: [entry], policy: .after(nextMidnight))
        completion(timeline)
    }
}

struct TodayRoutineWidgetView: View {
    @Environment(\.widgetFamily) var family
    var entry: TodayRoutineProvider.Entry

    var body: some View {
        let accent: Color = entry.isCompletedToday ? .green : .orange
        let waterPct: Double = entry.waterTargetMl > 0
            ? min(Double(entry.waterCurrentMl) / Double(entry.waterTargetMl), 1.0)
            : 0.0

        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: entry.isCompletedToday ? "checkmark.seal.fill" : "figure.strengthtraining.traditional")
                        .font(.system(size: 10))
                        .foregroundColor(accent)
                    Text(entry.isCompletedToday ? "FEITO HOJE" : "HOJE")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(accent)
                }
                Text(entry.routineName)
                    .font(.system(size: 12, weight: .black))
                    .lineLimit(1)
                Text(entry.isCompletedToday ? "Treino concluído ✓" : "\(entry.exerciseCount) Exercícios")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(entry.isCompletedToday ? .green : .secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Text(entry.isCompletedToday ? "✅ Feito: \(entry.routineName)" : "Treino: \(entry.routineName)")
        case .accessoryCircular:
            Gauge(value: entry.isCompletedToday ? 1.0 : (entry.exerciseCount > 0 ? 0.5 : 0.0)) {
                Image(systemName: entry.isCompletedToday ? "checkmark" : "figure.strengthtraining.traditional")
                    .foregroundColor(accent)
            } currentValueLabel: {
                Text(entry.isCompletedToday ? "✓" : "\(entry.exerciseCount)")
                    .font(.system(size: 10, weight: .bold))
            }
            .gaugeStyle(.accessoryCircular)
            .tint(accent)
        #if os(watchOS)
        case .accessoryCorner:
            Image(systemName: entry.isCompletedToday ? "checkmark.seal.fill" : "figure.strengthtraining.traditional")
                .foregroundColor(accent)
                .widgetLabel {
                    Text(entry.isCompletedToday ? "Feito!" : entry.routineName)
                }
        #endif
        case .systemMedium:
            HStack(spacing: 12) {
                // Left: Today's Workout + Streak
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        Image(systemName: entry.isCompletedToday ? "checkmark.seal.fill" : "flame.fill")
                            .font(.system(size: 10))
                            .foregroundColor(accent)
                        Text(entry.isCompletedToday ? "CONCLUÍDO" : "HOJE")
                            .font(.system(size: 8.5, weight: .black))
                            .foregroundColor(accent)
                        Spacer()
                        Text("🔥 \(entry.streakWeeks) sem")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.16))
                            .cornerRadius(5)
                    }

                    Text(entry.routineName)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    if entry.isCompletedToday {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundColor(.green)
                            Text("Treino do dia feito!")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.green)
                        }
                    } else if entry.exerciseCount > 0 {
                        Text("\(entry.exerciseCount) exercícios")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.orange)
                        ForEach(entry.exercises.prefix(2), id: \.self) { ex in
                            Text("• \(ex)")
                                .font(.system(size: 9))
                                .foregroundColor(.gray)
                                .lineLimit(1)
                        }
                    } else {
                        Text("Dia de descanso!")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.gray)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(Color.white.opacity(0.1))
                    .frame(width: 1)

                // Right: Interactive Water Control
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.blue)
                        Text("ÁGUA")
                            .font(.system(size: 8.5, weight: .black))
                            .foregroundColor(.blue.opacity(0.9))
                        Spacer()
                        Text(String(format: "%.0f%%", waterPct * 100))
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(entry.waterCurrentMl) ml")
                            .font(.system(size: 15, weight: .black, design: .rounded))
                            .foregroundColor(.blue)
                        Text("Meta \(entry.waterTargetMl) ml")
                            .font(.system(size: 8.5))
                            .foregroundColor(.gray)
                    }

                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.blue.opacity(0.18))
                                .frame(height: 5)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.blue)
                                .frame(width: min(geometry.size.width * CGFloat(waterPct), geometry.size.width), height: 5)
                        }
                    }
                    .frame(height: 5)

                    Spacer(minLength: 0)

                    #if compiler(>=5.9)
                    if #available(iOS 17.0, *) {
                        WaterIntakeButtonsView()
                    }
                    #endif
                }
                .frame(width: 122, alignment: .leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gymWidgetBackground(Color(red: 0.05, green: 0.05, blue: 0.05))
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: entry.isCompletedToday ? "checkmark.seal.fill" : "calendar")
                        .font(.system(size: 11))
                        .foregroundColor(accent)
                    Text(entry.isCompletedToday ? "CONCLUÍDO" : "HOJE")
                        .font(.system(size: 8, weight: .black))
                        .foregroundColor(accent.opacity(0.9))
                    Spacer()
                    if entry.streakWeeks > 0 {
                        Text("🔥 \(entry.streakWeeks)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.orange)
                    }
                }
                
                Text(entry.routineName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                if entry.isCompletedToday {
                    Spacer()
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.green)
                        Text("Treino do dia feito!")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.green)
                    }
                    Spacer()
                } else if entry.exerciseCount > 0 {
                    Text("\(entry.exerciseCount) Exercícios")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.orange)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(entry.exercises.prefix(3), id: \.self) { ex in
                            Text("• \(ex)")
                                .font(.system(size: 9))
                                .foregroundColor(.gray)
                                .lineLimit(1)
                        }
                    }
                } else {
                    Spacer()
                    Text("Dia de descanso!")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.gray)
                    Spacer()
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gymWidgetBackground(Color(red: 0.05, green: 0.05, blue: 0.05))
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

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let todayStr = formatter.string(from: Date())
        let savedDate = sharedDefaults?.string(forKey: "waterIntakeDate")
            ?? sharedDefaults?.string(forKey: "cached_water_date")
            ?? standardDefaults.string(forKey: "waterIntakeDate")
            ?? ""

        // 1. Try reading current water intake (reset to 0 automatically after midnight)
        var current = 0
        if savedDate.isEmpty || savedDate == todayStr {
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

        let entry = WaterIntakeEntry(date: Date(), currentMl: current, targetMl: target)
        let timeline = Timeline(entries: [entry], policy: .atEnd)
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
                        Image(systemName: isGoalReached ? "checkmark.drop.fill" : "drop.fill")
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
