import SwiftUI
import SwiftData
import ForgeCore

@main
struct ForgeApp: App {
    @State private var launch = AppServices.launch()

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .success(let services):
                RootView()
                    .environment(services.settings)
                    .environment(services.workouts)
                    .environment(services.router)
                    .environment(services.health)
                    .environment(services.watch)
                    .environment(services.agent)
                    .environment(services.lock)
                    .environment(\.notifications, services.notifications)
                    .environment(\.foodCatalog, services.foodCatalog)
                    .modelContainer(services.container)
            case .failure(let error):
                DatabaseErrorView(message: error.localizedDescription) { launch = AppServices.launch() }
            }
        }
    }
}

/// Builds the object graph once at launch.
@MainActor
struct AppServices {
    let container: ModelContainer
    let settings: AppSettings
    let notifications: NotificationService
    let workouts: WorkoutStore
    let health: HealthSync
    let watch: WatchLink
    let agent: AgentStore
    let restActivity: RestActivity
    let lock: AppLock
    let router = AppRouter()
    var foodCatalog: any FoodCatalog = OpenFoodFacts()

    init(container: ModelContainer, settings: AppSettings, health reader: any HealthReading = HealthKitReader(), inbox: HealthInbox = HealthInbox(), owner: any OwnerChecking = SystemOwnerCheck()) throws {
        self.container = container
        self.settings = settings
        try SeedService.syncCatalog(container.mainContext)
        notifications = NotificationService()
        workouts = WorkoutStore(context: container.mainContext, settings: settings, notifications: notifications)
        health = HealthSync(reader: reader, inbox: inbox, workouts: workouts, settings: settings)
        watch = WatchLink(workouts: workouts, settings: settings)
        restActivity = RestActivity(workouts: workouts, watch: watch)
        lock = AppLock(settings: settings, owner: owner)
        agent = AgentStore(workouts: workouts, settings: settings, health: health)
    }

    static func launch() -> Result<AppServices, any Error> {
        Result {
            #if DEBUG
            if let test = try UITestSupport.services() { return test }
            #endif
            ExportFolder.empty()
            let rescue = DatabaseRescue()
            try rescue.copyBeforeMigration()
            let services = try AppServices(container: Database.container(), settings: AppSettings())
            rescue.opened()
            services.notifications.start()
            services.notifications.onBackupTap { [router = services.router] in if !router.isWorkoutOpen { router.isMakingBackup = true } }
            Task { await services.notifications.syncSignature() }
            services.watch.start()
            services.restActivity.start()
            return services
        }
    }
}

/// Shown instead of the app when the database can't be opened. Every way out keeps the old files.
struct DatabaseErrorView: View {
    let message: String
    let onRetry: () -> Void
    @State private var confirmsCopy = false
    @State private var confirmsEmpty = false
    @State private var error: String?
    private let rescue = DatabaseRescue()

    var body: some View {
        ScrollView {
            VStack(spacing: Space.l) {
                ContentUnavailableView("Nie można otworzyć danych", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text("Twoje dane nie zostały usunięte. Najpierw spróbuj ponownie. Pomaga też zwolnienie miejsca na iPhonie.\n\n\(message)"))
                Button("Spróbuj ponownie", action: onRetry).buttonStyle(.forgePrimary)
                let files = rescue.exportable()
                if !files.isEmpty {
                    ShareLink(items: files) { Label("Zapisz pliki bazy", systemImage: "square.and.arrow.up") }.buttonStyle(.forgeSecondary)
                    Text("Te pliki nie są zaszyfrowane. Zachowaj je tylko u siebie.").font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                if let date = rescue.copyDate {
                    Button("Wróć do kopii z \(date.formatted(.dateTime.day().month().hour().minute()))") { confirmsCopy = true }.buttonStyle(.forgeSecondary)
                }
                Button("Zacznij z pustą bazą") { confirmsEmpty = true }.buttonStyle(.forgeSecondary)
                if let error { Text(error).font(.footnote).foregroundStyle(Color.forgeDanger) }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .preferredColorScheme(.dark)
        .confirmationDialog("Wrócić do kopii sprzed aktualizacji?", isPresented: $confirmsCopy, titleVisibility: .visible) {
            Button("Wróć do kopii") { run { try rescue.restoreCopy() } }
        } message: { Text("Nie będzie w niej tego, co zapisano później. Obecne pliki zostaną na iPhonie.") }
        .confirmationDialog("Zacząć z pustą bazą?", isPresented: $confirmsEmpty, titleVisibility: .visible) {
            Button("Zacznij z pustą bazą") { run { try rescue.setAside() } }
        } message: { Text("Potem w Profilu przywrócisz zaszyfrowaną kopię. Uszkodzone pliki zostaną na iPhonie.") }
    }

    private func run(_ action: () throws -> Void) {
        do {
            try action()
            onRetry()
        } catch { self.error = "Nie udało się. \(error.localizedDescription)" }
    }
}

extension EnvironmentValues {
    @Entry var notifications: NotificationService?
    /// Set at launch. Without it, product search says that it is unavailable.
    @Entry var foodCatalog: (any FoodCatalog)?
}
