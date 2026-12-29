import SwiftUI
import WatchKit
import ForgeCore

extension Color {
    static let lime = Color(red: 0xC6 / 255, green: 0xF1 / 255, blue: 0x35 / 255)
    static let onLime = Color(red: 0x12 / 255, green: 0x16 / 255, blue: 0x0A / 255)
}

struct WatchRootView: View {
    @Environment(WorkoutRecorder.self) private var recorder
    @Environment(PhoneLink.self) private var phone

    var body: some View {
        switch recorder.phase {
        case .idle: StartView()
        case .starting: ProgressView("Przygotowuję czujniki")
        case .running, .paused: ActiveView()
        case .saving: ProgressView("Zapisuję")
        case .finished(let summary): SummaryView(summary: summary)
        case .failed(let text):
            ScrollView {
                VStack(spacing: 12) {
                    Text(text).font(.footnote).multilineTextAlignment(.center)
                    Button("OK") { recorder.dismissResult() }
                }
            }
        }
    }
}

private struct StartView: View {
    @Environment(WorkoutRecorder.self) private var recorder
    @Environment(PhoneLink.self) private var phone
    @State private var showsSets = false
    @State private var confirmsRecording = false

    var body: some View {
        // An iPhone with an older FORGE doesn't say. Then nothing changes.
        let usesApple = phone.state.usesAppleWorkout ?? false
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("FORGE").font(.title2.bold().width(.expanded)).foregroundStyle(Color.lime)
                if let name = phone.state.workoutName {
                    Text("Na iPhonie trwa: \(name)").font(.footnote).foregroundStyle(.secondary)
                    PhoneProgress()
                } else {
                    Text(usesApple ? "Tętno i kalorie nagrywa Apple Trening. Serie zapisujesz w FORGE." : "Zegarek nagra tętno, czas i kalorie.").font(.footnote).foregroundStyle(.secondary)
                }
                if usesApple {
                    if phone.state.workoutName != nil {
                        Button { showsSets = true } label: { Label("Serie", systemImage: "checkmark").frame(maxWidth: .infinity) }
                            .buttonStyle(.borderedProminent).tint(Color.lime).foregroundStyle(Color.onLime)
                    }
                    Button("Nagraj w FORGE") { confirmsRecording = true }
                } else {
                    Button { Task { await recorder.start() } } label: { Label("Zacznij trening", systemImage: "play.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).tint(Color.lime).foregroundStyle(Color.onLime)
                    if phone.state.next != nil { Button("Tylko serie") { showsSets = true } }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
        }
        // Ticking sets also works without recording here, next to Apple's own workout.
        .sheet(isPresented: $showsSets) { SetView() }
        .confirmationDialog("Nagrywać w FORGE?", isPresented: $confirmsRecording, titleVisibility: .visible) {
            Button("Nagraj") { Task { await recorder.start() } }
            Button("Wróć", role: .cancel) {}
        } message: { Text("Zegarek nagrywa jeden trening naraz. Jeśli trwa trening Apple, zostanie zakończony.") }
    }
}

/// How far the workout on the iPhone is.
private struct PhoneProgress: View {
    @Environment(PhoneLink.self) private var phone
    var body: some View {
        HStack {
            if let start = phone.state.startedAt, start <= .now { Text(timerInterval: start...start.addingTimeInterval(86_400), countsDown: false).foregroundStyle(Color.lime) }
            Spacer()
            if let total = phone.state.totalSets { Text("Serie: \(phone.state.completedSets) z \(total)") }
        }
        .font(.footnote.weight(.semibold)).monospacedDigit()
    }
}

private struct ActiveView: View {
    private enum Page { case controls, metrics, set }
    @Environment(PhoneLink.self) private var phone
    @State private var page = Page.metrics
    var body: some View {
        TabView(selection: $page) {
            ControlsView().tag(Page.controls)
            MetricsView().tag(Page.metrics)
            SetView().tag(Page.set)
        }
        .tabViewStyle(.page)
        .onAppear { if phone.state.next != nil { page = .set } }
        .onChange(of: phone.state.workoutName == nil) { _, isOver in if !isOver { page = .set } }
    }
}

private struct MetricsView: View {
    @Environment(WorkoutRecorder.self) private var recorder
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            VStack(alignment: .leading, spacing: 4) {
                Text(NumberText.duration(Int(recorder.elapsed(at: timeline.date)))).font(.system(size: 38, weight: .bold).width(.expanded)).monospacedDigit()
                    .foregroundStyle(recorder.phase == .paused ? Color.secondary : Color.lime)
                value(recorder.heartRate, "bpm", "heart.fill")
                value(recorder.kcal, "kcal", "flame.fill")
                if recorder.phase == .paused { Text("Pauza").font(.footnote).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
        }
    }
    private func value(_ number: Double?, _ unit: String, _ icon: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: icon).font(.footnote).foregroundStyle(Color.lime).accessibilityHidden(true)
            Text(number.map { "\(Int($0.rounded()))" } ?? "--").font(.title.weight(.semibold)).monospacedDigit()
            Text(unit).font(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The next set from the iPhone. The crown sets the repetitions.
private struct SetView: View {
    @Environment(PhoneLink.self) private var phone
    @State private var amount = 0.0

    var body: some View {
        if let set = phone.state.next {
            VStack(alignment: .leading, spacing: 6) {
                Text(set.exercise).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                HStack {
                    Text("Seria \(set.number) z \(set.count)")
                    Spacer()
                    if let end = phone.state.restEndsAt, end > .now {
                        // Counts down by itself and stays at zero.
                        Label { Text(timerInterval: Date.now...end, countsDown: true).monospacedDigit() } icon: { Image(systemName: "timer") }.foregroundStyle(Color.lime)
                    }
                }
                .font(.footnote).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    if !set.weight.isEmpty { Text("\(set.weight) ×").font(.body).foregroundStyle(.secondary) }
                    Text("\(Int(amount))").font(.system(size: 40, weight: .bold).width(.expanded)).monospacedDigit()
                    Text(set.isTimed ? "s" : "powt.").font(.footnote).foregroundStyle(.secondary)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .focusable()
                .digitalCrownRotation($amount, from: 1, through: set.isTimed ? 600 : 60, by: set.isTimed ? 5 : 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                .accessibilityElement(children: .combine)
                Button { phone.finish(set, amount: Int(amount)) } label: { Label("Gotowe", systemImage: "checkmark").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(Color.lime).foregroundStyle(Color.onLime)
                    .disabled(phone.reported == set.id)
            }
            .padding(.horizontal, 6)
            .onAppear { amount = Double(set.amount) }
            .onChange(of: set) { amount = Double(set.amount) }
            .task(id: phone.state.restEndsAt) {
                guard let end = phone.state.restEndsAt, end > .now else { return }
                try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow))
                if !Task.isCancelled { WKInterfaceDevice.current().play(.notification) }
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: phone.state.workoutName == nil ? "iphone" : "checkmark.circle").font(.title).foregroundStyle(Color.lime)
                Text(phone.state.workoutName == nil ? "Zacznij trening w FORGE na iPhonie, a serie pojawią się tutaj." : "Wszystkie serie gotowe. Następne ćwiczenie dodasz na iPhonie.")
                    .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
            }
        }
    }
}

private struct ControlsView: View {
    @Environment(WorkoutRecorder.self) private var recorder
    @State private var confirms = false
    var body: some View {
        VStack(spacing: 8) {
            Button { recorder.togglePause() } label: {
                Label(recorder.phase == .paused ? "Wznów" : "Pauza", systemImage: recorder.phase == .paused ? "play.fill" : "pause.fill").frame(maxWidth: .infinity)
            }
            Button(role: .destructive) { confirms = true } label: { Label("Zakończ", systemImage: "stop.fill").frame(maxWidth: .infinity) }
        }
        .confirmationDialog("Zakończyć nagrywanie?", isPresented: $confirms, titleVisibility: .visible) {
            Button("Zapisz") { recorder.end() }
            Button("Odrzuć", role: .destructive) { recorder.end(discarding: true) }
            Button("Wróć", role: .cancel) {}
        }
    }
}

private struct SummaryView: View {
    let summary: WorkoutRecorder.Summary
    @Environment(WorkoutRecorder.self) private var recorder
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Zapisano").font(.headline).foregroundStyle(Color.lime)
                row("Czas", NumberText.duration(Int(summary.duration)))
                if let v = summary.averageHeartRate { row("Średnie tętno", "\(Int(v.rounded())) bpm") }
                if let v = summary.maxHeartRate { row("Maks. tętno", "\(Int(v.rounded())) bpm") }
                if let v = summary.kcal { row("Aktywne", "\(Int(v.rounded())) kcal") }
                Text("FORGE na iPhonie połączy to z Twoimi seriami, jeśli włączysz tam Apple Zdrowie.").font(.footnote).foregroundStyle(.secondary)
                Button("Gotowe") { recorder.dismissResult() }
            }
        }
    }
    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
        .font(.footnote)
    }
}
