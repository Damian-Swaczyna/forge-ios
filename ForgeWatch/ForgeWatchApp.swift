import HealthKit
import SwiftUI
import WatchKit
import ForgeCore

@main
struct ForgeWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: WatchDelegate

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(delegate.recorder)
                .environment(delegate.phone)
        }
    }
}

@MainActor
final class WatchDelegate: NSObject, WKApplicationDelegate {
    let recorder = WorkoutRecorder()
    let phone = PhoneLink()

    func applicationDidFinishLaunching() {
        #if DEBUG
        if WatchTestSupport.apply(to: recorder, phone: phone) { return }
        #endif
        phone.start()
    }
    /// watchOS opens the app again after a crash during a workout.
    func handleActiveWorkoutRecovery() { recorder.recover() }
}

#if DEBUG
/// Fixed screens for screenshots in the simulator. Not part of Release builds.
enum WatchTestSupport {
    @MainActor static func apply(to recorder: WorkoutRecorder, phone: PhoneLink) -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        guard let i = arguments.firstIndex(of: "-forgeTestWatch"), arguments.indices.contains(i + 1) else { return false }
        let set = WatchState.NextSet(id: UUID(), exercise: "Wyciskanie na maszynie", number: 2, count: 3, weight: "60 kg", isTimed: false, amount: 11)
        switch arguments[i + 1] {
        case "apple": phone.preview(WatchState(workoutName: "Trening popołudniowy", completedSets: 4, next: set, startedAt: .now.addingTimeInterval(-1934), totalSets: 12, usesAppleWorkout: true))
        case "metrics": recorder.preview(heartRate: 128, kcal: 214)
        case "set":
            recorder.preview(heartRate: 128, kcal: 214)
            phone.preview(WatchState(workoutName: "Trening popołudniowy", completedSets: 4, next: set))
        case "rest":
            recorder.preview(heartRate: 117, kcal: 221)
            phone.preview(WatchState(workoutName: "Trening popołudniowy", completedSets: 5, next: set, restEndsAt: .now.addingTimeInterval(74)))
        default: break
        }
        return true
    }
}
#endif
