import SwiftUI
import SwiftData
import ForgeCore

/// Plans to start from. What is added becomes the user's own days.
struct ReadyPlansView: View {
    var onAdded: () -> Void = {}
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var days: Int?

    var body: some View {
        let shown = ReadyPlan.all.filter { plan in days.map { plan.perWeek.contains($0) } ?? true }
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        Chip(title: "Wszystkie", isOn: days == nil) { days = nil }
                        ForEach([2, 3, 4], id: \.self) { n in Chip(title: "\(n) dni", isOn: days == n) { days = n } }
                    }
                }
                if let gym = settings.gym { Text("Dopasowane do „\(gym.name)”.").font(.subheadline).foregroundStyle(Color.forgeSecondary) }
                ForEach(shown) { plan in
                    NavigationLink { ReadyPlanView(plan: plan, onAdded: onAdded) } label: {
                        VStack(alignment: .leading, spacing: Space.s) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(plan.name).font(.forgeTitle).multilineTextAlignment(.leading)
                                Spacer()
                                Text(plan.perWeekText).font(.forgeLabel).foregroundStyle(Color.forgeAccentText)
                            }
                            Text(plan.summary).font(.subheadline).foregroundStyle(Color.forgeSecondary).multilineTextAlignment(.leading)
                            Text(plan.level.title).font(.footnote).foregroundStyle(Color.forgeSecondary)
                        }
                        .forgeCard()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("readyPlan")
                }
                Text("Plan dodaje się jako Twoje dni. Każde ćwiczenie, serie i powtórzenia możesz potem zmienić.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Gotowe plany")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } } }
    }
}

private struct ReadyPlanView: View {
    let plan: ReadyPlan
    let onAdded: () -> Void
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutStore.self) private var store
    @Query private var days: [PlanDay]
    @State private var asks = false

    var body: some View {
        let fitted = plan.fitted(to: settings.gym)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                Text(plan.summary).foregroundStyle(Color.forgeSecondary)
                ForEach(fitted.plan.days) { day in
                    VStack(alignment: .leading, spacing: Space.m) {
                        SectionTitle(title: day.name, detail: Plural.text(day.targets.count, "ćwiczenie", "ćwiczenia", "ćwiczeń"))
                        PlanTargets(targets: day.targets)
                    }
                    .forgeCard()
                }
                if !fitted.replaced.isEmpty || !fitted.dropped.isEmpty {
                    let names = { (id: String) in ExerciseCatalog.definition(id)?.name ?? id }
                    VStack(alignment: .leading, spacing: Space.s) {
                        SectionTitle(title: "Zmienione dla Twojej siłowni")
                        ForEach(fitted.replaced.sorted { $0.key < $1.key }, id: \.key) { old, new in Text("\(names(old)) → \(names(new))").font(.subheadline).foregroundStyle(Color.forgeSecondary) }
                        ForEach(fitted.dropped, id: \.self) { Text("\(names($0)): brak zamiennika, pominięte").font(.subheadline).foregroundStyle(Color.forgeSecondary) }
                    }
                    .forgeCard()
                }
                Button("Dodaj do mojego planu") { if days.isEmpty { add(fitted.plan) } else { asks = true } }
                    .buttonStyle(.forgePrimary).disabled(fitted.plan.days.isEmpty).accessibilityIdentifier("addReadyPlan")
                Text("To ogólny plan, a nie zalecenie trenera ani lekarza. Dobierz ciężar tak, żeby technika była czysta.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle(plan.name)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Masz już plan", isPresented: $asks, titleVisibility: .visible) {
            Button("Dodaj obok obecnego") { add(fitted.plan) }
            Button("Zastąp obecny plan", role: .destructive) { add(fitted.plan, replacing: true) }
        } message: { Text("Dni idą po kolei, więc dwa plany obok siebie będą się przeplatać. Wykonane treningi zostają w obu przypadkach.") }
    }
    private func add(_ plan: ReadyPlan, replacing: Bool = false) {
        store.add(plan, replacing: replacing)
        onAdded()
    }
}
