import ActivityKit
import ForgeCore
import SwiftUI
import WidgetKit

@main
struct ForgeWidgets: WidgetBundle {
    var body: some Widget {
        WeekWidget()
        RestWidget()
    }
}

extension Color {
    // The lime and graphite of the app's dark theme.
    static let accent = Color(red: 198 / 255, green: 241 / 255, blue: 53 / 255)
    static let card = Color(red: 23 / 255, green: 25 / 255, blue: 28 / 255)
    static let quiet = Color(red: 163 / 255, green: 169 / 255, blue: 176 / 255)
}

struct RestWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestAttributes.self) { context in
            LockScreenView(state: context.state, workout: context.attributes.workout, isStale: context.isStale)
                .padding(16)
                .activityBackgroundTint(.card)
                .activitySystemActionForegroundColor(.accent)
        } dynamicIsland: { context in
            let interval = context.isStale ? nil : context.state.interval, isCardio = context.state.isCardio
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: isCardio ? "heart.fill" : "dumbbell.fill").font(.title2).foregroundStyle(Color.accent) }
                DynamicIslandExpandedRegion(.trailing) { Clock(state: context.state, interval: interval).font(.title2.bold()).frame(width: 92) }
                DynamicIslandExpandedRegion(.bottom) { NextSet(state: context.state).frame(maxWidth: .infinity, alignment: .leading) }
            } compactLeading: {
                Image(systemName: isCardio ? "heart.fill" : "dumbbell.fill").foregroundStyle(Color.accent)
            } compactTrailing: {
                Clock(state: context.state, interval: interval).frame(width: isCardio ? 56 : 46)
            } minimal: {
                Image(systemName: isCardio ? "heart.fill" : interval == nil ? "dumbbell.fill" : "timer").foregroundStyle(Color.accent)
            }
            .keylineTint(.accent)
        }
    }
}

/// The time that is left, or a tick when it is time for the next set. iOS counts by itself, FORGE doesn't have to run.
private struct Countdown: View {
    let interval: ClosedRange<Date>?
    var body: some View {
        if let interval {
            Text(timerInterval: interval, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing).foregroundStyle(Color.accent)
        } else {
            Image(systemName: "checkmark").foregroundStyle(Color.accent).accessibilityLabel("Czas na serię")
        }
    }
}

/// The countdown of a break, or the stopwatch of cardio. iOS draws both by itself.
private struct Clock: View {
    let state: RestCountdown
    let interval: ClosedRange<Date>?
    var body: some View {
        if let since = state.cardioSince {
            Text(timerInterval: since...since.addingTimeInterval(CardioTimer.longest), countsDown: false).monospacedDigit().multilineTextAlignment(.trailing).foregroundStyle(Color.accent)
        } else if let paused = state.cardioPausedAt {
            Text(NumberText.duration(paused)).monospacedDigit().foregroundStyle(Color.quiet)
        } else { Countdown(interval: interval) }
    }
}

private struct NextSet: View {
    let state: RestCountdown
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(state.exercise.isEmpty ? "Wszystkie serie zrobione" : state.exercise).font(.headline).foregroundStyle(.white).lineLimit(1)
            if !state.detail.isEmpty { Text(state.detail).font(.subheadline).foregroundStyle(Color.quiet).lineLimit(1) }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LockScreenView: View {
    let state: RestCountdown
    let workout: String
    let isStale: Bool

    var body: some View {
        let interval = isStale ? nil : state.interval
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(state.isCardio ? (state.cardioSince == nil ? "Cardio, pauza" : "Cardio") : interval == nil ? "Czas na serię" : "Przerwa", systemImage: state.isCardio ? "heart.fill" : "dumbbell.fill").font(.footnote.weight(.medium)).foregroundStyle(Color.accent)
                Spacer()
                Text(workout).font(.footnote).foregroundStyle(Color.quiet).lineLimit(1)
            }
            HStack {
                NextSet(state: state)
                Spacer()
                if interval != nil || state.isCardio { Clock(state: state, interval: interval).font(.system(.title, weight: .bold).width(.expanded)).frame(width: state.isCardio ? 130 : 110) }
            }
            if let interval {
                ProgressView(timerInterval: interval, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }.tint(.accent)
            }
        }
    }
}
