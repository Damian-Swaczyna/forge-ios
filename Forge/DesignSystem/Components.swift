import SwiftUI
import UIKit
import ForgeCore

struct CardStyle: ViewModifier {
    var padding: CGFloat = Space.l
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.forgeCard, in: .rect(cornerRadius: Space.radius))
            .overlay(RoundedRectangle(cornerRadius: Space.radius).strokeBorder(Color.forgeStroke.opacity(0.6)))
    }
}

extension View {
    func forgeCard(padding: CGFloat = Space.l) -> some View { modifier(CardStyle(padding: padding)) }

    /// Shared look of every scrolling screen.
    func forgeScreen() -> some View {
        scrollContentBackground(.hidden).background(Color.forgeBackground.ignoresSafeArea()).foregroundStyle(Color.forgeText)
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

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.forgeOnAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, Space.m)
            .background(Color.forgeAccent.gradient, in: .rect(cornerRadius: 16))
            .opacity(isEnabled ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.forgeText)
            .frame(maxWidth: .infinity, minHeight: 46)
            .padding(.horizontal, Space.m)
            .background(Color.forgeRaised, in: .rect(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle { static var forgePrimary: PrimaryButtonStyle { .init() } }
extension ButtonStyle where Self == SecondaryButtonStyle { static var forgeSecondary: SecondaryButtonStyle { .init() } }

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
            Text(value).font(.forgeNumber).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText()).animation(.smooth, value: value)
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
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .frame(minHeight: 38)
                .foregroundStyle(isOn ? Color.forgeOnAccent : Color.forgeText)
                .background(isOn ? Color.forgeAccent : Color.forgeRaised, in: .capsule)
                // Reacts to touches a little outside the shape, 44 points in all.
                .contentShape(Rectangle().inset(by: -3))
        }
        .buttonStyle(.plain)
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
    var body: some View {
        GeometryReader { geo in
            let filled = geo.size.width * min(max(value, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.forgeRaised)
                Capsule().fill(color).frame(width: filled)
                    .overlay {
                        OneShot(trigger: light, duration: 0.9) { p in
                            Capsule().fill(.white.opacity(0.35 * (1 - p))).shadow(color: color, radius: 9 * (1 - p))
                        }
                    }
                    .overlay(alignment: .trailing) { Color.clear.frame(width: 1, height: 1).overlay { Sparks(trigger: light, count: 12, radius: 34, delay: sparkDelay) } }
            }
        }
        .frame(height: 8)
        .animation(isSmooth ? .smooth : nil, value: value)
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
    let onChange: (Double) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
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
