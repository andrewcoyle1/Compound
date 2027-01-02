//
//  HomeWidgets.swift
//  WorkoutSessionActivity
//
//  The home-screen and Lock Screen widgets: Today's Workout, Streak and Weekly Ring. All three
//  read the `WidgetSnapshot` the app writes to the App Group, through one timeline provider.
//

import SwiftUI
import WidgetKit

struct WidgetSnapshotProvider: TimelineProvider {

    func placeholder(in context: Context) -> WidgetSnapshotEntry {
        WidgetSnapshotEntry(date: Date(), snapshot: .placeholder())
    }

    func getSnapshot(in context: Context, completion: @escaping (WidgetSnapshotEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
        } else {
            completion(WidgetSnapshotEntry(date: Date(), snapshot: WidgetSnapshotStore.read() ?? .empty()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetSnapshotEntry>) -> Void) {
        let entries = WidgetSnapshotTimeline.entries(snapshot: WidgetSnapshotStore.read(), now: Date())
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Shared look

extension Color {
    /// A plate and the tile on it, as in the app: white on gray, near-black on black when dark.
    static let widgetPlate = Color(uiColor: .secondarySystemGroupedBackground)
    static let widgetTile = Color(uiColor: .systemGroupedBackground)
    /// Something done, as the app's `doneMark`.
    static let widgetMark = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 169 / 255, green: 101 / 255, blue: 41 / 255, alpha: 1)
            : UIColor(red: 1, green: 198 / 255, blue: 148 / 255, alpha: 1)
    })
}

extension View {
    func widgetPlate(url: URL) -> some View {
        containerBackground(Color.widgetPlate, for: .widget)
            .widgetURL(url)
    }

    func eyebrow() -> some View {
        font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

enum WidgetButtonKind {
    /// The one main button.
    case main
    case black
    case gray
}

/// A filled button's colors. A tinted or clear Home Screen paints every color white, so words on a solid button
/// would vanish there: the button turns see-through instead.
struct WidgetButtonLook<Outline: Shape>: ViewModifier {
    let kind: WidgetButtonKind
    let outline: Outline
    @Environment(\.widgetRenderingMode) private var renderingMode

    func body(content: Content) -> some View {
        if renderingMode == .fullColor {
            content.foregroundStyle(words).background(fill, in: outline)
        } else {
            content.foregroundStyle(.primary).background(Color.primary.opacity(kind == .gray ? 0.16 : 0.3), in: outline)
        }
    }

    private var words: Color {
        switch kind {
        case .main: .black
        case .black: Color(uiColor: .systemBackground)
        case .gray: .primary
        }
    }

    private var fill: Color {
        switch kind {
        case .main: .orange
        case .black: .primary
        case .gray: Color(uiColor: .secondarySystemFill)
        }
    }
}

extension View {
    func widgetButton<Outline: Shape>(_ kind: WidgetButtonKind, in outline: Outline) -> some View {
        modifier(WidgetButtonLook(kind: kind, outline: outline))
    }
}

/// A check on a disc, whose check is cut out where every color is painted white.
struct WidgetDoneMark: View {
    var font: Font = .title2
    var disc: Color = .widgetMark
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let mark = Image(systemName: "checkmark.circle.fill").font(font)
        if renderingMode == .fullColor {
            mark.symbolRenderingMode(.palette).foregroundStyle(.black, disc)
        } else {
            mark.symbolRenderingMode(.monochrome).widgetAccentable()
        }
    }
}

// MARK: - Today's Workout

struct TodaysWorkoutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodaysWorkoutWidget", provider: WidgetSnapshotProvider()) { entry in
            TodaysWorkoutWidgetView(entry: entry)
                .widgetPlate(url: WidgetSnapshotStore.workoutURL)
        }
        .configurationDisplayName("Today's Workout")
        .description("See today's session from your mesocycle.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TodaysWorkoutWidgetView: View {
    let entry: WidgetSnapshotEntry
    @Environment(\.widgetFamily) private var family

    private var workout: WidgetSnapshot.TodaysWorkout? {
        entry.snapshot.todaysWorkout(on: entry.date)
    }

    private var isOpen: Bool {
        workout.map { !$0.isRestDay && !$0.isCompleted } ?? false
    }

    private var pictures: [String] {
        (workout?.imageNames ?? []).compactMap(ExerciseArt.shipped)
    }

    var body: some View {
        if family == .systemMedium { wide } else { small }
    }

    private var wide: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                heading
                Text(detail).eyebrow()
                Spacer(minLength: 4)
                if isOpen {
                    // Its own link: the rest of the widget opens the app without starting anything.
                    Link(destination: WidgetSnapshotStore.startURL) {
                        Label("Start", systemImage: "play.fill")
                            .font(.subheadline.weight(.bold))
                            .padding(.horizontal, 18)
                            .frame(height: 44)
                            .widgetButton(.black, in: .capsule)
                    }
                    .accessibilityLabel("Start Workout")
                } else if workout?.isCompleted == true {
                    doneMark
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if !pictures.isEmpty { pictureGrid }
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 2) {
            heading
            Spacer(minLength: 0)
            if workout?.isCompleted == true {
                doneMark
            } else if let picture = pictures.first {
                ExerciseArt(name: picture)
                    .frame(maxWidth: .infinity)
            } else {
                Text(detail).eyebrow()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var heading: some View {
        eyebrowText.eyebrow()
        title
            .font(family == .systemMedium ? .title2.weight(.heavy) : .title3.weight(.heavy))
            .lineLimit(2)
            .minimumScaleFactor(0.7)
    }

    private var eyebrowText: Text {
        isOpen ? Text("Next up") : Text("Today")
    }

    private var title: Text {
        guard let workout else { return Text("No workout planned") }
        return workout.isRestDay ? Text("Rest day") : Text(verbatim: workout.name)
    }

    /// Up to four, two by two.
    private var pictureGrid: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(Array(stride(from: 0, to: min(pictures.count, 4), by: 2)), id: \.self) { start in
                GridRow {
                    ForEach(start..<min(start + 2, pictures.count, 4), id: \.self) { index in
                        ExerciseArt(name: pictures[index])
                            .padding(6)
                            .frame(width: 62, height: 62)
                            .background(Color.widgetTile, in: .rect(cornerRadius: 16, style: .continuous))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var doneMark: some View {
        WidgetDoneMark(font: .largeTitle, disc: .orange).accessibilityLabel("Done")
    }

    /// "15 sets, ~40 min"
    private var detail: String {
        guard let workout else { return String(localized: "Open to pick one") }
        if workout.isRestDay { return String(localized: "Nothing planned today") }
        if workout.isCompleted { return String(localized: "Done") }
        // A snapshot from before the sets were counted.
        guard let sets = workout.setCount else { return String(localized: "\(workout.exerciseCount) exercises") }
        return [String(localized: "\(sets) sets"), workout.minutes.map { String(localized: "~\($0) min") }]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}

/// An exercise's picture, kept in color where the Home Screen is tinted.
private struct ExerciseArt: View {
    let name: String

    var body: some View {
        // Decorative: the workout's name says what it is.
        Image(decorative: name)
            .resizable()
            .widgetAccentedRenderingMode(.fullColor)
            .scaledToFit()
    }

    /// `name` when the extension's catalog has it. `Image` draws nothing for one it lacks.
    static func shipped(_ name: String) -> String? {
        UIImage(named: name) == nil ? nil : name
    }
}

// MARK: - Streak

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StreakWidget", provider: WidgetSnapshotProvider()) { entry in
            StreakWidgetView(entry: entry)
                .widgetPlate(url: WidgetSnapshotStore.trainingURL)
        }
        .configurationDisplayName("Streak")
        .description("Weeks in a row you have hit your weekly goal.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct StreakWidgetView: View {
    let entry: WidgetSnapshotEntry
    @Environment(\.widgetFamily) private var family
    @ScaledMetric(relativeTo: .largeTitle) private var figureSize: CGFloat = 60

    private var weeks: Int { entry.snapshot.currentStreak }

    var body: some View {
        if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "flame.fill")
                        .font(.caption)
                        .widgetAccentable()
                    Text(weeks.formatted())
                        .font(.title3.bold())
                        .minimumScaleFactor(0.5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(weeks) week streak")
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: "flame.fill")
                    .font(.title2)
                    .foregroundStyle(weeks > 0 ? AnyShapeStyle(.orange) : AnyShapeStyle(.tertiary))
                    .widgetAccentable()
                Spacer(minLength: 0)
                Text(weeks.formatted())
                    .font(.system(size: min(figureSize, 72), weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(weeks == 1 ? "week in a row" : "weeks in a row")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Weekly Ring

struct WeeklyRingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeeklyRingWidget", provider: WidgetSnapshotProvider()) { entry in
            WeeklyRingWidgetView(entry: entry)
                .widgetPlate(url: WidgetSnapshotStore.trainingURL)
        }
        .configurationDisplayName("Weekly Goal")
        .description("Check this week's sessions against your goal.")
        .supportedFamilies([.systemSmall])
    }
}

struct WeeklyRingWidgetView: View {
    let entry: WidgetSnapshotEntry

    private static let lineWidth: CGFloat = 13

    var body: some View {
        let sessions = entry.snapshot.sessionsThisWeek(on: entry.date)
        let goal = entry.snapshot.weeklyGoal
        VStack(alignment: .leading, spacing: 4) {
            Text("This week").eyebrow()
            ZStack {
                Circle()
                    .stroke(.quaternary, lineWidth: Self.lineWidth)
                Circle()
                    .trim(from: 0, to: entry.snapshot.weeklyProgress(on: entry.date))
                    .stroke(.orange, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
                VStack(spacing: 0) {
                    Text(sessions.formatted())
                        .heavyFigure(34, relativeTo: .largeTitle)
                    Text("of \(goal)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(Self.lineWidth + 4)
            }
            .padding(Self.lineWidth / 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(sessions) of \(goal) sessions this week")
    }
}

// MARK: - Previews

#Preview("Today", as: .systemMedium) {
    TodaysWorkoutWidget()
} timeline: {
    WidgetSnapshotEntry(date: .now, snapshot: .placeholder())
    WidgetSnapshotEntry(date: .now, snapshot: .empty())
}

#Preview("Today, small", as: .systemSmall) {
    TodaysWorkoutWidget()
} timeline: {
    WidgetSnapshotEntry(date: .now, snapshot: .placeholder())
}

#Preview("Streak", as: .systemSmall) {
    StreakWidget()
} timeline: {
    WidgetSnapshotEntry(date: .now, snapshot: .placeholder())
    WidgetSnapshotEntry(date: .now, snapshot: .empty())
}

#Preview("Streak, Lock Screen", as: .accessoryCircular) {
    StreakWidget()
} timeline: {
    WidgetSnapshotEntry(date: .now, snapshot: .placeholder())
}

#Preview("Weekly", as: .systemSmall) {
    WeeklyRingWidget()
} timeline: {
    WidgetSnapshotEntry(date: .now, snapshot: .placeholder())
}

// MARK: - Text

/// Heavy rounded digits. A text style with a weight and a rounded design came out thin in widgets, so
/// this asks for a size and grows it with the text size itself.
private struct HeavyFigure: ViewModifier {
    @ScaledMetric private var size: CGFloat

    init(size: CGFloat, relativeTo style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: .heavy, design: .rounded)).monospacedDigit()
    }
}

extension View {
    func heavyFigure(_ size: CGFloat, relativeTo style: Font.TextStyle) -> some View {
        modifier(HeavyFigure(size: size, relativeTo: style))
    }
}
