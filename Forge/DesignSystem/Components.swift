import SwiftUI
import UIKit
import ForgeCore

/// What a card is for. All of them share shape, surface and light; only these differences are allowed.
enum CardKind: Equatable {
    /// Text, rows, statistics and charts.
    case standard
    /// The one thing to do next on a screen.
    case main
    /// Something was reached.
    case achievement
    /// What is being done now. The frame shows how much of it is finished, 0 to 1.
    case active(Double)
    /// Needs attention before something goes wrong.
    case warning
}

struct CardStyle: ViewModifier {
    var kind = CardKind.standard
    var padding: CGFloat = Space.l
    private let effects = LightEffects()

    init(kind: CardKind = .standard, padding: CGFloat = Space.l) { (self.kind, self.padding) = (kind, padding) }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Space.radius, style: .circular)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { shape.fill(LinearGradient(colors: [top, .forgeCard], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.75))) }
            .overlay { shape.strokeBorder(LinearGradient(colors: [.forgeTopEdge, .forgeHairline], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.2)), lineWidth: 1).allowsHitTesting(false) }
            .overlay { frame(shape).allowsHitTesting(false).accessibilityHidden(true) }
    }

    private var top: Color {
        switch kind {
        case .main: .forgeCardMain
        case .achievement: .forgeCardLit
        default: .forgeCardTop
        }
    }
    @ViewBuilder private func frame(_ shape: RoundedRectangle) -> some View {
        switch kind {
        case .standard, .main: EmptyView()
        case .achievement: shape.strokeBorder(Color.forgeAccent.opacity(0.5), lineWidth: 1.2)
        case .warning: shape.strokeBorder(Color.forgeWarning.opacity(0.5), lineWidth: 1.2)
        case .active(let share):
            CardOutline(inset: 0.9).trim(from: 0, to: min(max(share, 0), 1))
                .stroke(Color.forgeAccent, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .opacity(share <= 0 ? 0 : share < 0.999 ? 0.9 : 0.4)
                .animation(effects.isOn ? Motion.move : nil, value: share)
        }
    }
}

extension View {
    /// What scrolls under a header fades into the background, without an edge.
    func topShade() -> some View {
        background {
            LinearGradient(stops: [.init(color: .forgeBackground, location: 0), .init(color: .forgeBackground.opacity(0.97), location: 0.9), .init(color: .forgeBackground.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .padding(.bottom, -14).ignoresSafeArea().allowsHitTesting(false)
        }
    }
}

/// A form whose rows have the colour of the cards.
struct ForgeForm<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View { Form { Group { content() }.listRowBackground(Color.forgeCardTop) } }
}

/// The screen behind everything: nearly black, with a little light from above that gives the cards their depth.
struct ForgeBackdrop: View {
    var body: some View {
        GeometryReader { geo in
            Color.forgeBackground.overlay(alignment: .top) {
                RadialGradient(colors: [.forgeGlow, .forgeGlow.opacity(0)], center: UnitPoint(x: 0.5, y: -0.1), startRadius: 0, endRadius: max(320, geo.size.width))
                    .frame(height: 420)
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    func forgeCard(_ kind: CardKind = .standard, padding: CGFloat = Space.l) -> some View { modifier(CardStyle(kind: kind, padding: padding)) }

    /// Shared look of every scrolling screen.
    func forgeScreen() -> some View {
        scrollContentBackground(.hidden).background(ForgeBackdrop()).foregroundStyle(Color.forgeText)
    }

    /// Adds a button above number keyboards, which have no return key.
    func keyboardDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Gotowe") { hideKeyboard() }.fontWeight(.semibold)
            }
        }
    }
}

@MainActor func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// What was just done, with a way back.
struct UndoBar: View {
    let text: String
    let action: () -> Void
    var body: some View {
        HStack {
            Text(text).font(.subheadline)
            Spacer()
            Button("Cofnij", action: action).font(.subheadline.weight(.semibold)).tint(Color.forgeAccentText).frame(minHeight: 44).accessibilityIdentifier("undo")
        }
    }
}

/// Every touch answers in the same way: the thing gets a little smaller and dimmer under the finger.
private struct Pressed: ViewModifier {
    let isPressed: Bool
    var scale = 0.97
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.scaleEffect(isPressed && !reduceMotion ? scale : 1).opacity(isPressed ? 0.82 : 1)
            .animation(reduceMotion ? nil : isPressed ? Motion.press : Motion.release, value: isPressed)
    }
}

/// The main thing to do. At most one on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 52
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.forgeOnAccent)
            .multilineTextAlignment(.center)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, Space.m)
            .background { LimeSurface(radius: Space.control) }
            .opacity(isEnabled ? 1 : ControlState.disabledOpacity)
            .modifier(Pressed(isPressed: configuration.isPressed))
    }
}

/// The lime of buttons and ticks: lit from above, with a fine bright edge.
struct LimeSurface: View {
    var radius: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: radius).fill(LinearGradient(colors: [.forgeAccentTop, .forgeAccentBottom], startPoint: .top, endPoint: .bottom))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1) }
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.forgeText)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, Space.m)
            .background(Color.forgeRaised, in: .rect(cornerRadius: Space.control))
            .overlay { RoundedRectangle(cornerRadius: Space.control).strokeBorder(LinearGradient(colors: [.forgeHairline, .clear], startPoint: .top, endPoint: .center), lineWidth: 1) }
            .opacity(isEnabled ? 1 : ControlState.disabledOpacity)
            .modifier(Pressed(isPressed: configuration.isPressed))
    }
}

/// A card or a row that opens something.
struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.modifier(Pressed(isPressed: configuration.isPressed, scale: 0.98)) }
}

extension ButtonStyle where Self == PrimaryButtonStyle { static var forgePrimary: PrimaryButtonStyle { .init() } }
extension ButtonStyle where Self == SecondaryButtonStyle { static var forgeSecondary: SecondaryButtonStyle { .init() } }
extension ButtonStyle where Self == TileButtonStyle { static var forgeTile: TileButtonStyle { .init() } }

/// A small round button in the corner of a card.
struct CornerButtonLabel: View {
    let icon: String
    var body: some View {
        Image(systemName: icon).font(.subheadline.weight(.semibold)).foregroundStyle(Color.forgeText)
            .frame(width: 34, height: 34).background(Color.forgeRaised, in: .circle)
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }
}

/// A symbol on its own little plate, in front of rows and titles.
struct IconPlate: View {
    let icon: String
    var isLit = false
    var tint: Color = .forgeAccentText
    var body: some View {
        Image(systemName: icon).font(.subheadline.weight(.semibold)).foregroundStyle(isLit ? tint : Color.forgeSecondary)
            .frame(width: 36, height: 36)
            .background(isLit ? tint.opacity(0.14) : Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
            .accessibilityHidden(true)
    }
}

/// What was gained: "+10 kg".
struct GainBadge: View {
    let text: String
    var isGain = true
    var body: some View {
        Text(text).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(isGain ? Color.forgeAccentText : Color.forgeSecondary)
            .padding(.horizontal, 10).padding(.vertical, 5).background(isGain ? Color.forgeAccent.opacity(0.14) : Color.forgeRaised, in: .rect(cornerRadius: 10))
    }
}

/// A number with its unit: the number counts, the unit stays quiet.
struct Measure: View {
    let value: String
    var unit = ""
    var font = Font.forgeNumber
    /// Direction for the digits when the value changes.
    var number: Double?
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).font(font).monospacedDigit().contentTransition(number.map { .numericText(value: $0) } ?? .numericText())
            if !unit.isEmpty { Text(unit).font(.forgeLabel).foregroundStyle(Color.forgeSecondary) }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// One of the three parts of food: name, amount, goal and a bar.
struct MacroColumn: View {
    let title: String
    let value: Double
    let target: Double
    let color: Color
    var reached = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(Color.forgeSecondary).lineLimit(1).minimumScaleFactor(0.7)
            Measure(value: "\(Int(value.rounded()))", unit: target > 0 ? "/ \(Int(target)) g" : "g", font: .forgeValue, number: value)
                .lightPop(reached, scale: 1.2, delay: 0.5, anchor: .leading)
            if target > 0 { ProgressBar(value: value / target, color: color, light: reached, height: 5) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct SectionTitle: View {
    let title: String
    var detail: String?
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.forgeTitle).accessibilityAddTraits(.isHeader)
            Spacer()
            if let detail { Text(detail).font(.forgeLabel).foregroundStyle(Color.forgeSecondary) }
        }
    }
}

struct StatTile: View {
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(value).font(.forgeNumber).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText()).animation(Motion.number, value: value)
            Text(label).font(.forgeLabel).foregroundStyle(Color.forgeSecondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct EmptyCard: View {
    let icon: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: Space.s) {
            Image(systemName: icon).font(.title).foregroundStyle(Color.forgeAccentText).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(Color.forgeSecondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.l)
        .forgeCard()
    }
}

struct Chip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(minHeight: 38)
                .control(isOn ? .selected : .idle, radius: 19)
                // Reacts to touches a little outside the shape, 44 points in all.
                .contentShape(Rectangle().inset(by: -3))
        }
        .buttonStyle(.forgeTile)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct ProgressBar: View {
    let value: Double
    var color: Color = .forgeAccent
    /// Counts the times the bar should flash with sparks at its end.
    var light = 0
    var sparkDelay = 0.4
    /// Off where the value itself is already updated on every frame, because the bar would trail behind.
    var isSmooth = true
    var height: CGFloat = 7
    var body: some View {
        GeometryReader { geo in
            let filled = geo.size.width * min(max(value, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.forgeTrack)
                Capsule().fill(color).frame(width: filled)
                    .overlay {
                        OneShot(trigger: light, duration: 0.9) { p in
                            Capsule().fill(.white.opacity(0.35 * (1 - p))).shadow(color: color, radius: 9 * (1 - p))
                        }
                    }
                    .overlay(alignment: .trailing) { Color.clear.frame(width: 1, height: 1).overlay { Sparks(trigger: light, count: 12, radius: 34, delay: sparkDelay) } }
            }
        }
        .frame(height: height)
        .animation(isSmooth ? Motion.number : nil, value: value)
        .accessibilityHidden(true)
    }
}

/// Number input that accepts a comma or a dot and ignores anything invalid.
/// It doesn't show "0", unless `isEmpty` says apart whether there is a value.
struct NumberField: View {
    let label: String
    let value: Double
    var placeholder = "0"
    var decimals = 2
    var maximum = 9999.0
    /// Set where an empty field means something else than 0.
    var isEmpty: Bool?
    var onClear: (() -> Void)?
    /// Digits roll when the value changes without typing, as with plus and minus.
    var rolls = false
    let onChange: (Double) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .foregroundStyle(showsDigits ? Color.clear : Color.forgeText)
            .overlay {
                if showsDigits {
                    Text(text).foregroundStyle(Color.forgeText).lineLimit(1).contentTransition(.numericText(value: value)).animation(Motion.number, value: text)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .keyboardType(decimals == 0 ? .numberPad : .decimalPad)
            .focused($focused)
            .onAppear { text = format(value) }
            .onChange(of: value) { _, new in if !focused { text = format(new) } }
            .onChange(of: isEmpty) { if !focused { text = format(value) } }
            .onChange(of: text) { _, new in
                guard focused else { return }
                if new.isEmpty { if let onClear { onClear() } else { onChange(0) } } else if let number = NumberText.parse(new) { onChange(min(number, maximum)) }
            }
            .onChange(of: focused) { _, now in if !now { text = format(value) } }
            .accessibilityLabel(label)
    }

    private var showsDigits: Bool { rolls && !focused && !text.isEmpty }
    private func format(_ v: Double) -> String {
        (isEmpty ?? (v == 0)) ? "" : v.formatted(.number.precision(.fractionLength(0...decimals)).grouping(.never))
    }
}

/// A labelled row with a number and its unit, for forms.
struct NumberRow: View {
    let label: String
    let unit: String
    let value: Double
    var decimals = 1
    var maximum = 9999.0
    var isEmpty: Bool?
    var onClear: (() -> Void)?
    let onChange: (Double) -> Void
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            NumberField(label: label, value: value, placeholder: isEmpty == nil ? "0" : "–", decimals: decimals, maximum: maximum, isEmpty: isEmpty, onClear: onClear, onChange: onChange)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
            Text(unit).foregroundStyle(Color.forgeSecondary)
        }
    }
}
