import Foundation
import SwiftData
import WidgetKit
import ForgeCore

/// Keeps the widget on the home screen up to date: the next workout and the week. Nothing about the body, food or health goes there.
@MainActor
enum WidgetLink {
    private static var last: WidgetBoard?

    static func board(workouts: WorkoutStore, settings: AppSettings, snapshot: AgentSnapshot?, now: Date = .now) -> WidgetBoard {
        let context = workouts.context
        let days = ((try? context.fetch(FetchDescriptor<PlanDay>(sortBy: [SortDescriptor(\.order)]))) ?? []).map(\.record)
        let choice = WorkoutChoice.all(days, sessions: workouts.sessions, planned: workouts.planned, gaps: days.isEmpty ? snapshot.map(AgentAnswers.missingWork) : nil).first
        let goal = (try? context.fetch(FetchDescriptor<UserProfile>()))?.first?.weeklyWorkoutGoal ?? 3
        let recent = workouts.sessions.towardGoal.map(\.date).filter { $0 > now.addingTimeInterval(-14 * 86_400) }
        // With the lock on, the home screen says no more than how many exercises there are.
        return WidgetBoard(next: choice?.name, exercises: settings.values.locksApp ? [] : choice?.targets.map(\.name) ?? [], weeklyGoal: goal, workouts: recent)
    }

    static func update(workouts: WorkoutStore, settings: AppSettings, snapshot: AgentSnapshot?) {
        let new = board(workouts: workouts, settings: settings, snapshot: snapshot)
        guard new != last, WidgetBoardStore.save(new) else { return }
        last = new
        WidgetCenter.shared.reloadAllTimelines()
    }
}
