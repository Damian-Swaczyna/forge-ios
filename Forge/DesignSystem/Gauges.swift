import SwiftUI
import ForgeCore

/// The scale of FORGE: fine lines around a ring. They light up as far as the value goes.
private struct RingTicks: View, Animatable {
    var value: Double
    let count: Int
    nonisolated var animatableData: Double { get { value } set { value = newValue } }

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2, middle = CGPoint(x: size.width / 2, y: size.height / 2)
            var lit = Path(), dark = Path()
            for i in 0..<count {
                let part = Double(i) / Double(count), angle = part * 2 * .pi - .pi / 2
                let inner = radius - (i % (count / 4) == 0 ? 6 : 4)
                let from = CGPoint(x: middle.x + cos(angle) * inner, y: middle.y + sin(angle) * inner)
                let to = CGPoint(x: middle.x + cos(angle) * (radius - 0.7), y: middle.y + sin(angle) * (radius - 0.7))
                if part < value - 0.0001 { lit.move(to: from); lit.addLine(to: to) } else { dark.move(to: from); dark.addLine(to: to) }
            }
            context.stroke(dark, with: .color(.forgeTick), lineWidth: 1.3)
            context.stroke(lit, with: .color(.forgeAccentText), lineWidth: 1.3)
        }
    }
}

/// How far a goal is: a ring with a scale around it, the same for the week, cardio, food and results.
/// It fills up when it is first seen and moves on from where it was when the value grows.
struct GaugeRing<Center: View>: View {
    /// 0 to 1. More than 1 stays full.
    let value: Double
    var width: CGFloat = 7
    var ticks = 48
    /// Counts the times the goal was just reached.
    var light = 0
    var lightDelay = 0.3
    @ViewBuilder let center: () -> Center
    @State private var shown: Double?
    private let effects = LightEffects()

    init(value: Double, width: CGFloat = 7, ticks: Int = 48, light: Int = 0, lightDelay: Double = 0.3, @ViewBuilder center: @escaping () -> Center) {
        (self.value, self.width, self.ticks, self.light, self.lightDelay, self.center) = (value, width, ticks, light, lightDelay, center)
    }

    var body: some View {
        let isOn = effects.isOn, level = min(max(shown ?? (isOn ? 0 : value), 0), 1)
        ZStack {
            RingTicks(value: level, count: ticks)
            ZStack {
                Circle().stroke(Color.forgeTrack, lineWidth: width)
                arc(level).stroke(Color.forgeAccent, style: StrokeStyle(lineWidth: width, lineCap: .round)).opacity(level > 0 ? 1 : 0)
                OneShot(trigger: light, duration: 1.1, delay: lightDelay) { p in
                    Circle().stroke(Color.forgeAccent, lineWidth: width).shadow(color: .forgeAccent, radius: 14).opacity(1 - p)
                    Circle().stroke(Color.forgeAccent.opacity(0.8 * (1 - p)), lineWidth: 1.5).scaleEffect(1 + 0.3 * RestLight.eased(p))
                }
            }
            .padding(9 + width / 2)
            center().padding(width + 17)
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay { GeometryReader { geo in Sparks(trigger: light, count: 22, radius: geo.size.width * 0.62, delay: lightDelay, duration: 0.9).position(x: geo.size.width / 2, y: geo.size.height / 2) } }
        .onAppear { if shown == nil { withAnimation(isOn ? .easeOut(duration: 0.9) : nil) { shown = value } } }
        .onChange(of: value) { withAnimation(isOn ? .smooth(duration: 0.8) : nil) { shown = value } }
    }

    private func arc(_ level: Double) -> some Shape { Circle().trim(from: 0, to: level).rotation(.degrees(-90)) }
}

/// The same scale laid flat: for the rest between sets and the phases of a movement.
struct TickScale: View, Animatable {
    /// 0 to 1.
    var value: Double
    var count = 60
    /// Every n-th line is longer.
    var big = 10
    var isLit = true
    nonisolated var animatableData: Double { get { value } set { value = newValue } }

    init(value: Double, count: Int = 60, big: Int = 10, isLit: Bool = true) { (self.value, self.count, self.big, self.isLit) = (value, count, big, isLit) }

    var body: some View {
        Canvas { context, size in
            var lit = Path(), dark = Path()
            for i in 0...count {
                let part = Double(i) / Double(count), isBig = i % big == 0
                let height = size.height * (isBig ? 1 : 0.68)
                let line = CGRect(x: part * (size.width - 2), y: size.height - height, width: 2, height: height)
                if part <= value + 0.0001, value > 0 { lit.addRoundedRect(in: line, cornerSize: CGSize(width: 1, height: 1)) } else { dark.addRoundedRect(in: line, cornerSize: CGSize(width: 1, height: 1)) }
            }
            context.fill(dark, with: .color(.forgeTick.opacity(0.8)))
            context.fill(lit, with: .color(isLit ? .forgeAccent : .forgeSecondary))
        }
        .accessibilityHidden(true)
    }
}

/// Parts of a whole next to each other, each filled by itself: the exercises of a workout.
struct SegmentBar: View {
    let parts: [Double]
    private let effects = LightEffects()
    var body: some View {
        HStack(spacing: parts.count > 12 ? 2 : 4) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                Capsule().fill(Color.forgeTrack).overlay(alignment: .leading) {
                    GeometryReader { geo in Capsule().fill(Color.forgeAccent).frame(width: geo.size.width * min(max(part, 0), 1)) }
                }
                .clipShape(.capsule)
            }
        }
        .frame(height: 5)
        .animation(effects.isOn ? .smooth(duration: 0.5) : nil, value: parts)
        .accessibilityHidden(true)
    }
}

/// Names of pages with a line under the chosen one. It slides to the next.
struct PageTabs<Page: Hashable>: View {
    let pages: [(page: Page, title: String)]
    @Binding var selection: Page
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { reader in
            ViewThatFits(in: .horizontal) {
                row(spacing: 0, fills: true)
                ScrollView(.horizontal, showsIndicators: false) { row(spacing: Space.l, fills: false) }
            }
            .onChange(of: selection) { withAnimation(reduceMotion ? nil : .snappy) { reader.scrollTo(selection, anchor: .center) } }
        }
    }

    private func row(spacing: CGFloat, fills: Bool) -> some View {
        HStack(spacing: spacing) {
            ForEach(pages, id: \.page) { item in
                let isOn = item.page == selection
                Button { withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { selection = item.page } } label: {
                    Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(isOn ? Color.forgeText : Color.forgeSecondary)
                        .fixedSize()
                        .frame(minHeight: 44)
                        .overlay(alignment: .bottom) { if isOn { Capsule().fill(Color.forgeAccent).frame(width: 24, height: 3).matchedGeometryEffect(id: "line\(fills)", in: space) } }
                        .frame(maxWidth: fills ? .infinity : nil)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("page-\(item.title)")
                .id(item.page)
            }
        }
    }
}
