import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Gauge-style ring for rest timer progress
@available(iOSApplicationExtension 16.1, *)
struct RestRing: View {
    let totalSeconds: Int
    let endDate: Date
    let isPrep: Bool
    let size: CGFloat
    
    private var accentColor: Color { isPrep ? .yellow : .orange }
    
    var body: some View {
        let safeTotal = max(1, totalSeconds)
        let ringStart = endDate.addingTimeInterval(-Double(safeTotal))
        ZStack {
            Circle()
                .stroke(accentColor.opacity(0.15), lineWidth: size * 0.12)
            if ringStart < endDate {
                ProgressView(timerInterval: ringStart...endDate, countsDown: true)
                    .progressViewStyle(.circular)
                    .tint(accentColor)
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
    }
}

@available(iOSApplicationExtension 16.1, *)
private func isRestOvertime(_ context: ActivityViewContext<WorkoutWidgetAttributes>, endDate: Date) -> Bool {
    if endDate <= Date() { return true }
    if #available(iOSApplicationExtension 16.2, *) {
        return context.isStale
    }
    return false
}

@available(iOSApplicationExtension 16.1, *)
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutWidgetAttributes.self) { context in
            LockScreenWidgetView(context: context)
                .activityBackgroundTint(Color.black)
            
        } dynamicIsland: { context in
            DynamicIsland {
                // ─── EXPANDED ───
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 4) {
                        Image(systemName: "figure.strengthtraining.traditional")
                            .foregroundColor(.orange)
                            .font(.system(size: 11, weight: .bold))
                        Text("Los Mooscles")
                            .font(.system(size: 9, weight: .black))
                            .foregroundColor(.orange)
                            .kerning(0.3)
                    }
                    .padding(.leading, 4)
                }
                
                DynamicIslandExpandedRegion(.trailing) {
                    Group {
                        if context.state.isPaused {
                            Text("Pausado")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.yellow)
                        } else {
                            Text(context.state.workoutStartDate ?? Date(timeIntervalSinceNow: Double(-context.state.elapsedSeconds)), style: .timer)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(.green)
                                .monospacedDigit()
                        }
                    }
                    .padding(.trailing, 4)
                }
                
                DynamicIslandExpandedRegion(.bottom) {
                    DynamicIslandExpandedBottomView(context: context)
                }
                
            } compactLeading: {
                if !context.state.isPaused,
                   let endDate = context.state.restTimerEndDate {
                    let isOvertime = isRestOvertime(context, endDate: endDate)
                    let isPrep = context.state.restIsPrep
                    let accent: Color = isOvertime ? .red : (isPrep ? .yellow : .orange)
                    Image(systemName: (isPrep && !isOvertime) ? "bolt.fill" : "timer")
                        .foregroundColor(accent)
                        .font(.system(size: 12, weight: .bold))
                } else {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .foregroundColor(.orange)
                        .font(.system(size: 11))
                }
                
            } compactTrailing: {
                if context.state.isPaused {
                    Text("Paused")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.yellow)
                } else if let endDate = context.state.restTimerEndDate {
                    let isOvertime = isRestOvertime(context, endDate: endDate)
                    let isPrep = context.state.restIsPrep
                    let accent: Color = isOvertime ? .red : (isPrep ? .yellow : .orange)
                    Text(endDate, style: .timer)
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundColor(accent)
                        .monospacedDigit()
                        .frame(maxWidth: 44)
                } else {
                    Text(context.state.workoutStartDate ?? Date(timeIntervalSinceNow: Double(-context.state.elapsedSeconds)), style: .timer)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(.green)
                        .monospacedDigit()
                        .frame(maxWidth: 44)
                }
                
            } minimal: {
                if !context.state.isPaused,
                   let endDate = context.state.restTimerEndDate {
                    let isOvertime = isRestOvertime(context, endDate: endDate)
                    let isPrep = context.state.restIsPrep
                    let accent: Color = isOvertime ? .red : (isPrep ? .yellow : .orange)
                    Image(systemName: (isPrep && !isOvertime) ? "bolt.fill" : "timer")
                        .foregroundColor(accent)
                } else {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .foregroundColor(.orange)
                }
            }
        }
    }
}

// MARK: - Lock Screen Widget View
@available(iOSApplicationExtension 16.1, *)
struct LockScreenWidgetView: View {
    let context: ActivityViewContext<WorkoutWidgetAttributes>
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                // App icon area
                ZStack {
                    Circle()
                        .fill(Color.orange.opacity(0.15))
                        .frame(width: 34, height: 34)
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.orange)
                }
                
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(context.attributes.workoutName.uppercased())
                            .font(.system(size: 9, weight: .black))
                            .foregroundColor(.orange)
                            .kerning(0.6)
                        if let badge = context.state.supersetBadge, !badge.isEmpty {
                            Text(badge)
                                .font(.system(size: 8, weight: .black))
                                .foregroundColor(.purple)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Color.purple.opacity(0.22))
                                .cornerRadius(5)
                        }
                    }
                    Text(context.state.exerciseName)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
                
                Spacer()
                
                // Workout stopwatch (always visible)
                if context.state.isPaused {
                    Label("Pausado", systemImage: "pause.circle.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.yellow)
                        .fixedSize()
                } else {
                    Text(context.state.workoutStartDate ?? Date(timeIntervalSinceNow: Double(-context.state.elapsedSeconds)), style: .timer)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.green)
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .lineLimit(1)
                        .frame(width: 58, alignment: .trailing)
                }
            }
            
            Divider().overlay(Color.white.opacity(0.1))
            
            // Rest timer section (shows when rest is active or in overtime)
            if !context.state.isPaused,
               let endDate = context.state.restTimerEndDate {
                let isOvertime = isRestOvertime(context, endDate: endDate)
                let isPrep = context.state.restIsPrep
                let accent: Color = isOvertime ? .red : (isPrep ? .yellow : .orange)
                
                VStack(alignment: .leading, spacing: 8) {
                    // Row 1: Ring + Timer on left, Next set info on right
                    HStack(alignment: .center, spacing: 10) {
                        ZStack {
                            if isOvertime {
                                Circle()
                                    .fill(Color.red.opacity(0.18))
                                    .frame(width: 34, height: 34)
                                Circle()
                                    .stroke(Color.red, lineWidth: 2.5)
                                    .frame(width: 30, height: 30)
                                Image(systemName: "timer")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(.red)
                            } else {
                                let ringStart = endDate.addingTimeInterval(-Double(max(1, context.state.restTimerTotalSeconds)))
                                Circle()
                                    .stroke(accent.opacity(0.18), lineWidth: 2.5)
                                    .frame(width: 32, height: 32)
                                if ringStart < endDate {
                                    ProgressView(timerInterval: ringStart...endDate, countsDown: true)
                                        .progressViewStyle(.circular)
                                        .labelsHidden()
                                        .tint(accent)
                                        .frame(width: 26, height: 26)
                                }
                            }
                        }
                        
                        VStack(alignment: .leading, spacing: 1) {
                            Text(isOvertime ? "TEMPO EXCEDIDO" : (isPrep ? "TEMPO DE PREPARO" : "DESCANSO ATIVO"))
                                .font(.system(size: 9, weight: .black))
                                .foregroundColor(accent)
                                .kerning(0.5)
                                .lineLimit(1)
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text(endDate, style: .timer)
                                    .font(.system(size: 21, weight: .black, design: .rounded))
                                    .foregroundColor(isOvertime ? .red : .white)
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .frame(width: 62, alignment: .leading)
                                Text(isOvertime ? "excedidos" : "restantes")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(isOvertime ? .red.opacity(0.85) : .white.opacity(0.55))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                        
                        Spacer(minLength: 8)
                        
                        // Next exercise info
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("PRÓXIMO")
                                .font(.system(size: 8.5, weight: .black))
                                .foregroundColor(.white.opacity(0.45))
                                .kerning(0.4)
                            Text(context.state.currentSetInfo)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white.opacity(0.85))
                                .multilineTextAlignment(.trailing)
                                .lineLimit(2)
                        }
                    }
                    
                    // Row 2: Clean horizontal action pills
                    #if compiler(>=5.9)
                    if #available(iOS 17.0, *) {
                        HStack(spacing: 8) {
                            if !isOvertime {
                                Button(intent: AdjustRestIntent(deltaSeconds: -15)) {
                                    Text("-15s")
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 6)
                                        .background(Color.white.opacity(0.14))
                                        .cornerRadius(10)
                                }
                                .buttonStyle(.plain)

                                Button(intent: AdjustRestIntent(deltaSeconds: 15)) {
                                    Text("+15s")
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 6)
                                        .background(accent.opacity(0.28))
                                        .cornerRadius(10)
                                }
                                .buttonStyle(.plain)
                            }

                            Spacer()

                            Button(intent: SkipRestIntent()) {
                                HStack(spacing: 5) {
                                    Image(systemName: isOvertime ? "xmark" : "forward.fill")
                                        .font(.system(size: 10, weight: .bold))
                                    Text(isOvertime ? "Fechar" : "Pular")
                                        .font(.system(size: 12, weight: .bold))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(accent.opacity(0.45))
                                .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        Link(destination: URL(string: "losmooscles://skipRest")!) {
                            HStack(spacing: 4) {
                                Image(systemName: isOvertime ? "xmark" : "forward.fill")
                                Text(isOvertime ? "Fechar" : "Pular")
                            }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(accent.opacity(0.35))
                            .cornerRadius(10)
                        }
                    }
                    #else
                    Link(destination: URL(string: "losmooscles://skipRest")!) {
                        HStack(spacing: 4) {
                            Image(systemName: isOvertime ? "xmark" : "forward.fill")
                            Text(isOvertime ? "Fechar" : "Pular")
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(accent.opacity(0.35))
                        .cornerRadius(10)
                    }
                    #endif
                }
                .padding(.vertical, 2)
            } else {
                // No rest: show set info and interactive buttons
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        if !context.state.isCardio {
                            Text(context.state.currentSetInfo)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.gray)
                            
                            // Series dots
                            HStack(spacing: 3) {
                                ForEach(0..<context.state.totalSets, id: \.self) { index in
                                    Circle()
                                        .fill(index < context.state.completedSets ? Color.green : Color.gray.opacity(0.4))
                                        .frame(width: 6, height: 6)
                                }
                            }
                        } else {
                            Text("Treino Cardiovascular")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.green)
                        }
                    }
                    
                    Spacer()
                    
                    #if compiler(>=5.9)
                    if #available(iOS 17.0, *) {
                        HStack(spacing: 8) {
                            Button(intent: TogglePauseIntent()) {
                                Image(systemName: context.state.isPaused ? "play.fill" : "pause.fill")
                                    .font(.system(size: 10))
                                    .foregroundColor(.white)
                                    .padding(8)
                                    .background(Color.white.opacity(0.15))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            
                            Button(intent: CompleteSetIntent()) {
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.circle.fill")
                                    Text("Concluir")
                                }
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.black)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.green)
                                .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    #endif
                }
                .padding(.vertical, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

// MARK: - Dynamic Island Expanded Bottom View
@available(iOSApplicationExtension 16.1, *)
struct DynamicIslandExpandedBottomView: View {
    let context: ActivityViewContext<WorkoutWidgetAttributes>
    
    var body: some View {
        if !context.state.isPaused,
           let endDate = context.state.restTimerEndDate {
            let isOvertime = isRestOvertime(context, endDate: endDate)
            let isPrep = context.state.restIsPrep
            let accent: Color = isOvertime ? .red : (isPrep ? .yellow : .orange)
            
            HStack(spacing: 10) {
                ZStack {
                    if isOvertime {
                        Circle()
                            .fill(Color.red.opacity(0.2))
                            .frame(width: 40, height: 40)
                        Circle()
                            .stroke(Color.red, lineWidth: 3)
                            .frame(width: 32, height: 32)
                        Image(systemName: "timer")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.red)
                    } else {
                        let ringStart = endDate.addingTimeInterval(-Double(max(1, context.state.restTimerTotalSeconds)))
                        Circle()
                            .stroke(accent.opacity(0.2), lineWidth: 3)
                            .frame(width: 40, height: 40)
                        if ringStart < endDate {
                            ProgressView(timerInterval: ringStart...endDate, countsDown: true)
                                .progressViewStyle(.circular)
                                .tint(accent)
                                .frame(width: 30, height: 30)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(isOvertime ? "TEMPO EXCEDIDO" : (isPrep ? "PREPARO" : "DESCANSO"))
                        .font(.system(size: 8, weight: .black))
                        .foregroundColor(accent)
                    Text(endDate, style: .timer)
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .foregroundColor(isOvertime ? .red : .white)
                        .monospacedDigit()
                }
                
                #if compiler(>=5.9)
                if #available(iOS 17.0, *) {
                    Button(intent: SkipRestIntent()) {
                        Text(isOvertime ? "Fechar" : "Pular")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(accent.opacity(0.35))
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                } else {
                    Link(destination: URL(string: "losmooscles://skipRest")!) {
                        Text(isOvertime ? "Fechar" : "Pular")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(accent.opacity(0.35))
                            .cornerRadius(8)
                    }
                }
                #else
                Link(destination: URL(string: "losmooscles://skipRest")!) {
                    Text(isOvertime ? "Fechar" : "Pular")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accent.opacity(0.35))
                        .cornerRadius(8)
                }
                #endif
                
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    if let badge = context.state.supersetBadge, !badge.isEmpty {
                        Text(badge)
                            .font(.system(size: 7.5, weight: .black))
                            .foregroundColor(.purple)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.purple.opacity(0.22))
                            .cornerRadius(4)
                    }
                    Text(context.state.exerciseName)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(context.state.currentSetInfo)
                        .font(.system(size: 9))
                        .foregroundColor(.gray)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 6)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(context.state.exerciseName)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            if let badge = context.state.supersetBadge, !badge.isEmpty {
                                Text(badge)
                                    .font(.system(size: 8, weight: .black))
                                    .foregroundColor(.purple)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Color.purple.opacity(0.22))
                                    .cornerRadius(5)
                            }
                        }
                        if !context.state.isCardio {
                            Text(context.state.currentSetInfo)
                                .font(.system(size: 10))
                                .foregroundColor(.gray)
                        } else {
                            Text("Cardiovascular")
                                .font(.system(size: 10))
                                .foregroundColor(.gray)
                        }
                    }
                    Spacer()
                    
                    // Progress Dots (hide for cardio)
                    if !context.state.isCardio {
                        HStack(spacing: 3) {
                            ForEach(0..<context.state.totalSets, id: \.self) { index in
                                Circle()
                                    .fill(index < context.state.completedSets ? Color.green : Color.gray.opacity(0.4))
                                    .frame(width: 8, height: 8)
                            }
                        }
                    } else {
                        // For cardio, maybe show an icon
                        Image(systemName: "figure.run")
                            .foregroundColor(.green)
                    }
                }
                
                #if compiler(>=5.9)
                if #available(iOS 17.0, *) {
                    HStack(spacing: 8) {
                        Button(intent: TogglePauseIntent()) {
                            HStack {
                                Image(systemName: context.state.isPaused ? "play.fill" : "pause.fill")
                                Text(context.state.isPaused ? "Retomar" : "Pausar")
                            }
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.15))
                            .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                        
                        Button(intent: CompleteSetIntent()) {
                            HStack {
                                Image(systemName: "checkmark.circle.fill")
                                Text("Concluir Série")
                            }
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.green)
                            .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                        
                        Spacer()
                        
                        Button(intent: FinishWorkoutIntent()) {
                            Text("Finalizar")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.red)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.red.opacity(0.15))
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                }
                #endif
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 6)
        }
    }
}
