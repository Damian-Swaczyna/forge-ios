import SwiftUI
import SwiftData
import Observation
import ForgeCore

enum AppTab: Hashable { case home, training, progress, nutrition, profile }

@MainActor @Observable
final class AppRouter {
    var tab: AppTab = .home
    var isWorkoutOpen = false
    var isAddingFood = false
    /// The stopwatch for cardio, above the running workout.
    var isTimerOpen = false
    /// Opened by the reminder. The running workout is never covered by it.
    var isMakingBackup = false
    /// Changes at midnight and after a journey, so that screens left open move on to the new day.
    private(set) var today = DayKey.key(for: .now)
    func refreshDay() {
        let key = DayKey.key(for: .now)
        if key != today { today = key }
    }
}

struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(HealthSync.self) private var health
    @Environment(AppLock.self) private var lock
    @Environment(AgentStore.self) private var agent
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var context
    @Environment(\.notifications) private var notifications
    @State private var crewMessage: String?

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Start", systemImage: "house.fill", value: AppTab.home) { screen { HomeView() } }
            Tab("Trening", systemImage: "dumbbell.fill", value: AppTab.training) { screen { TrainingView() } }
            Tab("Postępy", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) { screen { ProgressScreen() } }
            Tab("Dieta", systemImage: "fork.knife", value: AppTab.nutrition) { screen { NutritionView() } }
            Tab("Profil", systemImage: "person.fill", value: AppTab.profile) { screen { ProfileView() } }
        }
        .tint(Color.forgeAccentText)
        .preferredColorScheme(settings.values.theme.colorScheme)
        .fullScreenCover(isPresented: $router.isWorkoutOpen) {
            WorkoutSessionView().preferredColorScheme(settings.values.theme.colorScheme)
        }
        .sheet(isPresented: Binding(get: { !settings.values.didOnboard }, set: { _ in })) {
            OnboardingView().interactiveDismissDisabled().preferredColorScheme(settings.values.theme.colorScheme)
        }
        .sheet(isPresented: $router.isMakingBackup) { CreateBackupView().preferredColorScheme(settings.values.theme.colorScheme) }
        // Hides the tabs from the first frame on. Sheets lie above it, so the window of the lock covers them.
        .overlay { if lock.isCovering { PrivacyCover().accessibilityHidden(true) } }
        .onChange(of: phase, initial: true) { _, new in lock.phaseChanged(to: new) }
        .onChange(of: lock.isCovering, initial: true) { LockWindow.shared.update(lock, theme: settings.values.theme) }
        .task(id: BackupPlan(workouts: store.sessions.count, day: router.today, last: settings.values.lastBackup, isOn: settings.values.remindsOfBackup,
                             every: settings.values.backupFrequency, snoozed: settings.values.backupSnoozedUntil)) {
            await notifications?.syncBackup(workouts: store.sessions.map(\.date), settings: settings.values)
        }
        .alert("Coś poszło nie tak", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(store.errorMessage ?? "") }
        // A crew file that was opened from a message.
        .onOpenURL { link in
            if link.isFileURL { crewMessage = settings.addCrew(file: link) } else if link.host() == "trening" {
                // From the widget. A running workout is opened at once.
                router.tab = .training
                if store.active != nil { router.isWorkoutOpen = true }
            } else { Task { await health.receive(link) } }
        }
        .alert("Ekipa", isPresented: Binding(get: { crewMessage != nil }, set: { if !$0 { crewMessage = nil } })) { Button("OK") {} } message: { Text(crewMessage ?? "") }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in router.refreshDay() }
        .onReceive(NotificationCenter.default.publisher(for: .forgeSaveFailed)) { store.errorMessage = $0.object as? String }
        .onChange(of: phase, initial: true) { _, new in
            guard new == .active else { return }
            router.refreshDay()
            Task { await health.sync() }
            guard let notifications else { return }
            SupplementStore(context: context, notifications: notifications).syncReminders()
        }
        // On the way out everything is known that was changed in the meantime, also the plan.
        .onChange(of: phase, initial: true) { _, new in if new != .inactive { updateWidget() } }
        .onChange(of: store.sessions.map(\.id)) {
            updateWidget()
            health.reconcile()
            // A Watch workout for the session that was just saved may already be in Apple Health.
            Task { await health.sync() }
        }
    }

    private func updateWidget() { WidgetLink.update(workouts: store, settings: settings, snapshot: agent.snapshot) }

    /// Everything that moves the reminder about a backup.
    private struct BackupPlan: Hashable {
        var workouts: Int, day: Int, last: Date?, isOn: Bool, every: BackupFrequency, snoozed: Date?
    }

    private func screen(@ViewBuilder _ content: () -> some View) -> some View {
        NavigationStack { content() }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let workout = store.active, !router.isWorkoutOpen { ActiveWorkoutBar(workout: workout) }
            }
    }
}

/// Stays above the tab bar while a workout is running.
struct ActiveWorkoutBar: View {
    let workout: Workout
    @Environment(AppRouter.self) private var router
    @Environment(WorkoutStore.self) private var store
    var body: some View {
        Button { router.isWorkoutOpen = true } label: {
            HStack(spacing: Space.m) {
                Image(systemName: "figure.strengthtraining.traditional").font(.title3)
                VStack(alignment: .leading, spacing: 0) {
                    Text(workout.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    TimelineView(.periodic(from: workout.startedAt, by: 1)) { timeline in
                        let rest = store.rest.map { $0.endsAt.timeIntervalSince(timeline.date) } ?? 0
                        Text(NumberText.duration(Int(timeline.date.timeIntervalSince(workout.startedAt))) + (rest > 0 ? " · przerwa \(NumberText.duration(Int(rest.rounded(.up))))" : ""))
                            .font(.footnote).monospacedDigit()
                    }
                }
                Spacer()
                Text("Wróć").font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.up")
            }
            .foregroundStyle(Color.forgeOnAccent)
            .padding(.horizontal, Space.l)
            .padding(.vertical, 10)
            .background(Color.forgeAccent, in: .rect(cornerRadius: 18))
            .padding(.horizontal, Space.m)
            .padding(.bottom, Space.s)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Trwa trening. Wróć do niego.")
    }
}
