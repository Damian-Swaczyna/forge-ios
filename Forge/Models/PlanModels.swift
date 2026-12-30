import Foundation
import SwiftData
import ForgeCore

/// One workout of the user's own plan. The days take turns in `order`.
@Model
final class PlanDay {
    var id: UUID = UUID()
    var name: String = ""
    var order: Int = 0
    var createdAt: Date = Date.now
    @Relationship(deleteRule: .cascade, inverse: \PlanItem.day) var items: [PlanItem]? = []

    init(name: String, order: Int) {
        self.name = name
        self.order = order
    }

    var orderedItems: [PlanItem] { (items ?? []).sorted { $0.order < $1.order } }
    var record: PlanDayRecord { PlanDayRecord(id: id, name: name, targets: orderedItems.map(\.target)) }
}

/// It names the exercise instead of pointing to it, so the plan never holds on to the library.
@Model
final class PlanItem {
    var id: UUID = UUID()
    var order: Int = 0
    var day: PlanDay?
    var exerciseSlug: String = ""
    var exerciseName: String = ""
    var kindRaw: String = ExerciseKind.weighted.rawValue
    var sets: Int = 3
    /// Repetitions, or seconds for a timed exercise.
    var low: Int = 8
    var high: Int = 12

    init(_ target: PlanTarget, order: Int) {
        exerciseSlug = target.exerciseID
        exerciseName = target.name
        kindRaw = target.kind.rawValue
        sets = target.sets
        low = target.low
        high = target.high
        self.order = order
    }

    var target: PlanTarget {
        PlanTarget(exerciseID: exerciseSlug, name: exerciseName, kind: ExerciseKind(rawValue: kindRaw) ?? .weighted, sets: sets, low: low, high: high)
    }
}

/// Which plan day a workout was started from, with the plan as it was then.
@Model
final class PlanSession {
    var workoutID: UUID = UUID()
    var dayID: UUID = UUID()
    var dayName: String = ""
    /// JSON of `[PlanTarget]`.
    var targetsData: Data = Data()

    init(workoutID: UUID, _ planned: PlannedSession) {
        self.workoutID = workoutID
        dayID = planned.dayID
        dayName = planned.dayName
        targetsData = (try? JSONEncoder().encode(planned.targets)) ?? Data()
    }

    var record: PlannedSession { PlannedSession(dayID: dayID, dayName: dayName, targets: (try? JSONDecoder().decode([PlanTarget].self, from: targetsData)) ?? []) }
}
