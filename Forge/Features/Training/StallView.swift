import SwiftUI
import ForgeCore

/// Shown under the chart of an exercise only when its result stands still or falls.
struct StallLink: View {
    let slug: String
    let variant: String
    @Environment(AgentStore.self) private var agent
    @Environment(WorkoutStore.self) private var store
    @State private var found: Found?

    private struct Found: Equatable { var name: String, check: StallCheck }
    private struct Input: Hashable { var slug: String, variant: String, day: Date?, workouts: Int }

    var body: some View {
        VStack(spacing: 0) {
            if let found {
                NavigationLink { StallView(slug: slug, name: found.name, check: found.check) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Dlaczego stoję w miejscu").font(.subheadline.weight(.semibold))
                            Text(found.check.main == nil ? "Sprawdź, co FORGE wziął pod uwagę" : "Prawdopodobnie: \(found.check.title.lowercased())").font(.footnote).foregroundStyle(Color.forgeSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Color.forgeSecondary).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("whyStalled")
            }
        }
        .task(id: Input(slug: slug, variant: variant, day: agent.snapshot?.now, workouts: store.sessions.count)) {
            if agent.snapshot == nil { await agent.refresh() }
            guard let snapshot = agent.snapshot else { return }
            found = StrengthTrend(slug, variant: variant, in: snapshot).flatMap { trend in StallCheck(trend, in: snapshot).map { Found(name: trend.name, check: $0) } }
        }
    }
}

/// The likely reason first, then everything that was checked.
struct StallView: View {
    let slug: String
    let name: String
    let check: StallCheck
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var didSetRest = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text(check.main == nil ? "Wynik stoi w miejscu" : "Najbardziej prawdopodobny powód").font(.forgeLabel).foregroundStyle(Color.forgeAccentText)
                    Text(check.title).font(.title2.bold())
                    if let main = check.main { Text("\(main.factor.title): \(main.detail).").foregroundStyle(Color.forgeSecondary) }
                    Text(check.advice)
                }
                .forgeCard()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("stallReason")

                if let rest = check.suggestedRest {
                    Button {
                        store.setRest(rest, slug: slug)
                        withAnimation(Motion.change) { didSetRest = true }
                    } label: {
                        if didSetRest { Label("Przerwa ustawiona na \(NumberText.duration(rest))", systemImage: "checkmark") } else { Text("Ustaw przerwę \(NumberText.duration(rest))") }
                    }
                    .buttonStyle(.forgePrimary)
                    .disabled(didSetRest)
                    .accessibilityIdentifier("setSuggestedRest")
                }

                VStack(alignment: .leading, spacing: Space.m) {
                    SectionTitle(title: "Co sprawdziłem", detail: "ostatnie \(Plural.text(check.days, "dzień", "dni", "dni"))")
                    ForEach(check.items) { item in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.factor.title).font(.subheadline.weight(.medium))
                                Text(item.detail).font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                            }
                            Spacer()
                            Text(word(item.state)).font(.subheadline).foregroundStyle(item.state == .reason ? Color.forgeAccentText : item.state == .fine ? Color.forgeText : Color.forgeSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .forgeCard()

                Text("To wskazówka z Twoich danych, nie pewność. Zmień jedną rzecz i sprawdź po 3 treningach.").font(.footnote).foregroundStyle(Color.forgeSecondary).padding(.horizontal, Space.xs)
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func word(_ state: StallCheck.State) -> String {
        switch state {
        case .reason: "możliwy powód"
        case .fine: "w porządku"
        case .unknown: "brak danych"
        }
    }
}
