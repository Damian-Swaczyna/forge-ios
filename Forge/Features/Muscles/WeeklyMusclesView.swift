import SwiftUI
import ForgeCore

/// What the figure shows. All of them count sets with estimated shares, none measures a muscle.
private enum MapMode: String, CaseIterable, Identifiable {
    case week, fourWeeks, compare, recency
    var id: String { rawValue }
    var title: String {
        switch self {
        case .week: "Tydzień"
        case .fourWeeks: "4 tygodnie"
        case .compare: "Porównaj"
        case .recency: "Dni od pracy"
        }
    }
}

/// What a week or four weeks did for each muscle, two periods side by side, or the days since each muscle worked. One figure for all of it.
struct WeeklyMusclesView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AgentStore.self) private var agent
    @State private var mode = MapMode.week
    @State private var weekOffset = 0
    @State private var selected: MuscleGroup?
    @State private var showsModel = false
    /// The two periods to compare. Nil means this week and the one before.
    @State private var newer: ReviewPeriod?
    @State private var older: ReviewPeriod?

    private func week(_ back: Int) -> ReviewPeriod { .week(back, now: .now) }
    private func review(_ period: ReviewPeriod) -> MuscleReview {
        MuscleReview(period, sessions: store.sessions, now: .now, goals: settings.muscleGoals, weighting: settings.values.weighting)
    }
    private var period: ReviewPeriod {
        switch mode {
        case .week: week(-weekOffset)
        case .compare: newer ?? week(0)
        case .fourWeeks, .recency: .fourWeeks(now: .now)
        }
    }

    var body: some View {
        let period = period, review = review(period)
        let sessions = mode == .recency ? store.sessions : store.sessions(from: period.start, to: period.end)
        let days = TrainingAnalyst.daysSinceTrained(store.sessions, now: .now)
        let loads = mode == .recency ? MuscleAnalytics.loads(sessions, weighting: settings.values.weighting) : review.loads
        let highlights = mode == .recency ? settings.highlighter.byRecency(days) : settings.highlighter.byVolume(loads, goals: settings.muscleGoals, weeks: review.weeks)
        ScrollView {
            VStack(spacing: Space.l) {
                switch mode {
                case .week: weekPicker
                case .recency: header("Dni od ostatniej pracy", "licząc od dzisiaj")
                case .fourWeeks: header("Ostatnie 4 tygodnie", "obok poprzednich 4 tygodni")
                case .compare: comparePicker
                }

                MuscleStage(intensities: highlights, selected: selected, height: 420, onOpenModel: { showsModel = true }) { selected = $0 }
                // Below the figure, so that it stays in the same place in every mode.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) { ForEach(MapMode.allCases) { item in Chip(title: item.title, isOn: mode == item) { withAnimation(Motion.change) { mode = item } } } }
                }
                .scrollClipDisabled()
                if mode == .recency { recencyLegend } else { LevelLegend() }

                switch mode {
                case .week: reviewCards(review, before: self.review(week(1 - weekOffset).cut(to: period, now: .now)))
                case .fourWeeks: reviewCards(review, before: self.review(.fourWeeks(1, now: .now)))
                case .compare: compareCard(review)
                case .recency: recencyCard(days)
                }
                if mode != .recency {
                    Text("Serie bezpośrednie i pomocnicze są policzone z Twoich zapisów. Szacunek liczy serię pomocniczą za część serii (\(settings.values.weighting.secondary.formatted(.percent.precision(.fractionLength(0))))). Ocena porównuje go z Twoim celem. To interpretacja, a nie pomiar pracy mięśni.")
                        .font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Mapa mięśni")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { NavigationLink { MuscleSettingsView() } label: { Label("Ustawienia mapy", systemImage: "slider.horizontal.3") } }
        .fullScreenCover(isPresented: $showsModel) {
            MuscleModelView(title: "Mapa 3D", intensities: highlights, loads: loads, sessions: sessions, scopeTitle: scopeTitle)
        }
        .sheet(item: $selected) { MuscleDetailSheet(muscle: $0, scope: sessions, scopeTitle: scopeTitle) }
    }

    private var scopeTitle: String {
        switch mode {
        case .week: weekOffset == 0 ? "W tym tygodniu" : "W wybranym tygodniu"
        case .recency: "We wszystkich treningach"
        case .fourWeeks: "W ostatnich 4 tygodniach"
        case .compare: "W okresie: \((newer ?? week(0)).title.lowercased())"
        }
    }

    private var weekPicker: some View {
        HStack {
            Button { weekOffset -= 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .accessibilityLabel("Poprzedni tydzień")
            Spacer()
            VStack(spacing: 2) {
                Text(weekOffset == 0 ? "Ten tydzień" : weekOffset == -1 ? "Poprzedni tydzień" : "\(-weekOffset) tyg. temu").font(.headline)
                Text("\(period.start.formatted(.dateTime.day().month())) – \(period.end.addingTimeInterval(-1).formatted(.dateTime.day().month()))")
                    .font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            Spacer()
            Button { weekOffset += 1 } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                .disabled(weekOffset == 0)
                .opacity(weekOffset == 0 ? 0.3 : 1)
                .accessibilityLabel("Następny tydzień")
        }
        .tint(Color.forgeAccentText)
    }
    private func header(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.headline)
            Text(detail).font(.footnote).foregroundStyle(Color.forgeSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    // MARK: One period

    @ViewBuilder private func reviewCards(_ review: MuscleReview, before: MuscleReview) -> some View {
        if review.isEmpty {
            EmptyCard(icon: "figure.strengthtraining.traditional", title: review.isRunning ? "Jeszcze bez serii w tym tygodniu" : "Brak serii siłowych", message: review.gap ?? "")
        } else {
            let changes = MuscleChange.list(review, before: before)
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: mode == .week ? "Co ten tydzień dał mięśniom?" : "Co dały te 4 tygodnie?")
                HStack(alignment: .top) {
                    StatTile(label: "treningi", value: "\(review.workouts)")
                    StatTile(label: "serie robocze", value: "\(review.workingSets)")
                    StatTile(label: "partie z celem", value: "\(review.major(.well).count)/\(MuscleGroup.allCases.filter(\.isMajor).count)")
                }
                Text(review.reading).font(.subheadline).accessibilityIdentifier("weekReading")
                if let gap = review.gap { Label(gap, systemImage: "clock").font(.footnote).foregroundStyle(Color.forgeSecondary) }
                Text(changeText(changes, review)).font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .forgeCard()

            VStack(alignment: .leading, spacing: Space.l) {
                ForEach(MuscleReview.Level.allCases.reversed(), id: \.self) { level in
                    let rows = review.major(level)
                    if !rows.isEmpty {
                        VStack(alignment: .leading, spacing: Space.m) {
                            HStack(spacing: Space.s) {
                                LevelDot(level: level)
                                Text(review.title(level)).font(.headline)
                                Spacer()
                                Text("\(rows.count)").font(.forgeLabel).foregroundStyle(Color.forgeSecondary).accessibilityHidden(true)
                            }
                            .accessibilityAddTraits(.isHeader)
                            ForEach(rows) { row in MuscleReviewRow(row: row, change: changes?.first { $0.muscle == row.muscle }) { selected = row.muscle } }
                        }
                    }
                }
                let small = review.rows.filter { !$0.muscle.isMajor && $0.estimatedSets > 0 }.sorted { $0.estimatedSets > $1.estimatedSets }
                if !small.isEmpty {
                    DisclosureGroup("Mniejsze mięśnie (\(small.count))") {
                        VStack(spacing: Space.m) { ForEach(small) { row in MuscleReviewRow(row: row, change: changes?.first { $0.muscle == row.muscle }) { selected = row.muscle } } }.padding(.top, Space.m)
                    }
                    .font(.headline).tint(Color.forgeText)
                }
            }
            .forgeCard()
            if mode == .week, weekOffset == 0, let insight = agent.report?.first(.neglectedMuscles) {
                InsightRow(insight: insight, allowsAnswer: false).forgeCard()
            }
        }
    }

    private func changeText(_ changes: [MuscleChange]?, _ review: MuscleReview) -> String {
        guard let changes else { return "Brak treningów w poprzednim okresie, więc nie ma z czym porównać." }
        let when = mode == .fourWeeks ? "niż 4 tygodnie wcześniej" : review.isRunning ? "niż w tych samych dniach poprzedniego tygodnia" : "niż tydzień wcześniej"
        func names(_ direction: MuscleChange.Direction) -> String? {
            let found = changes.filter { $0.direction == direction && $0.muscle.isMajor }.prefix(3).map { "\($0.muscle.name.lowercased()) (\($0.change > 0 ? "+" : "−")\(NumberText.short(abs($0.change))))" }
            return found.isEmpty ? nil : found.joined(separator: ", ")
        }
        let parts = [names(.up).map { "Więcej \(when): \($0)." }, names(.down).map { "Mniej \(when): \($0)." }].compactMap { $0 }
        return parts.isEmpty ? "Praca dużych partii jest podobna jak w poprzednim okresie." : parts.joined(separator: " ") + (mode == .fourWeeks ? " Liczby to serie na tydzień." : "")
    }

    // MARK: Two periods

    private var comparePicker: some View {
        let choices = ReviewPeriod.choices(store.sessions, now: .now)
        return HStack(spacing: Space.s) {
            periodMenu("Okres", newer ?? week(0), choices) { newer = $0 }.accessibilityIdentifier("periodNew")
            Text("i").font(.footnote).foregroundStyle(Color.forgeSecondary)
            periodMenu("Porównaj z", older ?? week(1), choices) { older = $0 }.accessibilityIdentifier("periodOld")
        }
        .frame(minHeight: 44)
    }
    private func periodMenu(_ label: String, _ current: ReviewPeriod, _ choices: [ReviewPeriod], _ pick: @escaping (ReviewPeriod) -> Void) -> some View {
        Menu {
            ForEach(choices) { item in Button { withAnimation(Motion.change) { pick(item) } } label: { if item == current { Label(item.title, systemImage: "checkmark") } else { Text(item.title) } } }
        } label: {
            HStack(spacing: 4) { Text(current.title).lineLimit(1).minimumScaleFactor(0.7); Image(systemName: "chevron.up.chevron.down").font(.caption) }
                .font(.subheadline.weight(.semibold)).foregroundStyle(Color.forgeText).frame(maxWidth: .infinity, minHeight: 44).background(Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
        }
        .accessibilityLabel("\(label): \(current.title)")
    }

    @ViewBuilder private func compareCard(_ now: MuscleReview) -> some View {
        let whole = older ?? week(1), cut = whole.cut(to: now.period, now: .now), before = review(cut)
        if let list = MuscleChange.list(now, before: before) {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Serie na tydzień, szacunek")
                if cut != whole { Text("Tydzień trwa, więc obok są tylko te same dni (\(now.elapsedDays) z 7) wcześniejszego tygodnia.").font(.footnote).foregroundStyle(Color.forgeSecondary) }
                else if let gap = now.gap ?? before.gap { Text(gap).font(.footnote).foregroundStyle(Color.forgeSecondary) }
                HStack {
                    Text("Serie robocze razem").font(.subheadline)
                    Spacer()
                    Text("\(before.workingSets) → \(now.workingSets)").font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                ForEach(list) { item in
                    Button { selected = item.muscle } label: {
                        HStack {
                            Text(item.muscle.name).font(.subheadline)
                            Spacer()
                            Text("\(NumberText.short(item.before)) → \(NumberText.short(item.now))").font(.subheadline.weight(.semibold)).monospacedDigit()
                            ChangeMark(change: item)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(item.muscle.name): wcześniej \(NumberText.short(item.before)), teraz \(NumberText.short(item.now))")
                }
            }
            .forgeCard()
            .accessibilityIdentifier("comparison")
        } else {
            EmptyCard(icon: "chart.bar", title: "Za mało danych do porównania", message: "W jednym z tych okresów nie ma serii siłowych. Wybierz inny.")
        }
    }

    private var recencyLegend: some View {
        VStack(spacing: Space.s) {
            HStack(spacing: Space.m) {
                ForEach(MuscleHighlighter.recency, id: \.days) { step in
                    HStack(spacing: 4) {
                        Circle().fill(Color.forgeAccent.opacity(step.intensity)).frame(width: 10, height: 10)
                        Text(step.title)
                    }
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Text("Ciemny mięsień nie pracował od co najmniej 14 dni. To kalendarz, a nie pomiar regeneracji.").multilineTextAlignment(.center)
        }
        .font(.footnote).foregroundStyle(Color.forgeSecondary)
    }

    @ViewBuilder private func recencyCard(_ days: [MuscleGroup: Int]) -> some View {
        if days.isEmpty {
            EmptyCard(icon: "calendar", title: "Brak treningów", message: "Po pierwszym treningu zobaczysz, kiedy pracował każdy mięsień.")
        } else {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Ostatnia praca", detail: "dni temu")
                ForEach(MuscleGroup.allCases.sorted { (days[$0] ?? .max) > (days[$1] ?? .max) }) { muscle in
                    Button { selected = muscle } label: {
                        HStack {
                            Text(muscle.name).font(.subheadline)
                            Spacer()
                            Text(days[muscle].map { $0 == 0 ? "dzisiaj" : "\($0)" } ?? "nigdy").font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .forgeCard()
        }
    }
}

/// A dot in the strength that the muscle has on the figure.
private struct LevelDot: View {
    let level: MuscleReview.Level
    private var opacity: Double {
        switch level {
        case .well: 1
        case .part: 0.65
        case .little: 0.35
        case .none: 0
        }
    }
    var body: some View {
        Circle().fill(Color.forgeAccent.opacity(opacity)).frame(width: 10, height: 10).overlay(Circle().strokeBorder(Color.forgeSecondary.opacity(level == .none ? 1 : 0))).accessibilityHidden(true)
    }
}

/// What the brightness of a muscle means.
private struct LevelLegend: View {
    var body: some View {
        VStack(spacing: Space.s) {
            HStack(spacing: Space.m) {
                ForEach(MuscleReview.Level.allCases.reversed(), id: \.self) { level in HStack(spacing: 4) { LevelDot(level: level); Text(level.range) } }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Text("Jasność pokazuje szacowane serie względem celu. Dotknij mięśnia, aby zobaczyć szczegóły i zmienić cel.").multilineTextAlignment(.center)
        }
        .font(.footnote).foregroundStyle(Color.forgeSecondary)
    }
}

private struct ChangeMark: View {
    let change: MuscleChange
    var body: some View {
        Image(systemName: change.direction == .up ? "arrow.up" : change.direction == .down ? "arrow.down" : "equal").font(.caption.weight(.bold))
            .foregroundStyle(change.direction == .up ? Color.forgeAccentText : change.direction == .down ? Color.forgeWarning : Color.forgeSecondary).frame(width: 16)
            .accessibilityLabel(change.direction == .up ? "więcej niż wcześniej" : change.direction == .down ? "mniej niż wcześniej" : "podobnie jak wcześniej")
    }
}

private struct MuscleReviewRow: View {
    let row: MuscleReview.Row
    let change: MuscleChange?
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(row.muscle.name).font(.subheadline.weight(.medium))
                    Text(Plural.text(row.workouts, "raz", "razy", "razy")).font(.footnote).foregroundStyle(Color.forgeSecondary)
                    Spacer()
                    Text("\(NumberText.short(row.estimatedSets)) / \(NumberText.short(row.goal))").font(.subheadline.weight(.semibold)).monospacedDigit()
                    if let change { ChangeMark(change: change) }
                }
                ProgressBar(value: row.share)
                Text(details).font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(row.muscle.name), \(Plural.text(row.workouts, "raz", "razy", "razy")), szacunek \(NumberText.short(row.estimatedSets)) z celu \(NumberText.short(row.goal)) serii, \(details)")
        .accessibilityHint("Pokazuje szczegóły mięśnia")
    }
    private var details: String {
        let since = row.daysSince.map { $0 == 0 ? "ostatnio dzisiaj" : $0 == 1 ? "ostatnio wczoraj" : "ostatnio \($0) dni temu" } ?? "nigdy bezpośrednio"
        return ["bezpośrednio \(row.directSets)", "pomocniczo \(row.indirectSets)", row.rpe.map { "RPE \(NumberText.short($0))" }, since].compactMap { $0 }.joined(separator: " · ")
    }
}

struct MuscleSettingsView: View {
    @Environment(AppSettings.self) private var settings
    var body: some View {
        ForgeForm {
            Section {
                slider("Mięśnie główne", \.primaryIntensity, 0.5...1)
                slider("Mięśnie pomocnicze", \.secondaryIntensity, 0.15...0.8)
            } header: { Text("Siła podświetlenia") }
            Section {
                slider("Mięśnie główne", \.weighting.primary, 0.5...1)
                slider("Mięśnie pomocnicze", \.weighting.secondary, 0...1)
            } header: { Text("Udział w serii") } footer: {
                Text("Przy 50% cztery serie wyciskania liczą się dla tricepsa jak dwie.")
            }
            Section {
                Stepper("Cel: \(NumberText.short(settings.values.weeklySetTarget)) serii", value: settings.binding(\.weeklySetTarget), in: 4...25)
            } header: { Text("Cel tygodniowy na mięsień") } footer: {
                Text("Mięsień świeci w pełni, gdy tygodniowa liczba serii osiągnie cel. Inny cel dla jednego mięśnia ustawisz po dotknięciu go na mapie.")
            }
            MuscleStage(intensities: settings.highlighter.byRole(ExerciseCatalog.definition("machine-chest-press")?.muscles ?? []), height: 260)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
        .forgeScreen()
        .navigationTitle("Ustawienia mapy")
    }

    private func slider(_ title: String, _ path: WritableKeyPath<AppSettings.Values, Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title)
                Spacer()
                Text(settings.values[keyPath: path].formatted(.percent.precision(.fractionLength(0)))).foregroundStyle(Color.forgeSecondary)
            }
            Slider(value: settings.binding(path), in: range, step: 0.05) { Text(title) }
        }
    }
}
