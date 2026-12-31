import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import ForgeCore

extension UTType {
    static let forgeCrew = UTType(exportedAs: "app.forge.fitness.crew")
}

@MainActor
extension AppSettings {
    /// Takes a friend's file. The answer is for the user.
    func addCrew(file url: URL) -> String {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        do {
            // A wrong file can be huge, so only a little more than allowed is read.
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            return addCrew(try CrewWeek(file: handle.read(upToCount: CrewWeek.sizeLimit + 1) ?? Data()))
        } catch let error as CrewWeek.Failure { return error.text } catch { return "Nie udało się otworzyć pliku. \(error.localizedDescription)" }
    }
    func addCrew(_ week: CrewWeek) -> String {
        guard week.person != values.crewID else { return "To Twój własny plik. Wyślij go znajomym, a tu dodaj pliki od nich." }
        let isKnown = values.crew.contains { $0.person == week.person }
        if !isKnown, values.crew.count >= CrewWeek.crewLimit { return "W ekipie mieści się \(CrewWeek.crewLimit) osób. Usuń kogoś, żeby dodać nową osobę." }
        var isNew = false
        update { isNew = Crew.add(week, to: &$0.crew) }
        return isNew ? "\(week.name): tydzień dodany." : "\(week.name): masz już ten albo nowszy tydzień."
    }
    /// This user's own week. Nil until they chose a name.
    func ownCrewWeek(_ sessions: [SessionRecord], goal: Int, now: Date = .now) -> CrewWeek? {
        guard let id = values.crewID, !values.crewName.isEmpty else { return nil }
        return CrewWeek(person: id, name: values.crewName, sessions: sessions, goal: goal, weeklyTarget: values.weeklySetTarget, weighting: values.weighting, now: now)
    }
}

/// The way to the crew, among the pages about training.
struct CrewCard: View {
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutStore.self) private var store
    @Query private var profiles: [UserProfile]
    var body: some View {
        ProgressLinkCard(icon: "person.3.fill", title: "Ekipa", detail: detail) { CrewView() }.accessibilityIdentifier("crew")
    }
    private var detail: String {
        guard let own = settings.ownCrewWeek(store.sessions, goal: profiles.first?.weeklyWorkoutGoal ?? 3), !settings.values.crew.isEmpty else { return "Mapa mięśni i liga planu ze znajomymi" }
        let table = Crew.table([own] + settings.values.crew, week: own.week)
        return "\(Plural.text(own.points, "punkt", "punkty", "punktów")), miejsce \((table.firstIndex(of: own) ?? 0) + 1) z \(table.count)"
    }
}

/// Friends' weeks from files they sent. There are no accounts and no server.
struct CrewView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutStore.self) private var store
    @Query private var profiles: [UserProfile]
    @State private var file: URL?
    @State private var isImporting = false
    @State private var asksForName = false
    @State private var name = ""
    @State private var message: String?

    var body: some View {
        let own = settings.ownCrewWeek(store.sessions, goal: profiles.first?.weeklyWorkoutGoal ?? 3)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                if let own { crew(own) } else {
                    EmptyCard(icon: "person.3", title: "Trenujcie razem", message: "Wyślij znajomym mały plik ze swoim tygodniem i dodaj pliki od nich. Zobaczycie wspólną mapę mięśni i to, kto trzyma się swojego planu.")
                    Button("Wybierz imię dla ekipy") { ask("") }.buttonStyle(.forgePrimary).accessibilityIdentifier("crewName")
                }
                Text("Plik zawiera imię, które wpiszesz, liczbę treningów, cel tygodnia i trzy poziomy jasności mięśni. Nie ma w nim ciężarów, masy ciała, diety ani danych z Apple Zdrowia.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Ekipa")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if own != nil { Button("Zmień imię", systemImage: "pencil") { ask(settings.values.crewName) } } }
        .task(id: own) { file = own.flatMap(Self.write) }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.forgeCrew, .data]) { result in
            switch result {
            case .success(let url): message = settings.addCrew(file: url)
            case .failure(let error): message = "Nie udało się otworzyć pliku. \(error.localizedDescription)"
            }
        }
        .alert("Imię dla ekipy", isPresented: $asksForName) {
            TextField("Imię albo pseudonim", text: $name)
            Button("Zapisz") {
                let clean = CrewWeek.clean(name)
                if !clean.isEmpty { settings.update { ($0.crewName, $0.crewID) = (clean, $0.crewID ?? UUID()) } }
            }
            Button("Anuluj", role: .cancel) {}
        } message: { Text("Zobaczą je osoby, którym wyślesz plik.") }
        .alert("Ekipa", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} } message: { Text(message ?? "") }
    }

    private func ask(_ old: String) {
        name = old
        asksForName = true
    }

    @ViewBuilder private func crew(_ own: CrewWeek) -> some View {
        let all = [own] + settings.values.crew, table = Crew.table(all, week: own.week), older = settings.values.crew.filter { $0.week != own.week }
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Mapa ekipy", detail: "ten tydzień")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: Space.s)], spacing: Space.m) {
                ForEach(table) { person in
                    VStack(spacing: Space.xs) {
                        HStack(spacing: 0) { ForEach(BodySide.allCases) { MuscleFigure(side: $0, intensities: person.load) } }
                            .frame(height: 104).frame(maxWidth: .infinity).padding(.vertical, Space.s).background(StageBackground())
                        Text(title(person, own)).font(.footnote.weight(.medium)).lineLimit(1)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(title(person, own)), partie: \(person.trained.map(\.name).sorted().joined(separator: ", "))")
                }
            }
            let skipped = Crew.skippedByAll(table)
            if !skipped.isEmpty { Text("Wszyscy pomijacie: \(skipped.map { $0.name.lowercased() }.joined(separator: ", "))").font(.subheadline.weight(.semibold)).foregroundStyle(Color.forgeAccentText) }
        }
        .forgeCard()
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Liga planu", detail: "ten tydzień")
            ForEach(Array(table.enumerated()), id: \.element.id) { place, person in
                row("\(place + 1). \(title(person, own))", "plan \(person.done) z \(person.goal), równowaga \(Int((person.balance * 100).rounded()))%", "\(person.points) pkt", person, own)
            }
            ForEach(older) { person in row(person.name, "czeka na plik z tego tygodnia", "–", person, own) }
            Text("50 punktów za własny plan i 50 za równomierne trenowanie partii. Ciężar i dodatkowe serie nic nie dają, więc każdy może mieć 100.").font(.footnote).foregroundStyle(Color.forgeSecondary)
        }
        .forgeCard()
        if let file { ShareLink(item: file) { Label("Wyślij swój tydzień", systemImage: "square.and.arrow.up") }.buttonStyle(.forgePrimary).accessibilityIdentifier("sendWeek") }
        Button { isImporting = true } label: { Label("Dodaj plik od znajomego", systemImage: "person.badge.plus") }.buttonStyle(.forgeSecondary).accessibilityIdentifier("addCrewFile")
    }
    private func title(_ person: CrewWeek, _ own: CrewWeek) -> String { person.id == own.id ? "Ty" : person.name }

    private func row(_ name: String, _ detail: String, _ points: String, _ person: CrewWeek, _ own: CrewWeek) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.subheadline.weight(.medium))
                Text(detail).font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            Spacer()
            Text(points).font(.headline)
            if person.id != own.id {
                Menu { Button("Usuń z ekipy", systemImage: "trash", role: .destructive) { settings.update { $0.crew.removeAll { $0.id == person.id } } } } label: {
                    Image(systemName: "ellipsis").foregroundStyle(Color.forgeSecondary).frame(width: 36, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Opcje: \(person.name)")
            }
        }
        .monospacedDigit()
        .accessibilityIdentifier("leagueRow")
    }

    /// The name of the file tells the friend what it is.
    static func write(_ week: CrewWeek) -> URL? {
        let safe = week.name.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
        guard let url = try? ExportFolder.file("FORGE ekipa \(safe.isEmpty ? "tydzień" : safe) \(week.week).forgeekipa"), let data = try? week.data(), (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        return url
    }
}
