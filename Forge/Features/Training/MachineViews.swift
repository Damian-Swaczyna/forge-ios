import SwiftUI
import ForgeCore

/// What the weight from the machine used last means on the one in this workout.
struct MachineTranslation: Equatable, Identifiable {
    var from: MachineTranslator.Machine
    var to: MachineTranslator.Machine
    var weightKg: Double
    var id: String { "\(from.id)|\(to.id)" }

    /// Only when the other machine was used more recently. Otherwise the last result on this machine is the better guide.
    init?(slug: String, variant: String, stepKg: Double?, sessions: [SessionRecord]) {
        let translator = MachineTranslator(exerciseID: slug, sessions: sessions)
        guard let to = translator.usable.first(where: { $0.variant == variant }), let from = translator.usable.first(where: { $0.variant != variant }), from.lastDate > to.lastDate,
              let weight = translator.weight(from.best.weightKg, from: from.variant, to: variant, stepKg: stepKg) else { return nil }
        (self.from, self.to, weightKg) = (from, to, weight)
    }
    static func title(_ machine: MachineTranslator.Machine) -> String { machine.variant.isEmpty ? "Bez nazwy maszyny" : machine.variant }
}

/// One line in the running workout. It opens the explanation.
struct MachineHint: View {
    let item: WorkoutExercise
    let workout: Workout
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var translation: MachineTranslation?
    @State private var opened: MachineTranslation?

    private struct Input: Hashable { var variant: String, slug: String, workouts: Int, step: Double? }

    var body: some View {
        VStack(spacing: 0) {
            if let translation {
                Button { opened = translation } label: {
                    HStack {
                        Label("Na tej maszynie około \(settings.weight(translation.weightKg, decimals: 2))", systemImage: "arrow.left.arrow.right").font(.subheadline.weight(.semibold)).monospacedDigit()
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.forgeSecondary).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("machineHint")
            }
        }
        .task(id: Input(variant: item.variant, slug: item.exerciseSlug, workouts: store.sessions.count, step: store.weightStep(for: item))) {
            translation = item.kind == .weighted ? MachineTranslation(slug: item.exerciseSlug, variant: item.variant, stepKg: store.weightStep(for: item), sessions: store.sessions.filter { $0.id != workout.id }) : nil
        }
        .sheet(item: $opened) { MachineTranslationView(name: item.exerciseName, translation: $0) { store.setOpenSets(of: item, to: $0) } }
    }
}

private struct MachineTranslationView: View {
    let name: String
    let translation: MachineTranslation
    let onUse: (Double) -> Void
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = translation, target = settings.weight(t.weightKg, decimals: 2)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(MachineTranslation.title(t.from)).font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                        Text(settings.weight(t.from.best.weightKg, decimals: 2)).font(.forgeHero)
                        Image(systemName: "arrow.down").font(.title3.bold()).foregroundStyle(Color.forgeAccentText).padding(.vertical, Space.s).accessibilityLabel("to samo co")
                        Text(MachineTranslation.title(t.to)).font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                        Text("około \(target)").font(.forgeHero)
                        Text("na te same \(Plural.text(t.from.best.reps, "powtórzenie", "powtórzenia", "powtórzeń"))").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                    }
                    .monospacedDigit()
                    .forgeCard()
                    VStack(alignment: .leading, spacing: Space.m) {
                        SectionTitle(title: "Z czego to wynika")
                        ForEach([t.from, t.to]) { machine in
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(MachineTranslation.title(machine)).font(.subheadline.weight(.medium))
                                    Text("ostatnio \(settings.describe(machine.best, kind: .weighted))").font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                                }
                                Spacer()
                                Text(Plural.workouts(machine.workouts)).font(.subheadline)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .forgeCard()
                    Button("Wpisz \(target) do serii") {
                        onUse(t.weightKg)
                        dismiss()
                    }
                    .buttonStyle(.forgePrimary)
                    .accessibilityIdentifier("useTranslation")
                    Text("Liczone tylko z Twoich wyników, z co najmniej \(MachineTranslator.minimumWorkouts) treningów na każdej maszynie. Zmienią się tylko serie, których jeszcze nie odhaczono.").font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                .padding(Space.l)
            }
            .forgeScreen()
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() } } }
        }
        .tint(Color.forgeAccentText)
    }
}

/// How to load a bar. All weights here are in the user's unit.
struct PlatesView: View {
    let item: WorkoutExercise
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var total = 0.0

    private var unit: WeightUnit { settings.values.weightUnit }
    private var bar: Double { rounded(unit.fromKg(settings.barKg(for: item.exerciseSlug))) }
    private var plates: [Double] { settings.platesKg.map { rounded(unit.fromKg($0)) } }
    private func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
    private func text(_ value: Double) -> String { "\(NumberText.short(value, decimals: 2)) \(unit.rawValue)" }

    var body: some View {
        let loading = Plates.load(total, bar: bar, plates: plates)
        let bars = unit == .kg ? Plates.barsKg : Plates.barsLb
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text("Na sztandze ma być").font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                            NumberField(label: "Ciężar całkowity", value: total, placeholder: "0", decimals: 2, maximum: 1000) { total = $0 }.font(.forgeHero).fixedSize().accessibilityIdentifier("plateTotal")
                            Text(unit.rawValue).font(.forgeNumber).foregroundStyle(Color.forgeSecondary)
                        }
                        if let loading { BarDrawing(plates: loading.plates).frame(height: 130).accessibilityHidden(true) }
                    }
                    .forgeCard()

                    VStack(alignment: .leading, spacing: Space.m) {
                        SectionTitle(title: "Na każdą stronę")
                        if let loading {
                            if loading.plates.isEmpty { Text("Sama sztanga, bez talerzy.").foregroundStyle(Color.forgeSecondary) }
                            ForEach(loading.plates) { plate in
                                HStack {
                                    Text(text(plate.weight))
                                    Spacer()
                                    Text("× \(plate.count)").fontWeight(.semibold)
                                }
                                .monospacedDigit()
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("plate")
                            }
                            if !loading.isExact { Text("Z tych talerzy wychodzi najbliżej \(text(loading.total)).").font(.footnote).foregroundStyle(Color.forgeAccentText) }
                        } else {
                            Text("Sama sztanga waży więcej.").foregroundStyle(Color.forgeSecondary)
                        }
                    }
                    .forgeCard()

                    VStack(spacing: Space.m) {
                        HStack {
                            Text("Sztanga")
                            Spacer()
                            Picker("Sztanga", selection: Binding(get: { bar }, set: { new in settings.update { $0.barByExercise[item.exerciseSlug] = unit.toKg(new) } })) {
                                ForEach(bars.contains(bar) ? bars : bars + [bar], id: \.self) { Text($0 == 0 ? "bez wagi sztangi" : text($0)).tag($0) }
                            }
                            .tint(Color.forgeAccentText)
                        }
                        NavigationLink { PlateChoiceView() } label: {
                            HStack {
                                Text("Talerze w siłowni")
                                Spacer()
                                Text("Zmień").foregroundStyle(Color.forgeAccentText)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .forgeCard()
                    Text("Sztanga jest zapamiętana dla tego ćwiczenia, a talerze dla siłowni.").font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                .padding(Space.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .forgeScreen()
            .navigationTitle("Talerze")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() } } }
            .keyboardDoneButton()
        }
        .tint(Color.forgeAccentText)
        .onAppear {
            let sets = item.orderedSets
            let kg = (sets.first { !$0.isCompleted } ?? sets.last)?.weightKg ?? 0
            let known = kg > 0 ? kg : store.previousPerformance(of: item.exerciseSlug, kind: item.kind, variant: item.variant)?.sets.map(\.weightKg).max() ?? 0
            total = known > 0 ? rounded(unit.fromKg(known)) : bar
        }
    }
}

/// One end of the bar. Bigger plates are taller and brighter.
private struct BarDrawing: View {
    let plates: [Plates.Loading.Plate]
    var body: some View {
        let all = plates.flatMap { plate in Array(repeating: plate.weight, count: plate.count) }
        let biggest = all.first ?? 1, sizes = plates.map(\.weight)
        GeometryReader { geo in
            let width = min(24, max(5, (geo.size.width * 0.55) / CGFloat(max(1, all.count)) - 4))
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 3).fill(Color.forgeSecondary.opacity(0.6)).frame(width: geo.size.width * 0.28, height: 10)
                ForEach(Array(all.enumerated()), id: \.offset) { _, weight in
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.forgeAccent.opacity(1 - 0.18 * Double(sizes.firstIndex(of: weight) ?? 0)))
                        .frame(width: width, height: geo.size.height * (0.4 + 0.6 * (weight / biggest).squareRoot()))
                }
                RoundedRectangle(cornerRadius: 3).fill(Color.forgeSecondary.opacity(0.6)).frame(width: geo.size.width * 0.1, height: 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
