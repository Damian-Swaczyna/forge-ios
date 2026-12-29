import Foundation

/// Rules about the body. Only averages of several measurements are compared: a single one mostly shows water and food.
public enum BodyAnalyst {
    static let module = AgentModule.body
    static let waterNote = "Woda i glikogen potrafią zmienić masę o 1–2 kg w kilka dni."
    static let leanNote = "Masa bez tłuszczu to nie to samo co mięśnie."

    static func weightChange(_ s: AgentSnapshot) -> AgentMath.Comparison? { AgentMath.compare(s.weight, days: 14, minimum: 3, in: s) }
    static func waistChange(_ s: AgentSnapshot) -> AgentMath.Comparison? { slow(s.waist, s) }
    /// Tape measurements are rare, so the periods are longer.
    private static func slow(_ samples: [TracedSample], _ s: AgentSnapshot) -> AgentMath.Comparison? {
        AgentMath.compare(samples, days: 28, minimum: 3, in: s) ?? AgentMath.compare(samples, days: 42, minimum: 3, in: s)
    }

    public static func insights(_ s: AgentSnapshot) -> [Insight] {
        var out = [weight(s), tape("Talia", id: "waistTrend", kind: .waistTrend, s.waist, s), fat(s)].compactMap { $0 }
        out += s.circumferences.compactMap { tape($0.name, id: "circumference.\($0.name)", kind: .circumferenceTrend, $0.samples, s) }
        out += [relativeStrength(s), recomposition(s)].compactMap { $0 }
        return out
    }

    /// Expected change per week as a share of body weight.
    static func band(_ goal: FitnessGoal) -> ClosedRange<Double> {
        switch goal {
        case .muscleGain: 0.001...0.005
        case .fatLoss: -0.01 ... -0.003
        case .recomposition: -0.005...0.0025
        case .maintenance: -0.0025...0.0025
        }
    }

    static func weight(_ s: AgentSnapshot) -> Insight? {
        guard let c = weightChange(s) else { return nil }
        let unit = s.weightUnit.rawValue, share = c.perWeek / c.before
        let direction = abs(share) < 0.001 ? "jest stała" : share > 0 ? "rośnie" : "spada"
        let fits = band(s.goal).contains(share)
        let suggestion: String? = fits ? nil : share > band(s.goal).upperBound ? "Jeśli tak będzie przez kolejne 2 tygodnie, zmniejsz kalorie o 100–200 dziennie." : "Jeśli tak będzie przez kolejne 2 tygodnie, dodaj 100–200 kcal dziennie."
        return Insight(id: "weightTrend", module: module, kind: .weightTrend, title: "Masa ciała \(direction)\(fits ? ", zgodnie z celem" : "")",
                       reason: "Średnia z 14 dni: \(NumberText.short(s.weightUnit.fromKg(c.before))) → \(NumberText.short(s.weightUnit.fromKg(c.after))) \(unit), czyli \(AgentMath.signed(s.weightUnit.fromKg(c.perWeek), decimals: 2)) \(unit) na tydzień. Cel: \(s.goal.title.lowercased()).",
                       evidence: evidence("Średnia masa", c, unit, s.weightUnit.fromKg), confidence: min(c.countAfter, c.countBefore) >= 6 ? .high : .medium,
                       dataCompleteness: min(1, Double(min(c.countAfter, c.countBefore)) / 7), limitations: [waterNote], priority: fits ? nil : .goal, suggestion: suggestion)
    }

    private static func evidence(_ name: String, _ c: AgentMath.Comparison, _ unit: String, _ shown: (Double) -> Double = { $0 }) -> [Evidence] {
        [Evidence(name, shown(c.before), unit, period: "wcześniejsze \(c.days) dni", samples: c.countBefore, nature: .calculated, inputs: c.inputs),
         Evidence(name, shown(c.after), unit, period: "ostatnie \(c.days) dni", samples: c.countAfter, nature: .calculated, inputs: c.inputs)]
    }

    private static func tape(_ name: String, id: String, kind: Insight.Kind, _ samples: [TracedSample], _ s: AgentSnapshot) -> Insight? {
        guard let c = slow(samples, s) else { return nil }
        let text = abs(c.change) < 0.5 ? "bez zmian" : c.change > 0 ? "obwód rośnie" : "obwód spada"
        return Insight(id: id, module: module, kind: kind, title: "\(name): \(text)", reason: "Średnio \(NumberText.short(c.before)) → \(NumberText.short(c.after)) cm.",
                       evidence: evidence(name, c, "cm"), confidence: .medium, limitations: ["Pomiar taśmą ma błąd około 1 cm."])
    }

    /// Only measured values. FORGE never estimates body fat, least of all from photos.
    private static func fat(_ s: AgentSnapshot) -> Insight? {
        guard let c = slow(s.bodyFat, s) else { return nil }
        return Insight(id: "bodyFatTrend", module: module, kind: .bodyFatTrend, title: "Zmierzona tkanka tłuszczowa: \(abs(c.change) < 0.5 ? "bez zmian" : c.change > 0 ? "więcej" : "mniej")",
                       reason: "Średnio \(NumberText.short(c.before)) → \(NumberText.short(c.after))%.", evidence: evidence("Tkanka tłuszczowa", c, "%"),
                       confidence: .low, limitations: ["Domowe wagi mylą się o kilka punktów procentowych. Porównuj tylko wyniki z tego samego urządzenia.", leanNote])
    }

    /// The best current estimate divided by the body weight.
    private static func relativeStrength(_ s: AgentSnapshot) -> Insight? {
        guard let body = AgentMath.average(s.weight.filter { $0.date >= s.day(13) }.map(\.value)), body > 0,
              let best = TrainingAnalyst.trends(s).filter({ $0.metric == .estimatedOneRepMax && $0.after != nil && ExerciseCatalog.definition($0.exerciseID)?.equipment == .barbell }).max(by: { $0.after! < $1.after! }), let value = best.after else { return nil }
        let sources = Set(s.weight.filter { $0.date >= s.day(13) }.map(\.source))
        return Insight(id: "relativeStrength", module: module, kind: .relativeStrength, title: "Siła względna: \(best.fullName)", reason: "Szacowany 1RM to \(NumberText.short(value / body, decimals: 2)) masy ciała.",
                       evidence: [Evidence("Szacowany 1RM / masa ciała", value / body, "×", period: "ostatnie treningi", samples: 3, nature: .estimated, inputs: sources.union([.forge]))],
                       confidence: .medium, limitations: ["1RM jest szacowany ze wzoru, a nie zmierzony."])
    }

    /// Weight, waist, strength, training and food together. None of them can show it alone.
    static func recomposition(_ s: AgentSnapshot) -> Insight? {
        let trends = TrainingAnalyst.trends(s).filter { $0.status != .unclear }
        let weight = weightChange(s), waist = waistChange(s)
        var missing: [String] = []
        if weight == nil { missing.append("co najmniej 3 pomiary masy w każdym z 2 ostatnich okresów po 14 dni") }
        if waist == nil { missing.append("co najmniej 3 pomiary talii w każdym z 2 okresów po 4–6 tygodni") }
        if trends.count < 2 { missing.append("2 ćwiczenia z co najmniej \(StrengthTrend.minimumSessions) porównywalnymi treningami") }
        let food = DietAnalyst.period(s, from: DietAnalyst.window, to: 0)
        let completeness = Double([weight != nil, waist != nil, trends.count >= 2, food.full.count >= DietAnalyst.neededDays].count { $0 }) / 4
        guard let weight, let waist, trends.count >= 2 else {
            guard s.goal == .recomposition || weight != nil || waist != nil else { return nil }
            let known = 3 - missing.count
            return Insight(id: "bodyUnclear", module: module, kind: .bodyUnclear, title: "Za mało danych, żeby ocenić rekompozycję", reason: "Mam \(known) z 3 potrzebnych trendów: masy, talii i siły.",
                           evidence: [Evidence("Dostępne trendy", Double(known), "z 3", period: "ostatnie tygodnie", samples: known, nature: .calculated, inputs: Set([.forge] + (weight?.inputs ?? []) + (waist?.inputs ?? [])))],
                           confidence: .low, dataCompleteness: completeness, missing: missing, limitations: ["Zdjęcia nie służą do liczenia tkanki tłuszczowej."])
        }
        let growing = trends.count { $0.status == .growing }, falling = trends.count { $0.status == .falling }
        let waistDown = waist.change <= -0.5, waistUp = waist.change >= 0.5
        let title: String, suggestion: String?
        switch (waistDown, waistUp) {
        case (true, _) where growing >= falling && growing > 0: (title, suggestion) = ("Kierunek zgodny z rekompozycją", "Nie zmieniaj planu. Sprawdź znowu za 4 tygodnie.")
        case (true, _) where falling > growing: (title, suggestion) = ("Talia maleje, ale siła też", "Zmniejsz deficyt kalorii i pilnuj białka.")
        case (_, true) where weight.change > 0: (title, suggestion) = ("Rosną masa i talia", "Jeśli celem nie jest budowa masy, zmniejsz kalorie o 100–200 dziennie.")
        default: (title, suggestion) = ("Bez wyraźnego kierunku", nil)
        }
        var evidence = self.evidence("Średnia masa", weight, s.weightUnit.rawValue, s.weightUnit.fromKg) + self.evidence("Talia", waist, "cm")
        evidence.append(Evidence("Ćwiczenia z rosnącym wynikiem", Double(growing), "z \(trends.count)", period: "ostatnie treningi", samples: trends.count, nature: .estimated, inputs: trends.reduce(into: []) { $0.formUnion($1.inputs) }))
        if food.full.count < DietAnalyst.neededDays { missing.append("7 pełnych dni diety z ostatnich 14") } else if let protein = food.protein {
            evidence.append(Evidence("Średnie białko", protein, "g", period: "ostatnie 14 dni", samples: food.proteinDays.count, nature: .calculated, inputs: [.forge, .manual]))
        }
        return Insight(id: "recomposition", module: module, kind: .recomposition, title: title,
                       reason: "Talia \(AgentMath.signed(waist.change)) cm, masa \(AgentMath.signed(s.weightUnit.fromKg(weight.change))) \(s.weightUnit.rawValue). Siła rośnie w \(growing) z \(trends.count) ocenionych ćwiczeń, a spada w \(falling).",
                       evidence: evidence, confidence: missing.isEmpty ? .medium : .low, dataCompleteness: completeness, missing: missing,
                       limitations: ["To kierunek, a nie pomiar mięśni ani tłuszczu.", leanNote, waterNote], priority: s.goal == .recomposition ? .goal : nil, suggestion: suggestion)
    }
}
