import SwiftUI
import SwiftData
import ForgeCore

/// Fat and lean mass over time. Built only from body fat values the user measured, never guessed from weight.
struct BodyCompositionCard: View {
    let range: TimeRange
    @Environment(AppSettings.self) private var settings
    @Query(sort: \BodyMeasurement.date) private var all: [BodyMeasurement]
    @State private var adding = false
    @State private var part = Part.lean

    private enum Part: String, CaseIterable, Identifiable {
        case lean = "Beztłuszczowa", fat = "Tłuszczowa", percent = "Procent"
        var id: String { rawValue }
    }

    var body: some View {
        let start = range.start(from: .now) ?? .distantPast
        let every = BodyComposition.series(weights: samples(.weight), fat: samples(.bodyFat))
        let shown = every.filter { $0.date >= start }
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text("Skład ciała").font(.forgeTitle)
                Spacer()
                if all.contains(where: { $0.kind == .bodyFat }) { NavigationLink("Lista") { MeasurementListView(kind: .bodyFat) }.font(.subheadline).tint(Color.forgeAccentText) }
                Button { adding = true } label: { Image(systemName: "plus").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .tint(Color.forgeAccentText).accessibilityLabel("Dodaj pomiar tkanki tłuszczowej")
            }
            if let last = shown.last {
                HStack(alignment: .top) {
                    StatTile(label: "beztłuszczowa", value: mass(last.leanKg))
                    StatTile(label: "tłuszczowa", value: mass(last.fatKg))
                    StatTile(label: "tłuszcz", value: "\(NumberText.short(last.fatPercent))%")
                }
                Picker("Wykres", selection: $part) { ForEach(Part.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                TrendChart(samples: shown.map { Sample(date: $0.date, value: value($0)) }, smooth: true,
                           format: { "\(NumberText.short($0)) \(part == .percent ? "%" : settings.values.weightUnit.rawValue)" }, height: 170).id(part)
                if let first = shown.first, shown.count > 1 {
                    let lean = last.leanKg - first.leanKg, fat = last.fatKg - first.fatKg
                    Text("W tym okresie: beztłuszczowa \(change(lean)), tłuszczowa \(change(fat)).").font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                Text("Wagi domowe i fałdomierze mylą się o kilka procent. Patrz na trend, nie na pojedynczy wynik.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            } else {
                Text(message(hasFat: all.contains { $0.kind == .bodyFat }, hasComposition: !every.isEmpty)).font(.subheadline).foregroundStyle(Color.forgeSecondary)
            }
        }
        .forgeCard()
        .sheet(isPresented: $adding) { AddMeasurementView(kind: .bodyFat) }
    }

    private func samples(_ kind: MeasurementKind) -> [Sample] { all.filter { $0.kind == kind }.map { Sample(date: $0.date, value: $0.value) } }
    private func value(_ item: BodyComposition) -> Double {
        switch part {
        case .lean: settings.values.weightUnit.fromKg(item.leanKg)
        case .fat: settings.values.weightUnit.fromKg(item.fatKg)
        case .percent: item.fatPercent
        }
    }
    private func mass(_ kg: Double) -> String { "\(NumberText.short(settings.values.weightUnit.fromKg(kg))) \(settings.values.weightUnit.rawValue)" }
    private func change(_ kg: Double) -> String { "\(kg < 0 ? "−" : "+")\(mass(abs(kg)))" }
    private func message(hasFat: Bool, hasComposition: Bool) -> String {
        if hasComposition { return "Brak pomiarów z tego okresu." }
        if hasFat { return "Dodaj też masę ciała z tych samych dni, a zobaczysz podział na masę tłuszczową i beztłuszczową." }
        return "Dodaj wynik z wagi z pomiarem tłuszczu albo fałdomierza. Z samej masy ciała nie da się tego policzyć."
    }
}
