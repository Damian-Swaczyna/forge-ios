import ForgeCore
import SwiftUI
import WidgetKit

/// The next workout and the week, on the home screen and on the lock screen. A tap opens the training screen.
struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "forge.week", provider: WeekProvider()) { entry in
            WeekWidgetView(entry: entry).widgetURL(URL(string: "forge://trening")).containerBackground(Color.card, for: .widget)
        }
        .configurationDisplayName("Trening")
        .description("Następny trening i Twój tydzień.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct WeekEntry: TimelineEntry {
    let date: Date
    /// Nil when nothing came from the app.
    let board: WidgetBoard?
}

private struct WeekProvider: TimelineProvider {
    private static let example = WidgetBoard(next: "Trening A", exercises: ["Wyciskanie na ławce", "Przysiad", "Wiosłowanie"], weeklyGoal: 3, workouts: [.now])

    func placeholder(in context: Context) -> WeekEntry { WeekEntry(date: .now, board: Self.example) }
    func getSnapshot(in context: Context, completion: @escaping (WeekEntry) -> Void) {
        completion(WeekEntry(date: .now, board: WidgetBoardStore.load() ?? (context.isPreview ? Self.example : nil)))
    }
    /// The app asks for a new timeline when something changes. At midnight the day moves on by itself.
    func getTimeline(in context: Context, completion: @escaping (Timeline<WeekEntry>) -> Void) {
        let board = WidgetBoardStore.load(), calendar = Calendar.current, today = calendar.startOfDay(for: .now)
        let entries = [WeekEntry(date: .now, board: board)] + (1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.map { WeekEntry(date: $0, board: board) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

private struct WeekWidgetView: View {
    let entry: WeekEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let board = entry.board {
            let count = board.count(inWeekOf: entry.date)
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Text(board.next ?? "FORGE").font(.headline).lineLimit(1)
                    Text("\(count) z \(board.weeklyGoal) w tym tygodniu").font(.subheadline).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .systemMedium:
                HStack(spacing: 16) {
                    next(board, lines: 3)
                    VStack(alignment: .trailing, spacing: 10) {
                        number(count, board)
                        Spacer(minLength: 0)
                        week(board)
                    }
                    .frame(width: 126)
                }
            default:
                VStack(alignment: .leading, spacing: 8) {
                    next(board, lines: 0)
                    Spacer(minLength: 0)
                    number(count, board)
                    week(board)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "dumbbell.fill").font(.title2).foregroundStyle(Color.accent)
                Text("Trening").font(.headline).foregroundStyle(.white)
                Text("Dotknij, aby otworzyć").font(.caption).foregroundStyle(Color.quiet)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func next(_ board: WidgetBoard, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Następny").font(.caption.weight(.medium)).foregroundStyle(Color.accent)
            Text(board.next ?? "Trening").font(.headline).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.8)
            if lines > 0 {
                ForEach(Array(board.exercises.prefix(lines).enumerated()), id: \.offset) { Text($0.element).font(.caption).foregroundStyle(Color.quiet).lineLimit(1) }
                if board.exercises.count > lines { Text("i jeszcze \(board.exercises.count - lines)").font(.caption).foregroundStyle(Color.quiet) }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func number(_ count: Int, _ board: WidgetBoard) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text("\(count)").font(.system(.title, weight: .bold).width(.expanded)).foregroundStyle(.white)
            Text("/ \(board.weeklyGoal)").font(.subheadline.weight(.semibold)).foregroundStyle(Color.quiet)
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Treningi w tym tygodniu: \(count) z \(board.weeklyGoal)")
    }

    private func week(_ board: WidgetBoard) -> some View {
        HStack(spacing: 4) {
            ForEach(board.days(ofWeekOf: entry.date), id: \.day) { item in
                let isToday = Calendar.current.isDate(item.day, inSameDayAs: entry.date)
                Circle().fill(item.isDone ? Color.accent : Color.white.opacity(0.14))
                    .overlay { if isToday { Circle().strokeBorder(Color.accent, lineWidth: 1.5) } }
                    .frame(maxWidth: 14)
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}
