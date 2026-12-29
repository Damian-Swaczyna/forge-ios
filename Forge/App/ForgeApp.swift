import SwiftUI
import SwiftData
import ForgeCore

@main
struct ForgeApp: App {
    private let launch = AppServices.launch()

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
                    .environment(\.notifications, services.notifications)
                    .environment(\.foodCatalog, services.foodCatalog)
                    .modelContainer(services.container)
            case .failure(let error):
                DatabaseErrorView(message: error.localizedDescription)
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
    let router = AppRouter()
    var foodCatalog: any FoodCatalog = OpenFoodFacts()

    init(container: ModelContainer, settings: AppSettings, health reader: any HealthReading = HealthKitReader()) throws {
        self.container = container
        self.settings = settings
        try SeedService.syncCatalog(container.mainContext)
        notifications = NotificationService()
        workouts = WorkoutStore(context: container.mainContext, settings: settings, notifications: notifications)
        health = HealthSync(reader: reader, workouts: workouts, settings: settings)
        watch = WatchLink(workouts: workouts, settings: settings)
    }

    static func launch() -> Result<AppServices, any Error> {
        Result {
            #if DEBUG
            if let test = try UITestSupport.services() { return test }
            #endif
            ExportFolder.empty()
            let services = try AppServices(container: Database.container(), settings: AppSettings())
            services.watch.start()
            return services
        }
    }
}

struct DatabaseErrorView: View {
    let message: String
    var body: some View {
        ContentUnavailableView("Nie można otworzyć danych", systemImage: "externaldrive.badge.exclamationmark",
                               description: Text("Zamknij aplikację i otwórz ją ponownie. Twoje dane nie zostały usunięte.\n\n\(message)"))
    }
}

extension EnvironmentValues {
    @Entry var notifications: NotificationService?
    /// Set at launch. Without it, product search says that it is unavailable.
    @Entry var foodCatalog: (any FoodCatalog)?
}
