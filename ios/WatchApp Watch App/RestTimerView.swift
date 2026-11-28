import SwiftUI
#if canImport(WatchKit)
import WatchKit
#endif

struct RestTimerView: View {
    let restTimer: WatchRestTimer
    var onMinimize: (() -> Void)? = nil
    @StateObject var connectivityManager = WatchConnectivityManager.shared
    @State private var timeRemaining: Int = 0
    @State private var didAutoSkip = false
    @State private var timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    
    @State private var pulseScale: CGFloat = 1.0
    @State private var pulseOpacity: Double = 0.5
    @State private var rotationAngle: Double = 0
    @State private var lastTickedSecond: Int = -1
    @State private var crownAccumulator: Double = 0
    @State private var waterJustAdded: Bool = false
    @FocusState private var isCrownFocused: Bool
    @Environment(\.isLuminanceReduced) var isLuminanceReduced

    private var themeColor: Color {
        restTimer.isPrep ? Color.yellow : Color.orange
    }

    var body: some View {
        ZStack {
            // Fundo escuro premium (Black)
            Color.black.ignoresSafeArea()

            // Efeito de brilho radial sutil
            if !isLuminanceReduced {
                RadialGradient(
                    colors: [themeColor.opacity(0.15), Color.black],
                    center: .center,
                    startRadius: 20,
                    endRadius: WKInterfaceDevice.current().screenBounds.width / 1.2
                )
                .ignoresSafeArea()
                .scaleEffect(pulseScale)
                .opacity(pulseOpacity)
                .onAppear {
                    withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
                        pulseScale = 1.05
                        pulseOpacity = 0.8
                    }
                }
            }
            
            // Anel de progresso que ocupa quase a tela toda (estilo iOS)
            if !isLuminanceReduced {
                Circle()
                    .stroke(Color.white.opacity(0.05), lineWidth: 4)
                    .padding(4)
                
                Circle()
                    .trim(from: 0.0, to: restTimer.totalSeconds > 0 ? CGFloat(timeRemaining) / CGFloat(restTimer.totalSeconds) : 0)
                    .stroke(
                        AngularGradient(
                            colors: [themeColor, themeColor.opacity(0.6)],
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(360)
                        ),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .rotationEffect(Angle(degrees: -90 + rotationAngle))
                    .padding(4)
                    .shadow(color: themeColor.opacity(0.5), radius: 6)
                    .animation(.linear(duration: 0.5), value: timeRemaining)
                    .onAppear {
                        withAnimation(.linear(duration: Double(restTimer.totalSeconds)).repeatForever(autoreverses: false)) {
                            rotationAngle = 360
                        }
                    }
            }

            VStack(spacing: 0) {
                if !isLuminanceReduced {
                    HStack(spacing: 6) {
                        if let onMinimize = onMinimize {
                            Button(action: onMinimize) {
                                HStack(spacing: 4) {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 10, weight: .bold))
                                    Text("Minimizar")
                                        .font(.system(size: 10, weight: .bold))
                                }
                                .foregroundColor(.white.opacity(0.9))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.16))
                                .cornerRadius(12)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        Spacer()
                        Button(action: {
                            WatchHapticManager.shared.playWaterIntake()
                            connectivityManager.updateWaterIntake(newAmountMl: connectivityManager.waterIntakeCurrent + 250)
                            withAnimation { waterJustAdded = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                withAnimation { waterJustAdded = false }
                            }
                        }) {
                            HStack(spacing: 3) {
                                Image(systemName: waterJustAdded ? "checkmark" : "drop.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text(waterJustAdded ? "+250" : "+250ml")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                            }
                            .foregroundColor(waterJustAdded ? .green : .cyan)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background((waterJustAdded ? Color.green : Color.cyan).opacity(0.18))
                            .cornerRadius(12)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 2)
                } else {
                    Spacer(minLength: 4)
                }
                
                // Título: PREPARE-SE ou DESCANSO
                Text(restTimer.isPrep ? "PREPARE-SE" : "DESCANSO")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(themeColor)
                    .tracking(1.0)
                    .padding(.bottom, -2)

                // Contagem regressiva GIGANTE (premium)
                let formattedCountdown: String = {
                    if timeRemaining >= 60 {
                        return String(format: "%d:%02d", timeRemaining / 60, timeRemaining % 60)
                    }
                    return "\(timeRemaining)"
                }()

                Text(formattedCountdown)
                    .font(.system(size: isLuminanceReduced ? 68 : 60, weight: .heavy, design: .rounded))
                    .foregroundColor(isLuminanceReduced ? .white.opacity(0.85) : .white)
                    .tracking(-2.0)
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.5), radius: 2, x: 0, y: 2)

                if !isLuminanceReduced {
                    // Próximo Exercício (Glass style sutil)
                    VStack(spacing: 2) {
                        Text(restTimer.nextExerciseName)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        
                        Text("Série \(restTimer.nextSetNum)")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundColor(.gray)

                        if let reps = restTimer.nextTargetReps, let weight = restTimer.nextTargetWeight {
                            let weightStr = weight.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f", weight) : String(weight)
                            Text("\(reps) reps • \(weightStr) kg")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundColor(.white.opacity(0.7))
                                .padding(.top, 2)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.15), lineWidth: 0.5)
                    )
                    .padding(.bottom, 6)
                    
                    // Quick adjust buttons (-15s / +15s simétricos com o iPhone)
                    HStack(spacing: 8) {
                        Button(action: {
                            connectivityManager.adjustRestTimer(by: -15)
                            WatchHapticManager.shared.play(.light)
                        }) {
                            Text("-15s")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                                .background(Color.white.opacity(0.15))
                                .cornerRadius(17)
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        Button(action: {
                            connectivityManager.adjustRestTimer(by: 15)
                            WatchHapticManager.shared.play(.light)
                        }) {
                            Text("+15s")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                                .background(themeColor.opacity(0.28))
                                .cornerRadius(17)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
                    
                    // Botão de Pular grande e chamativo (com suporte a Double Tap no Watch Series 9+/Ultra 2+)
                    Button(action: {
                        connectivityManager.skipRest()
                    }) {
                        Text(restTimer.isPrep ? "Iniciar Agora" : "Pular")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(Color.white)
                            .cornerRadius(19)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .primaryDoubleTapShortcut()
                    .padding(.horizontal, 12)
                    .padding(.bottom, 4)
                } else {
                    // Always-On wrist-down preview: next exercise + set + load at a glance
                    VStack(spacing: 3) {
                        Text(restTimer.nextExerciseName)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.75))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        if let reps = restTimer.nextTargetReps, let weight = restTimer.nextTargetWeight, weight > 0 {
                            let weightStr = weight.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f", weight) : String(format: "%.1f", weight)
                            Text("S\(restTimer.nextSetNum) • \(weightStr)kg × \(reps)")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundColor(themeColor.opacity(0.85))
                                .lineLimit(1)
                        } else {
                            Text("Próxima: Série \(restTimer.nextSetNum)")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundColor(themeColor.opacity(0.85))
                        }
                    }
                    .padding(.top, 6)
                    .padding(.horizontal, 10)
                    Spacer()
                }
            }
        }
        .focusable()
        .focused($isCrownFocused)
        .digitalCrownRotation(
            $crownAccumulator,
            from: -1000,
            through: 1000,
            by: 1.0,
            sensitivity: .medium,
            isContinuous: true,
            isHapticFeedbackEnabled: true
        )
        .onChange(of: crownAccumulator) { newCrown in
            let diff = newCrown
            if abs(diff) >= 1.0 {
                let adjustment = diff > 0 ? 5 : -5
                connectivityManager.adjustRestTimer(by: adjustment)
                crownAccumulator = 0
            }
        }
        .onAppear {
            didAutoSkip = false
            lastTickedSecond = -1
            isCrownFocused = true
            updateTimeRemaining()
        }
        .onChange(of: restTimer.endTime) { _ in
            didAutoSkip = false
            updateTimeRemaining()
        }
        .onReceive(timer) { _ in
            updateTimeRemaining()
        }
        .onChange(of: isLuminanceReduced) { reduced in
            if !reduced {
                updateTimeRemaining()
            }
        }
    }

    private func updateTimeRemaining() {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let diff = restTimer.endTime - now
        let remaining = max(0, Int(round(Double(diff) / 1000.0)))
        
        if remaining != timeRemaining {
            timeRemaining = remaining
            
            // Multi-stage haptic countdown for 3, 2, 1
            if (remaining == 3 || remaining == 2 || remaining == 1) && remaining != lastTickedSecond {
                lastTickedSecond = remaining
                WatchHapticManager.shared.playCountdownTick()
            }
        }
        
        if remaining == 0 && !didAutoSkip {
            didAutoSkip = true
            WatchHapticManager.shared.playCountdownFinal()
            connectivityManager.skipRest()
        }
    }
}
