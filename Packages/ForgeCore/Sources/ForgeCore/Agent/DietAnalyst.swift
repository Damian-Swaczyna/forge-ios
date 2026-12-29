import Foundation

/// Rules about food. One day proves nothing, and a day that wasn't logged is unknown, not empty.
public enum DietAnalyst {
    static let module = AgentModule.diet
    static let window = 14, neededDays = 7

    /// Enough logged to stand for the day: two meals and most of the usual energy, with every food's calories known. Today isn't over yet.
    public static func isFull(_ day: AgentSnapshot.FoodDay, target: Macros, now: Date, calendar: Calendar) -> Bool {
        !calendar.isDate(day.date, inSameDayAs: now) && day.meals.count { $0.kcal > 0 } >= 2 && !day.unknown.contains(.kcal)
            && day.total.kcal >= (target.kcal > 0 ? target.kcal * 0.6 : 1200)
    }

    struct Period {
        var logged: [AgentSnapshot.FoodDay], full: [AgentSnapshot.FoodDay]
        var kcal: Double? { AgentMath.average(full.map(\.total.kcal)) }
        /// Days where some food has no protein value would pull the average down.
        var proteinDays: [AgentSnapshot.FoodDay] { full.filter { !$0.unknown.contains(.protein) } }
        var protein: Double? { AgentMath.average(proteinDays.map(\.total.protein)) }
    }
    static func period(_ s: AgentSnapshot, from start: Int, to end: Int) -> Period {
        let logged = s.food.filter { $0.date >= s.day(start) && $0.date < s.day(end) && $0.total.kcal > 0 }
        return Period(logged: logged, full: logged.filter { isFull($0, target: s.target, now: s.now, calendar: s.calendar) })
    }

    public static func insights(_ s: AgentSnapshot) -> [Insight] {
        let now = period(s, from: window, to: 0), old = period(s, from: 2 * window, to: window)
        return [regularity(now, old), now.full.count < neededDays ? unclear(now) : average(now, old, s), now.full.count < neededDays ? nil : share(now, s)].compactMap { $0 }
    }

    private static func unclear(_ p: Period) -> Insight {
        Insight(id: "dietUnclear", module: module, kind: .dietUnclear, title: "Za mało pełnych dni, żeby ocenić dietę",
                reason: "Pełne dni w ostatnich 2 tygodniach: \(p.full.count) z \(neededDays) potrzebnych.",
                evidence: [Evidence("Pełne dni", Double(p.full.count), "", period: "ostatnie 14 dni", samples: p.logged.count, nature: .calculated, inputs: [.forge])],
                confidence: .low, dataCompleteness: Double(p.full.count) / Double(neededDays),
                missing: ["jeszcze \(Plural.text(neededDays - p.full.count, "pełny dzień", "pełne dni", "pełnych dni")) z co najmniej 2 posiłkami"], limitations: ["Dzień bez zapisów jest nieznany, a nie pusty."])
    }

    private static func regularity(_ p: Period, _ old: Period) -> Insight? {
        guard !p.logged.isEmpty || !old.logged.isEmpty else { return nil }
        let days = p.logged.count
        return Insight(id: "dietRegularity", module: module, kind: .dietRegularity, title: days >= 10 ? "Zapisujesz jedzenie regularnie" : "Jedzenie zapisujesz nieregularnie",
                       reason: "Dni z zapisem: \(days) z 14. Wcześniej: \(old.logged.count) z 14.",
                       evidence: [Evidence("Dni z zapisem", Double(days), "z 14", period: "ostatnie 14 dni", samples: days, nature: .calculated, inputs: [.forge]),
                                  Evidence("Dni z zapisem", Double(old.logged.count), "z 14", period: "wcześniejsze 14 dni", samples: old.logged.count, nature: .calculated, inputs: [.forge])],
                       confidence: .high, dataCompleteness: Double(days) / Double(window), suggestion: days >= 10 ? nil : "Zapisuj choć dwa największe posiłki. Użyj kopiowania dnia lub posiłku.")
    }

    private static func average(_ p: Period, _ old: Period, _ s: AgentSnapshot) -> Insight? {
        guard let kcal = p.kcal else { return nil }
        let period = "\(Plural.text(p.full.count, "pełny dzień", "pełne dni", "pełnych dni")) z ostatnich 14"
        var evidence = [Evidence("Średnie kalorie", kcal, "kcal", period: period, samples: p.full.count, nature: .calculated, inputs: [.forge, .manual])]
        var missing: [String] = [], problems: [String] = [], suggestion: String?
        if s.target.kcal > 0 {
            evidence.append(Evidence("Cel kalorii", s.target.kcal, "kcal", period: "dziennie", samples: 1, nature: .measured, inputs: [.manual]))
            let off = kcal / s.target.kcal - 1
            if abs(off) > 0.1 {
                problems.append("kalorie są o \(AgentMath.percent(abs(off))) \(off > 0 ? "powyżej" : "poniżej") celu")
                suggestion = off > 0 ? "Zmniejsz porcje najbardziej kalorycznych produktów albo popraw cel w profilu." : "Dołóż posiłek albo większe porcje, albo popraw cel w profilu."
            }
        } else { missing.append("cel kalorii w profilu") }
        if let protein = p.protein, p.proteinDays.count >= 5 {
            evidence.append(Evidence("Średnie białko", protein, "g", period: period, samples: p.proteinDays.count, nature: .calculated, inputs: [.forge, .manual]))
            if s.target.protein > 0 {
                evidence.append(Evidence("Cel białka", s.target.protein, "g", period: "dziennie", samples: 1, nature: .measured, inputs: [.manual]))
                if protein < s.target.protein * 0.9 {
                    problems.insert("białka jest średnio \(Int(protein.rounded())) g z \(Int(s.target.protein)) g", at: 0)
                    suggestion = "Dodaj około \(Int(((s.target.protein - protein) / 5).rounded() * 5)) g białka dziennie, na przykład do posiłku, w którym jest go najmniej."
                }
            } else { missing.append("cel białka w profilu") }
        } else { missing.append("białko w części produktów") }
        if old.full.count >= neededDays, let before = old.kcal {
            evidence.append(Evidence("Średnie kalorie wcześniej", before, "kcal", period: "wcześniejsze 14 dni", samples: old.full.count, nature: .calculated, inputs: [.forge, .manual]))
        }
        return Insight(id: "dietAverage", module: module, kind: .dietAverage, title: problems.isEmpty ? "Jesz blisko swoich celów" : "Dieta odbiega od celu",
                       reason: problems.isEmpty ? "Średnio \(Int(kcal.rounded())) kcal\(p.protein.map { " i \(Int($0.rounded())) g białka" } ?? "") w pełnych dniach." : "Średnio " + problems.joined(separator: ", a ") + ".",
                       evidence: evidence, confidence: p.full.count >= 11 ? .high : .medium, dataCompleteness: Double(p.full.count) / Double(window), missing: missing,
                       limitations: ["Wartości produktów i porcje są przybliżone. Liczą się tylko pełne dni."], priority: problems.isEmpty ? nil : .goal, suggestion: suggestion)
    }

    /// How protein is spread. The daily sum matters more, so this stays a hint.
    private static func share(_ p: Period, _ s: AgentSnapshot) -> Insight? {
        guard p.proteinDays.count >= neededDays, let meals = AgentMath.average(p.proteinDays.map { Double($0.meals.count { $0.protein >= 20 }) }), meals < 2.5 else { return nil }
        return Insight(id: "proteinShare", module: module, kind: .proteinShare, title: "Białko skupia się w niewielu posiłkach",
                       reason: "Średnio \(NumberText.short(meals)) posiłku dziennie ma co najmniej 20 g białka.",
                       evidence: [Evidence("Posiłki z co najmniej 20 g białka", meals, "dziennie", period: "ostatnie 14 dni", samples: p.proteinDays.count, nature: .calculated, inputs: [.forge, .manual])],
                       confidence: .low, limitations: ["Najważniejsza jest suma białka z całego dnia."], suggestion: "Rozłóż białko na 3–4 posiłki.")
    }
}
