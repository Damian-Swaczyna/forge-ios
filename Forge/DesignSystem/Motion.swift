import CoreHaptics
import SwiftUI
import UIKit

/// A link whose card grows into the screen that it opens, and shrinks back. Without light effects it opens like any other.
struct GrowingLink<Destination: View, Label: View>: View {
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let label: () -> Label
    @Namespace private var space
    private let effects = LightEffects()

    var body: some View {
        let isOn = effects.isOn
        NavigationLink { destination().modifier(Grown(space: space, isOn: isOn)) } label: {
            label().matchedTransitionSource(id: "card", in: space) { $0.clipShape(.rect(cornerRadius: Space.radius)) }
        }
        .buttonStyle(.plain)
    }

    private struct Grown: ViewModifier {
        let space: Namespace.ID, isOn: Bool
        func body(content: Content) -> some View {
            if isOn { content.navigationTransition(.zoom(sourceID: "card", in: space)) } else { content }
        }
    }
}

/// Touches that need more than the ready ones of iOS. iOS itself keeps them silent when the user turned touches off.
@MainActor
enum Haptics {
    private static var engine: CHHapticEngine?

    /// Two clear taps: the rest is over.
    static func restEnd() { play([tap(0), tap(0.28)], fallback: .success) }
    /// One long, strong one: a new record.
    static func record() {
        play([tap(0), CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: 0.8), .init(parameterID: .hapticSharpness, value: 0.3)], relativeTime: 0.02, duration: 0.45)], fallback: .success)
    }

    private static func tap(_ time: TimeInterval) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: 1), .init(parameterID: .hapticSharpness, value: 0.5)], relativeTime: time)
    }
    private static func play(_ events: [CHHapticEvent], fallback: UINotificationFeedbackGenerator.FeedbackType) {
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
