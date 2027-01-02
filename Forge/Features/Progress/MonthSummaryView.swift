import SwiftUI
import ForgeCore

/// A calendar month on one screen: what grew, what stands still and one thing to improve.
struct MonthSummaryView: View {
    @Environment(AgentStore.self) private var agent
    @Environment(AppSettings.self) private var settings
    @State private var month: Date?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                if let snapshot = agent.snapshot, let summary = MonthSummary(snapshot, month: month ?? MonthSummary.suggestedMonth(snapshot)) {
                    picker(summary, first: snapshot.sessions.last?.date)
                    content(summary)
                } else { ProgressView().frame(maxWidth: .infinity) }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Podsumowanie miesiąca")
        .navigationBarTitleDisplayMode(.inline)
        .task { if agent.snapshot == nil { await agent.refresh() } }
    }

    private func picker(_ summary: MonthSummary, first: Date?) -> some View {
        let isFirst = first.map { $0 >= summary.start } ?? true
        return HStack {
            Button { move(-1, from: summary.start) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.disabled(isFirst).opacity(isFirst ? 0.3 : 1).accessibilityLabel("Poprzedni miesiąc")
            Spacer()
            VStack(spacing: 0) {
                Text(summary.start.formatted(.dateTime.month(.wide).year())).font(.headline)
                if summary.isRunning { Text("jeszcze trwa").font(.footnote).foregroundStyle(Color.forgeSecondary) }
            }
            Spacer()
            Button { move(1, from: summary.start) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.disabled(summary.isRunning).opacity(summary.isRunning ? 0.3 : 1).accessibilityLabel("Następny miesiąc")
        }
        .tint(Color.forgeAccentText)
    }
    private func move(_ by: Int, from start: Date) { withAnimation(Motion.change) { month = Calendar.current.date(byAdding: .month, value: by, to: start) } }

    @ViewBuilder private func content(_ s: MonthSummary) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("Jedna rzecz do poprawy").font(.forgeLabel).foregroundStyle(Color.forgeAccentText)
            Text(s.improvement).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("improvement")
        }
        .forgeCard()
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .top) {
                StatTile(label: "treningi, wcześniej \(s.before.workouts)", value: "\(s.now.workouts)")
                StatTile(label: "serie, wcześniej \(s.before.sets)", value: "\(s.now.sets)")
                if s.now.cardioMinutes + s.before.cardioMinutes > 0 { StatTile(label: "min cardio, wcześniej \(s.before.cardioMinutes)", value: "\(s.now.cardioMinutes)") }
            }
            if let change = s.weightChange { Text("Masa ciała w tym miesiącu: \(change < 0 ? "−" : "+")\(settings.weight(abs(change)))").font(.subheadline).foregroundStyle(Color.forgeSecondary) }
        }
        .forgeCard()
        if s.growing.isEmpty, s.standing.isEmpty {
            EmptyCard(icon: "chart.line.uptrend.xyaxis", title: "Za mało, żeby porównać siłę", message: "Potrzebne są 2 treningi z tym samym ćwiczeniem w tym miesiącu i 2 w poprzednim.")
        } else {
            if !s.growing.isEmpty { lifts("Urosło", s.growing) }
            if !s.standing.isEmpty { lifts("Stoi w miejscu albo spada", s.standing) }
            Text("Najlepszy wynik miesiąca obok najlepszego z poprzedniego. Siła maksymalna (1RM) jest szacowana z serii.").font(.footnote).foregroundStyle(Color.forgeSecondary)
        }
    }

    private func lifts(_ title: String, _ list: [MonthSummary.Lift]) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: title, detail: "\(list.count)")
            ForEach(list) { lift in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lift.name).font(.subheadline.weight(.medium))
                        Text("\(settings.text(lift.before, metric: lift.metric)) → \(settings.text(lift.after, metric: lift.metric))").font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                    }
                    Spacer()
                    Text("\(lift.change < 0 ? "−" : "+")\(NumberText.short(abs(lift.change) * 100))%").font(.headline).monospacedDigit()
                        .foregroundStyle(lift.change >= MonthSummary.growth ? Color.forgeAccentText : Color.forgeSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .forgeCard()
    }
}
