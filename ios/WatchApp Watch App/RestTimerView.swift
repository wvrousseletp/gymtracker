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
    @State private var timer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()
    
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
        let lowPower = WatchBatterySaverManager.shared.isBatterySaverEnabled
        ZStack {
            // Fundo escuro premium (Black)
            Color.black.ignoresSafeArea()

            // Efeito de brilho radial sutil (desativado em pulso abaixado ou economia de bateria)
            if !isLuminanceReduced && !lowPower {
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
            
            VStack(spacing: 0) {
                if !isLuminanceReduced {
                    HStack {
                        if let onMinimize = onMinimize {
                            Button(action: onMinimize) {
                                HStack(spacing: 3) {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 10, weight: .bold))
                                    Text("Minimizar")
                                        .font(.system(size: 10, weight: .bold))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                .foregroundColor(.white.opacity(0.9))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.16))
                                .cornerRadius(11)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 2)
                    .padding(.bottom, 2)
                } else {
                    Spacer(minLength: 4)
                }
                
                // Título: PREPARE-SE ou DESCANSO
                Text(restTimer.isPrep ? "PREPARE-SE" : "DESCANSO")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(themeColor)
                    .tracking(1.0)
                    .padding(.bottom, -2)

                // Contagem regressiva
                let formattedCountdown: String = {
                    if timeRemaining >= 60 {
                        return String(format: "%d:%02d", timeRemaining / 60, timeRemaining % 60)
                    }
                    return "\(timeRemaining)"
                }()

                Text(formattedCountdown)
                    .font(.system(size: isLuminanceReduced ? 64 : 46, weight: .heavy, design: .rounded))
                    .foregroundColor(isLuminanceReduced ? .white.opacity(0.85) : .white)
                    .tracking(-1.5)
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.5), radius: 2, x: 0, y: 2)

                // Barra de progresso horizontal (sem cruzar textos ou botões)
                if !isLuminanceReduced {
                    let progress: CGFloat = restTimer.totalSeconds > 0
                        ? max(0, min(1, CGFloat(timeRemaining) / CGFloat(restTimer.totalSeconds)))
                        : 0

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.12))
                                .frame(height: 4)
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [themeColor, themeColor.opacity(0.65)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(4, geo.size.width * progress), height: 4)
                                .animation(.linear(duration: 0.9), value: timeRemaining)
                        }
                    }
                    .frame(height: 4)
                    .padding(.horizontal, 24)
                    .padding(.top, 2)
                    .padding(.bottom, 6)
                }

                if !isLuminanceReduced {
                    // Próximo Exercício (Glass style compacto)
                    VStack(spacing: 1) {
                        Text(restTimer.nextExerciseName)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        if let reps = restTimer.nextTargetReps, let weight = restTimer.nextTargetWeight {
                            let weightStr = weight.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f", weight) : String(weight)
                            Text("Série \(restTimer.nextSetNum) • \(reps) reps × \(weightStr) kg")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundColor(.white.opacity(0.75))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        } else {
                            Text("Série \(restTimer.nextSetNum)")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundColor(.gray)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.white.opacity(0.15), lineWidth: 0.5)
                    )
                    .padding(.horizontal, 10)
                    .padding(.bottom, 5)
                    
                    // Quick adjust buttons (-15s / +250ml / +15s)
                    HStack(spacing: 5) {
                        Button(action: {
                            connectivityManager.adjustRestTimer(by: -15)
                            WatchHapticManager.shared.play(.light)
                        }) {
                            Text("-15s")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                                .background(Color.white.opacity(0.15))
                                .cornerRadius(15)
                        }
                        .buttonStyle(PlainButtonStyle())

                        Button(action: {
                            WatchHapticManager.shared.playWaterIntake()
                            connectivityManager.updateWaterIntake(newAmountMl: connectivityManager.waterIntakeCurrent + 250)
                            withAnimation { waterJustAdded = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                withAnimation { waterJustAdded = false }
                            }
                        }) {
                            HStack(spacing: 2) {
                                Image(systemName: waterJustAdded ? "checkmark" : "drop.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text("+250")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .lineLimit(1)
                            }
                            .foregroundColor(waterJustAdded ? .green : .cyan)
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .background((waterJustAdded ? Color.green : Color.cyan).opacity(0.18))
                            .cornerRadius(15)
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        Button(action: {
                            connectivityManager.adjustRestTimer(by: 15)
                            WatchHapticManager.shared.play(.light)
                        }) {
                            Text("+15s")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                                .background(themeColor.opacity(0.28))
                                .cornerRadius(15)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 5)
                    
                    // Botão de Pular grande e chamativo (com suporte a Double Tap no Watch Series 9+/Ultra 2+)
                    Button(action: {
                        connectivityManager.skipRest()
                    }) {
                        Text(restTimer.isPrep ? "Iniciar Agora" : "Pular")
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(Color.white)
                            .cornerRadius(17)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .primaryDoubleTapShortcut()
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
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
