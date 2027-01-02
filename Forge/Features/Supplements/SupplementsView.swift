import SwiftUI
import SwiftData
import ForgeCore

struct SupplementTick: View {
    let supplement: Supplement
    @Environment(\.modelContext) private var context
    @Environment(\.notifications) private var notifications
    var body: some View {
        let isTaken = supplement.log(on: .now) != nil
        Button {
            guard let notifications else { return }
            withAnimation(Motion.change) { SupplementStore(context: context, notifications: notifications).toggle(supplement) }
        } label: {
            HStack(spacing: Space.m) {
                Image(systemName: isTaken ? "checkmark.circle.fill" : "circle").font(.title2)
                    .foregroundStyle(isTaken ? Color.forgeAccentText : Color.forgeSecondary).contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 1) {
                    Text(supplement.name).font(.body.weight(.medium))
                    Text("\(supplement.doseText) · \(isTaken ? "wzięte dzisiaj" : "do wzięcia")").font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                Spacer()
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .touch(.success, trigger: isTaken) { isTaken }
        .accessibilityLabel("\(supplement.name), \(supplement.doseText)")
        .accessibilityValue(isTaken ? "wzięte" : "do wzięcia")
    }
}

struct SupplementsView: View {
    @Query(filter: #Predicate<Supplement> { !$0.isArchived }, sort: \Supplement.createdAt) private var supplements: [Supplement]
    @Query(filter: #Predicate<Supplement> { $0.isArchived }, sort: \Supplement.createdAt) private var archived: [Supplement]
    @Environment(\.modelContext) private var context
    @Environment(\.notifications) private var notifications
    @State private var isAdding = false
    @State private var editing: Supplement?

    var body: some View {
        ScrollView {
            VStack(spacing: Space.l) {
                if supplements.isEmpty {
                    EmptyCard(icon: "pills", title: "Brak suplementów", message: "Dodaj na przykład kreatynę, 5 g dziennie, i ustaw porę przypomnienia.")
                }
                ForEach(supplements) { supplement in
                    VStack(alignment: .leading, spacing: Space.m) {
                        SupplementTick(supplement: supplement)
                        IntakeCalendar(supplement: supplement)
                        let rate = Trends.adherence(takenOn: (supplement.logs ?? []).map(\.takenAt), since: supplement.createdAt, now: .now, days: 30)
                        HStack {
                            Text("Regularność: \(rate.formatted(.percent.precision(.fractionLength(0)))) z ostatnich 30 dni").font(.footnote).foregroundStyle(Color.forgeSecondary)
                            Spacer()
                            Button("Edytuj") { editing = supplement }.font(.subheadline).tint(Color.forgeAccentText)
                        }
                    }
                    .forgeCard()
                }
                Button { isAdding = true } label: { Label("Dodaj suplement", systemImage: "plus") }.buttonStyle(.forgePrimary)
                if !archived.isEmpty {
                    VStack(alignment: .leading, spacing: Space.s) {
                        SectionTitle(title: "Usunięte")
                        ForEach(archived) { supplement in
                            HStack {
                                Text(supplement.name)
                                Spacer()
                                Button("Przywróć") {
                                    supplement.isArchived = false
                                    if context.commit(), let notifications { SupplementStore(context: context, notifications: notifications).syncReminders() }
                                }.tint(Color.forgeAccentText).frame(minHeight: 44)
                            }
                        }
                    }
                    .forgeCard()
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Suplementy")
        .sheet(isPresented: $isAdding) { SupplementEditor(supplement: nil) }
        .sheet(item: $editing) { SupplementEditor(supplement: $0) }
    }
}

/// The last 28 days. Tapping a day corrects it.
private struct IntakeCalendar: View {
    let supplement: Supplement
    @Environment(\.modelContext) private var context
    @Environment(\.notifications) private var notifications
    var body: some View {
        let calendar = Calendar.current
        let days = (0..<28).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: .now) }
        let taken = Set((supplement.logs ?? []).map { calendar.startOfDay(for: $0.takenAt) })
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
            ForEach(days, id: \.self) { day in
                let isOn = taken.contains(calendar.startOfDay(for: day))
                Button {
                    guard let notifications else { return }
                    SupplementStore(context: context, notifications: notifications).toggle(supplement, on: day)
                } label: {
                    Text("\(calendar.component(.day, from: day))").font(.footnote.weight(.medium)).monospacedDigit()
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(isOn ? Color.forgeOnAccent : Color.forgeSecondary)
                        .background(isOn ? Color.forgeAccent : Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.formatted(.dateTime.day().month(.wide)))
                .accessibilityValue(isOn ? "wzięte" : "nie wzięte")
            }
        }
    }
}

struct SupplementEditor: View {
    let supplement: Supplement?
    @Environment(\.modelContext) private var context
    @Environment(\.notifications) private var notifications
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var dose = 0.0
    @State private var unit = "g"
    @State private var remindersOn = false
    @State private var time = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: .now) ?? .now
    @State private var isDenied = false

    private var isValid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && dose > 0 }

    var body: some View {
        NavigationStack {
            ForgeForm {
                if supplement == nil {
                    Button { (name, dose, unit) = ("Kreatyna", 5, "g") } label: { Label("Wpisz: kreatyna, 5 g", systemImage: "wand.and.stars") }
                }
                Section {
                    TextField("Nazwa", text: $name)
                    NumberRow(label: "Dzienna porcja", unit: "", value: dose, decimals: 2) { dose = $0 }
                    Picker("Jednostka", selection: $unit) { ForEach(["g", "mg", "µg", "ml", "kaps.", "tabl.", "IU"], id: \.self) { Text($0).tag($0) } }
                }
                Section {
                    Toggle("Przypominaj codziennie", isOn: $remindersOn)
                    if remindersOn { DatePicker("Godzina", selection: $time, displayedComponents: .hourAndMinute) }
                } footer: {
                    if isDenied { Text("Powiadomienia są wyłączone. Włącz je w Ustawieniach iPhone'a: Powiadomienia, FORGE.").foregroundStyle(Color.forgeDanger) }
                    else { Text("Gdy odhaczysz porcję, przypomnienie na ten dzień zniknie.") }
                }
                if let supplement {
                    Button("Usuń suplement", role: .destructive) {
                        supplement.isArchived = true
                        finish()
                    }.foregroundStyle(Color.forgeDanger)
                }
            }
            .forgeScreen()
            .navigationTitle(supplement == nil ? "Nowy suplement" : "Edytuj suplement")
            .keyboardDoneButton()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Zapisz", action: save).disabled(!isValid) }
            }
            .onAppear(perform: load)
            .onChange(of: remindersOn) { _, on in
                guard on, let notifications else { return }
                Task { isDenied = !(await notifications.requestPermission()) }
            }
        }
        .tint(Color.forgeAccentText)
    }

    private func load() {
        guard let supplement, name.isEmpty else { return }
        name = supplement.name
        dose = supplement.dose
        unit = supplement.unit
        time = Calendar.current.date(bySettingHour: supplement.reminderMinute / 60, minute: supplement.reminderMinute % 60, second: 0, of: .now) ?? time
        remindersOn = supplement.remindersOn
    }

    private func save() {
        let target = supplement ?? Supplement(name: name, dose: dose, unit: unit)
        if supplement == nil { context.insert(target) }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.dose = dose
        target.unit = unit
        target.remindersOn = remindersOn
        target.reminderMinute = (parts.hour ?? 9) * 60 + (parts.minute ?? 0)
        finish()
    }

    private func finish() {
        guard context.commit() else { return dismiss() }
        if let notifications { SupplementStore(context: context, notifications: notifications).syncReminders() }
        dismiss()
    }
}
