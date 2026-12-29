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
                    .environment(\.notifications, services.notifications)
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
    let router = AppRouter()

    init(container: ModelContainer, settings: AppSettings) throws {
        self.container = container
        self.settings = settings
        try SeedService.syncCatalog(container.mainContext)
        notifications = NotificationService()
        workouts = WorkoutStore(context: container.mainContext, settings: settings, notifications: notifications)
    }

    static func launch() -> Result<AppServices, any Error> {
        Result {
            #if DEBUG
            if let test = try UITestSupport.services() { return test }
            #endif
            return try AppServices(container: Database.container(), settings: AppSettings())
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
}
