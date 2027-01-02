import SwiftUI
import UIKit

/// How things move in FORGE. Each kind of event has one movement, and screens use these names instead of numbers of their own.
/// With "Reduce Motion" everything that changes its place only fades shortly. See docs/RUCH_I_KOMPONENTY.md.
@MainActor
enum Motion {
    private static var isReduced: Bool { UIAccessibility.isReduceMotionEnabled }
    private static func calm(_ animation: Animation) -> Animation { isReduced ? fade : animation }

    // MARK: Touch

    /// Under the finger. Fast, so that it never feels late.
    static let press = Animation.easeOut(duration: 0.09)
    static let release = Animation.snappy(duration: 0.28)

    // MARK: State

    /// Something is chosen, opened, added or removed.
    static var change: Animation { calm(.snappy) }
    /// A mark slides to the next place: tabs, pages.
    static var slide: Animation { calm(.snappy(duration: 0.3)) }
    /// A set is done: the big button becomes the small tick.
    static var complete: Animation { calm(.snappy(duration: 0.38)) }
    /// A card moves to another place, or the next exercise opens.
    static var move: Animation { calm(.smooth(duration: 0.5)) }
    /// Arrives with a little spring: a found code, a saved meal.
    static var arrive: Animation { calm(.spring(duration: 0.4, bounce: 0.3)) }
    /// Without any movement.
    static let fade = Animation.easeOut(duration: 0.15)
    static let fadeSlowly = Animation.easeInOut(duration: 0.3)
    /// What leaves is gone before something new can be read over it.
    static let leave = Animation.easeOut(duration: 0.09)

    // MARK: Data

    /// Digits roll to the new value.
    static var number: Animation { calm(.smooth) }
    /// A ring or a bar fills up when it is first seen, and goes on from there later.
    static let fill = Animation.easeOut(duration: 0.9)
    static let refill = Animation.smooth(duration: 0.8)
    /// A chart goes to another stretch of time.
    static var chart: Animation { calm(.smooth(duration: 0.55)) }
    /// Colours of the muscle map.
    static let muscles = Animation.easeInOut(duration: 0.35)

    // MARK: Seconds of the drawn effects

    /// A record lands: its digits roll this long.
    static let record = 0.55
    /// Light runs along the line of a chart.
    static let draw = 1.0
    /// The figure stands up from the exercise, or goes back to it.
    static let stand = 1.0
    /// The figure turns to another side.
    static let turn = 0.6

    /// Starts and ends slowly, for what is drawn frame by frame.
    nonisolated static func eased(_ x: Double) -> Double { let x = min(1, max(0, x)); return x * x * (3 - 2 * x) }
}

/// What a control tells about itself, the same on every screen. A state is never shown by its colour alone: it comes with a word, a symbol or a frame.
enum ControlState: Equatable {
    case idle, selected, active, completed, disabled, loading, success, warning, error

    var ink: Color {
        switch self {
        case .idle, .completed: .forgeText
        case .disabled, .loading: .forgeSecondary
        case .selected, .active, .success: .forgeAccentText
        case .warning: .forgeWarning
        case .error: .forgeDanger
        }
    }
    var fill: Color {
        switch self {
        case .idle, .active, .loading: .forgeRaised
        case .completed: .forgeRaised.opacity(0.55)
        case .disabled: .forgeRaised.opacity(0.3)
        case .selected, .success: .forgeAccent.opacity(0.16)
        case .warning: .forgeWarning.opacity(0.14)
        case .error: .forgeDanger.opacity(0.14)
        }
    }
    var edge: Color {
        switch self {
        case .idle, .completed, .disabled, .loading: .clear
        case .selected, .success: .forgeAccent.opacity(0.55)
        case .active: .forgeAccent.opacity(0.4)
        case .warning: .forgeWarning.opacity(0.5)
        case .error: .forgeDanger.opacity(0.5)
        }
    }
    var icon: String? {
        switch self {
        case .completed, .success: "checkmark"
        case .warning: "exclamationmark.triangle"
        case .error: "xmark"
        default: nil
        }
    }
    static let disabledOpacity = 0.38
}

extension View {
    /// Surface and edge of a control in one of its states.
    func control(_ state: ControlState, radius: CGFloat = Space.control) -> some View {
        foregroundStyle(state.ink)
            .background(state.fill, in: .rect(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(state.edge, lineWidth: 1.2).allowsHitTesting(false) }
    }
}
