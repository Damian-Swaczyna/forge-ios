import Foundation

/// Rules about load, time and indicators. Readiness itself can't be measured by FORGE, so there is no recovery percentage.
public enum RecoveryAnalyst {
    static let module = AgentModule.recovery
    static let note = "FORGE widzi obciążenie, czas i wskaźniki. Prawdziwej gotowości organizmu nie da się z nich wyliczyć."

    public static func insights(_ s: AgentSnapshot) -> [Insight] {
        let known = [spike(s), sleep(s), heart(s)].compactMap { $0 }
        return known.contains { $0.kind != .loadSpike } ? known : known + [unclear(s)]
    }

    private static func unclear(_ s: AgentSnapshot) -> Insight {
        let nights = s.sleep.count { $0.date >= s.day(6) }
        return Insight(id: "recoveryUnclear", module: module, kind: .recoveryUnclear, title: "Brakuje danych o śnie i tętnie",
                       reason: "Regenerację można opisać tylko obciążeniem i dniami przerwy.",
                       evidence: [Evidence("Noce z danymi", Double(nights), "z 7", period: "ostatnie 7 dni", samples: nights, nature: .calculated, inputs: [.appleHealth])],
                       confidence: .low, dataCompleteness: Double(nights) / 7, missing: ["sen z co najmniej 4 nocy", "tętno spoczynkowe z 3 tygodni (oba z Apple Zdrowia)"], limitations: [note])
    }

    private static func sleep(_ s: AgentSnapshot) -> Insight? {
        let nights = s.sleep.filter { $0.date >= s.day(6) && $0.date <= s.now }
        guard nights.count >= 4, let average = AgentMath.average(nights.map(\.value)) else { return nil }
        let isShort = average < 7
        return Insight(id: "sleepAverage", module: module, kind: .sleepAverage, title: isShort ? "Śpisz krócej niż 7 godzin" : "Śpisz co najmniej 7 godzin", reason: "Średnio \(Coach.hoursText(average)) z \(Plural.text(nights.count, "nocy", "nocy", "nocy")).",
                       evidence: [Evidence("Średni sen", average, "h", period: "ostatnie 7 dni", samples: nights.count, nature: .estimated, inputs: Set(nights.map(\.source)))],
                       confidence: nights.count >= 6 ? .high : .medium, dataCompleteness: Double(nights.count) / 7, limitations: ["Zegarek szacuje sen z ruchu i tętna."],
                       suggestion: isShort ? "Połóż się pół godziny wcześniej przez najbliższy tydzień." : nil)
    }

    private static func heart(_ s: AgentSnapshot) -> Insight? {
        let recent = s.restingHeartRate.filter { $0.date >= s.day(6) && $0.date <= s.now }, base = s.restingHeartRate.filter { $0.date >= s.day(34) && $0.date < s.day(6) }
        guard recent.count >= 4, base.count >= 14, let now = AgentMath.average(recent.map(\.value)), let usual = AgentMath.median(base.map(\.value)) else { return nil }
        let isHigher = now - usual >= 5
        return Insight(id: "restingHeartRate", module: module, kind: .restingHeartRate, title: isHigher ? "Tętno spoczynkowe jest wyższe niż zwykle" : "Tętno spoczynkowe jest takie jak zwykle",
                       reason: "Ostatnie 7 dni: \(Int(now.rounded())), zwykle: \(Int(usual.rounded())) ud./min.",
                       evidence: [Evidence("Tętno spoczynkowe", now, "ud./min", period: "ostatnie 7 dni", samples: recent.count, nature: .calculated, inputs: Set(recent.map(\.source))),
                                  Evidence("Zwykłe tętno spoczynkowe", usual, "ud./min", period: "wcześniejsze 4 tygodnie", samples: base.count, nature: .calculated, inputs: Set(base.map(\.source)))],
                       confidence: .low, dataCompleteness: Double(recent.count) / 7, limitations: ["Tętno podnoszą też stres, upał, alkohol i infekcja. To nie jest diagnoza.", note],
                       suggestion: isHigher ? "Jeśli czujesz się gorzej, zrób lżejszy trening." : nil)
    }

    private static func spike(_ s: AgentSnapshot) -> Insight? {
        func sets(_ sessions: [SessionRecord]) -> Double { Double(sessions.map { StrengthAnalytics.totals($0).sets }.reduce(0, +)) }
        let now = sets(s.sessions(from: s.day(6), to: .distantFuture))
        let weeks = (1...4).map { s.sessions(from: s.day(7 * $0 + 6), to: s.day(7 * $0 - 1)) }
        guard weeks.allSatisfy({ !$0.isEmpty }), let usual = AgentMath.average(weeks.map(sets)), usual > 0, now >= usual * 1.5, now - usual >= 12 else { return nil }
        return Insight(id: "loadSpike", module: module, kind: .loadSpike, title: "Ten tydzień jest dużo cięższy niż zwykle", reason: "Serie z 7 dni: \(Int(now)), zwykle \(NumberText.short(usual, decimals: 0)).",
                       evidence: [Evidence("Serie robocze", now, "", period: "ostatnie 7 dni", samples: s.sessions(from: s.day(6), to: .distantFuture).count, nature: .calculated, inputs: [.forge]),
                                  Evidence("Średnia tygodnia", usual, "", period: "4 wcześniejsze tygodnie", samples: 4, nature: .calculated, inputs: [.forge])],
                       confidence: .medium, limitations: [note], priority: .safety, suggestion: "Następny trening zrób z mniejszą liczbą serii.")
    }
}
