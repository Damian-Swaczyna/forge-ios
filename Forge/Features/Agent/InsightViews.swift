import SwiftUI
import ForgeCore

extension Insight.Kind {
    var icon: String {
        switch self {
        case .protein, .proteinShare: "fish"
        case .calories, .dietAverage, .dietRegularity, .dietUnclear: "fork.knife"
        case .sleep, .sleepAverage: "bed.double"
        case .restDay: "pause.circle"
        case .muscles, .neglectedMuscles, .patternBalance: "figure.stand"
        case .restingHeartRate: "heart"
        case .weightTrend, .waistTrend, .bodyFatTrend, .circumferenceTrend, .recomposition, .bodyUnclear: "scalemass"
        case .planAdherence, .planFulfillment, .comeback: "calendar"
        case .loadSpike, .volumeChange, .effort, .recoveryUnclear: "chart.bar"
        case .nextStep, .strengthGrowing, .strengthStalled, .strengthFalling, .strengthUnclear, .relativeStrength: "chart.line.uptrend.xyaxis"
        }
    }
}

/// One finding with everything it is based on. The same view everywhere, so a number never looks surer in one place than in another.
struct InsightRow: View {
    let insight: Insight
    var allowsAnswer = true
    @Environment(AgentStore.self) private var agent
    @Environment(AppSettings.self) private var settings
    @State private var isOpen: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .top, spacing: Space.m) {
                Image(systemName: insight.kind.icon).font(.title3).foregroundStyle(Color.forgeAccentText).frame(width: 30).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(insight.title).font(.subheadline.weight(.semibold))
                    Text(insight.reason).font(.footnote).foregroundStyle(Color.forgeSecondary)
                    if let suggestion = insight.suggestion { Text(suggestion).font(.footnote).padding(.top, 2) }
                }
            }
            .accessibilityElement(children: .combine)
            DisclosureGroup(isExpanded: Binding(get: { isOpen ?? (settings.values.agent.detail == .full) }, set: { isOpen = $0 })) { details } label: {
                Text("Skąd to wiadomo").font(.footnote.weight(.medium)).frame(minHeight: 44)
            }
            .tint(Color.forgeAccentText)
            if allowsAnswer, insight.suggestion != nil, !insight.kind.isGap { AnswerButtons(insight: insight) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            ForEach(insight.evidence, id: \.self) { item in
                Text("\(item.text), \(item.nature.title), \(Plural.text(item.sampleCount, "wartość", "wartości", "wartości")). Źródło: \(sources(item)).")
            }
            Text("\(insight.confidence.title.prefix(1).uppercased())\(insight.confidence.title.dropFirst()), dane kompletne w \(Int((insight.dataCompleteness * 100).rounded()))%.")
            ForEach(insight.limitations, id: \.self) { Text($0) }
            if !insight.missing.isEmpty { Text("Brakuje: \(insight.missing.joined(separator: ", ")).") }
        }
        .font(.footnote).foregroundStyle(Color.forgeSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Space.xs)
    }
    private func sources(_ item: Evidence) -> String {
        let names = DataSource.allCases.filter(item.inputs.contains).map(\.title)
        return names.isEmpty ? "nieznane" : names.joined(separator: ", ")
    }
}

private struct AnswerButtons: View {
    let insight: Insight
    @Environment(AgentStore.self) private var agent
    var body: some View {
        if let old = agent.decision(for: insight) {
            HStack {
                Text(old.action == .accepted ? "Oznaczone jako przydatne." : "Odrzucone. Nie wróci przez 30 dni.").font(.footnote).foregroundStyle(Color.forgeSecondary)
                Spacer()
                Button("Cofnij") { agent.forget([old.id]) }.font(.footnote.weight(.semibold)).tint(Color.forgeAccentText).frame(minHeight: 44)
            }
        } else {
            HStack(spacing: Space.m) {
                Button("Przydatne") { agent.decide(insight, .accepted) }.buttonStyle(.forgeSecondary)
                Button("Odrzuć") { agent.decide(insight, .rejected) }.buttonStyle(.forgeSecondary)
            }
        }
    }
}

/// Two findings that pull in different directions. Shown with both facts, because FORGE can't know which one causes what.
struct ConflictRow: View {
    let conflict: InsightConflict
    var body: some View {
        HStack(alignment: .top, spacing: Space.m) {
            Image(systemName: "arrow.left.arrow.right").font(.title3).foregroundStyle(Color.forgeAccentText).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(conflict.first.title) / \(conflict.second.title)").font(.subheadline.weight(.semibold))
                Text(conflict.text).font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// At most one tip on the start screen, and none during a workout. One line until it is tapped.
struct TipCard: View {
    @Environment(AgentStore.self) private var agent
    @State private var isOpen = false
    var body: some View {
        if let tip = agent.tip() {
            VStack(alignment: .leading, spacing: Space.m) {
                Button { withAnimation(Motion.change) { isOpen.toggle() } } label: {
                    HStack(spacing: Space.m) {
                        Image(systemName: isOpen ? "lightbulb" : tip.kind.icon).foregroundStyle(Color.forgeAccentText).accessibilityHidden(true)
                        Text(isOpen ? "Wskazówka tygodnia" : tip.title).font(.subheadline.weight(.semibold)).lineLimit(isOpen ? 2 : 1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down").font(.footnote).foregroundStyle(Color.forgeSecondary).rotationEffect(.degrees(isOpen ? 180 : 0))
                    }
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isOpen ? "Zwiń wskazówkę tygodnia" : "Wskazówka tygodnia: \(tip.title)")
                .accessibilityIdentifier("weeklyTip")
                if isOpen {
                    InsightRow(insight: tip)
                    NavigationLink { AssistantView() } label: { Label("Zapytaj asystenta", systemImage: "text.bubble") }.buttonStyle(.forgeSecondary)
                }
            }
            .forgeCard(padding: isOpen ? Space.l : Space.m)
            .onAppear { agent.markShown(tip) }
        }
    }
}
