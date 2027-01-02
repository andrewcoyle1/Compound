//
//  WhatsNextWidget.swift
//  WorkoutSessionActivity
//
//  One widget that changes through the day: the weigh-in, each meal, and what is left between them. Which of
//  them it may show is picked in Edit Widget. What it shows when is worked out in `DaySnapshot`; its Home
//  Screen faces are in `WhatsNextFaces.swift`.
//

import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Edit Widget

struct WhatsNextConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "What's Next"
    static let description = IntentDescription("Pick what this widget may show.")

    @Parameter(title: "Weigh In", default: true)
    var weighIn: Bool

    @Parameter(title: "Breakfast", default: true)
    var breakfast: Bool

    @Parameter(title: "Lunch", default: true)
    var lunch: Bool

    @Parameter(title: "Dinner", default: true)
    var dinner: Bool

    @Parameter(title: "What's Left", default: true)
    var left: Bool

    var tiles: Set<DaySnapshot.Tile> {
        let switches: [(DaySnapshot.Tile, Bool)] = [
            (.weighIn, weighIn), (.breakfast, breakfast), (.lunch, lunch), (.dinner, dinner), (.left, left)
        ]
        return Set(switches.filter(\.1).map(\.0))
    }
}

// MARK: - Timeline

struct WhatsNextEntry: TimelineEntry {
    let date: Date
    /// Nil before the app has written one, or signed out.
    let snapshot: DaySnapshot?
    let tiles: Set<DaySnapshot.Tile>

    var face: DaySnapshot.Face { snapshot?.face(at: date, tiles: tiles) ?? .setUp }
    var today: DaySnapshot { snapshot?.on(date) ?? .empty(day: date) }

    static func sample(hour: Int, _ change: (inout DaySnapshot) -> Void = { _ in }) -> WhatsNextEntry {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        var snapshot = DaySnapshot(day: today)
        snapshot.targets = [DaySnapshot.Target(calories: 2_300, protein: 160)]
        snapshot.weighInDays = (1...3).compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        change(&snapshot)
        return WhatsNextEntry(
            date: calendar.date(bySettingHour: hour, minute: 0, second: 0, of: today) ?? today,
            snapshot: snapshot,
            tiles: Set(DaySnapshot.Tile.allCases)
        )
    }
}

struct WhatsNextProvider: AppIntentTimelineProvider {

    func placeholder(in context: Context) -> WhatsNextEntry {
        .sample(hour: 12) { snapshot in
            snapshot.loggedMeals = [.breakfast, .lunch]
            snapshot.hasEaten = true
            snapshot.eatenCalories = 1_100
            snapshot.eatenProtein = 78
        }
    }

    func snapshot(for configuration: WhatsNextConfiguration, in context: Context) async -> WhatsNextEntry {
        if context.isPreview { return placeholder(in: context) }
        return WhatsNextEntry(date: .now, snapshot: DaySnapshotStore.read(), tiles: configuration.tiles)
    }

    func timeline(for configuration: WhatsNextConfiguration, in context: Context) async -> Timeline<WhatsNextEntry> {
        let snapshot = DaySnapshotStore.read()
        let entries = DayTimeline.dates(snapshot: snapshot, now: .now).map {
            WhatsNextEntry(date: $0, snapshot: snapshot, tiles: configuration.tiles)
        }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

// MARK: - Widget

struct WhatsNextWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: DaySnapshotStore.widgetKind, intent: WhatsNextConfiguration.self, provider: WhatsNextProvider()
        ) { entry in
            WhatsNextView(entry: entry)
                .widgetPlate(url: entry.url)
        }
        .configurationDisplayName("What's Next")
        .description("Weigh in, log your meals and see what's left, each at its time of day.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryRectangular, .accessoryCircular])
    }
}

extension WhatsNextEntry {
    /// Where a tap beside the buttons goes.
    var url: URL {
        switch face {
        case .weighIn: DaySnapshotStore.logWeightURL
        case .meal: DaySnapshotStore.logMealURL
        case .justLogged, .left, .done: DaySnapshotStore.nutritionURL
        case .setUp, .trainingOnly, .onBreak, .dayOff, .quiet: DaySnapshotStore.todayURL
        }
    }
}

struct WhatsNextView: View {
    let entry: WhatsNextEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline: LockInline(words: LockWords(entry))
        case .accessoryRectangular: LockRectangle(words: LockWords(entry))
        case .accessoryCircular: LockCircle(entry: entry)
        default: WhatsNextFaceView(entry: entry, isWide: family == .systemMedium)
        }
    }
}

// MARK: - Lock Screen

/// What the Lock Screen says. A weight is never on it.
private struct LockWords {
    let symbol: String
    let title: String
    let detail: String?

    init(_ entry: WhatsNextEntry) {
        let today = entry.today
        let left = today.target.map { Left(eaten: today.eatenCalories, target: $0.calories) }
        switch entry.face {
        case .weighIn:
            (symbol, title, detail) = ("scalemass.fill", String(localized: "Weigh in"), String(localized: "before breakfast"))
        case .meal(let time):
            (symbol, title, detail) = ("fork.knife", time.title, left?.sentence)
        case .justLogged(let log):
            (symbol, title, detail) = ("checkmark.circle.fill", String(localized: "\(log.time.title) logged"), left?.sentence)
        case .left:
            (symbol, title, detail) = ("fork.knife", left?.sentence ?? today.eatenSentence, today.proteinSentence)
        case .done:
            (symbol, title, detail) = ("checkmark.circle.fill", String(localized: "Today is logged"), left?.sentence)
        case .setUp, .trainingOnly, .onBreak, .dayOff, .quiet:
            let quiet = QuietWords(entry.face)
            (symbol, title, detail) = (quiet.symbol, quiet.title, quiet.detail)
        }
    }
}

private struct LockInline: View {
    let words: LockWords

    var body: some View {
        Label(words.title, systemImage: words.symbol)
    }
}

private struct LockRectangle: View {
    let words: LockWords

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(words.title, systemImage: words.symbol)
                .font(.headline)
                .widgetAccentable()
            if let detail = words.detail { Text(detail).font(.subheadline) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct LockCircle: View {
    let entry: WhatsNextEntry

    var body: some View {
        let words = LockWords(entry)
        if let target = entry.today.target, target.calories > 0, entry.showsRing {
            let left = Left(eaten: entry.today.eatenCalories, target: target.calories)
            Gauge(value: left.share) {
                Image(systemName: words.symbol)
            } currentValueLabel: {
                Image(systemName: words.symbol)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityLabel(left.sentence)
        } else {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: words.symbol).font(.title2).widgetAccentable()
            }
            .accessibilityLabel(words.title)
        }
    }
}

private extension WhatsNextEntry {
    /// The day's energy, whenever food is what it is about.
    var showsRing: Bool {
        switch face {
        case .meal, .justLogged, .left, .done: true
        case .setUp, .trainingOnly, .onBreak, .dayOff, .weighIn, .quiet: false
        }
    }
}

// MARK: - Words

/// What is left of a day's energy, or how far over it is. Over is a figure, not a warning.
struct Left {
    let eaten: Double
    let target: Double

    var isOver: Bool { eaten.rounded() > target.rounded() }
    var share: Double { target > 0 ? min(max(eaten / target, 0), 1) : 0 }
    var figure: String { Int(abs(target.rounded() - eaten.rounded())).formatted() }
    var unit: String { isOver ? String(localized: "kcal over") : String(localized: "kcal left") }
    var sentence: String { "\(figure) \(unit)" }
}

extension DaySnapshot {
    var eatenSentence: String { String(localized: "\(Int(eatenCalories.rounded()).formatted()) kcal eaten") }

    var proteinLeft: Int? { target.map { max(0, Int(($0.protein - eatenProtein).rounded())) } }

    var proteinSentence: String? { proteinLeft.map { String(localized: "\($0) g protein left") } }
}

extension DaySnapshot.MealTime {
    var title: String {
        switch self {
        case .breakfast: String(localized: "Breakfast")
        case .lunch: String(localized: "Lunch")
        case .dinner: String(localized: "Dinner")
        }
    }

    var isNext: String {
        switch self {
        case .breakfast: String(localized: "Breakfast is next")
        case .lunch: String(localized: "Lunch is next")
        case .dinner: String(localized: "Dinner is next")
        }
    }
}

/// The faces that ask for nothing.
struct QuietWords {
    let symbol: String
    let title: String
    let detail: String

    init(_ face: DaySnapshot.Face) {
        switch face {
        case .trainingOnly:
            (symbol, title, detail) = ("dumbbell.fill", String(localized: "Training only"), String(localized: "Food is off"))
        case .onBreak(let until):
            (symbol, title) = ("pause.circle.fill", String(localized: "On a break"))
            detail = until.map { String(localized: "until \($0.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))") }
                ?? String(localized: "Nothing to log")
        case .dayOff:
            (symbol, title, detail) = ("moon.zzz.fill", String(localized: "No logging today"), String(localized: "It's your day off"))
        case .quiet(let next):
            (symbol, title) = next == nil
                ? ("moon.stars.fill", String(localized: "Nothing to log"))
                : ("fork.knife", next?.isNext ?? "")
            detail = next == nil ? String(localized: "See you in the morning") : String(localized: "Nothing to log yet")
        case .setUp, .weighIn, .meal, .justLogged, .left, .done:
            (symbol, title, detail) = ("iphone", String(localized: "Open Compound"), String(localized: "to get started"))
        }
    }
}
