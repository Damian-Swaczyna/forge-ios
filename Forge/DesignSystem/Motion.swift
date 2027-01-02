import CoreHaptics
import SwiftUI
import UIKit

/// A link whose card grows into the screen that it opens, and shrinks back. When such motion is off, it opens like any other.
struct GrowingLink<Destination: View, Label: View>: View {
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let label: () -> Label
    @Namespace private var space
    private let effects = LightEffects()

    var body: some View {
        let isOn = effects.growsCards
        NavigationLink { destination().grown(from: "card", in: isOn ? space : nil) } label: { label().growSource("card", in: space) }
            .buttonStyle(.forgeTile)
    }
}

extension View {
    /// The card that a screen grows out of. Without a space it stays an ordinary view.
    @ViewBuilder func growSource(_ id: String, in space: Namespace.ID?) -> some View {
        if let space { matchedTransitionSource(id: id, in: space) { $0.clipShape(.rect(cornerRadius: Space.radius)) } } else { self }
    }
    /// The screen that grows out of the card, and goes back into it. iOS lets the user take it back halfway.
    @ViewBuilder func grown(from id: String?, in space: Namespace.ID?) -> some View {
        if let id, let space { navigationTransition(.zoom(sourceID: id, in: space)) } else { self }
    }
}

extension EnvironmentValues {
    /// Where the running workout grows out of: the card on Start or in Trening, or the bar above the tabs.
    @Entry var workoutSpace: Namespace.ID?
}

/// Touches that need more than the ready ones of iOS. iOS itself keeps them silent when the user turned touches off.
@MainActor
enum Haptics {
    private static var engine: CHHapticEngine?
    /// Follows the switch in the settings.
    static var isOn = true

    /// Two clear taps: the rest is over.
    static func restEnd() { play([tap(0), tap(0.28)], fallback: .success) }
    /// A goal of the week or of the day is reached.
    static func goal() { play([tap(0), tap(0.12), tap(0.24)], fallback: .success) }
    /// One long, strong one: a new record.
    static func record() {
        play([tap(0), CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: 0.8), .init(parameterID: .hapticSharpness, value: 0.3)], relativeTime: 0.02, duration: 0.45)], fallback: .success)
    }

    private static func tap(_ time: TimeInterval) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: 1), .init(parameterID: .hapticSharpness, value: 0.5)], relativeTime: time)
    }
    private static func play(_ events: [CHHapticEvent], fallback: UINotificationFeedbackGenerator.FeedbackType) {
        guard isOn else { return }
        do {
            guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
            let engine = try engine ?? CHHapticEngine()
            // Only touches, so that music of the workout is left alone.
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = true
            self.engine = engine
            try engine.start()
            try engine.makePlayer(with: CHHapticPattern(events: events, parameters: [])).start(atTime: CHHapticTimeImmediate)
        } catch {
            engine = nil
            UINotificationFeedbackGenerator().notificationOccurred(fallback)
        }
    }
}

extension View {
    /// Like `sensoryFeedback`, but silent when the user turned touches of FORGE off.
    func touch(_ feedback: SensoryFeedback, trigger: some Equatable, when condition: @escaping @MainActor () -> Bool = { true }) -> some View {
        sensoryFeedback(trigger: trigger) { Haptics.isOn && condition() ? feedback : nil }
    }
}

/// Counts up when a goal is reached while FORGE is open. A running workout covers the screen, so the light waits until it has gone.
private struct GoalLight: ViewModifier {
    let isReached: Bool
    @Binding var light: Int
    @Environment(AppRouter.self) private var router
    @State private var waits = false
    private let effects = LightEffects()
    func body(content: Content) -> some View {
        content
            .onChange(of: isReached) { _, now in
                guard now else { return waits = false }
                if router.isWorkoutOpen { waits = true } else { shine() }
            }
            .onChange(of: router.isWorkoutOpen) { _, isOpen in
                guard !isOpen, waits else { return }
                waits = false
                shine()
            }
    }
    private func shine() {
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            Haptics.goal()
            if effects.celebrates { light += 1 }
        }
    }
}

extension View {
    func goalLight(_ isReached: Bool, _ light: Binding<Int>) -> some View { modifier(GoalLight(isReached: isReached, light: light)) }
}
