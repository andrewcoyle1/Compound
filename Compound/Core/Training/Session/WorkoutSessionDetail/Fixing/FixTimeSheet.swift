//
//  FixTimeSheet.swift
//  Compound
//
//  When a finished workout was: another day in one tap, another time by dragging it, and how long it took.
//

import SwiftUI

/// A few hours of a day, and a workout moved up and down in it. Pure, so the drag is tested.
struct WorkoutDayline: Equatable {
    static let hourHeight: CGFloat = 52
    /// Dragged times land on five minutes.
    static let step: TimeInterval = 5 * 60

    /// The hour at the top.
    let top: Date
    let hours: Int

    /// Two hours before the workout to two after it.
    init(start: Date, duration: TimeInterval, calendar: Calendar = .current) {
        let hour = calendar.dateInterval(of: .hour, for: start)?.start ?? start
        top = hour.addingTimeInterval(-2 * 3600)
        hours = 4 + max(1, Int((duration / 3600).rounded(.up)))
    }

    var height: CGFloat { CGFloat(hours) * Self.hourHeight }

    func offset(of date: Date) -> CGFloat { CGFloat(date.timeIntervalSince(top) / 3600) * Self.hourHeight }

    static func height(of duration: TimeInterval) -> CGFloat { max(PlateMetrics.target, CGFloat(duration / 3600) * hourHeight) }

    /// `start` moved by a drag, on five minutes, and never so late that the workout ends after `now`.
    static func moved(_ start: Date, by distance: CGFloat, duration: TimeInterval, now: Date) -> Date {
        let seconds = TimeInterval(distance / hourHeight) * 3600
        guard abs(seconds) >= step / 2 else { return start }
        let landed = Date(timeIntervalSinceReferenceDate: ((start.timeIntervalSinceReferenceDate + seconds) / step).rounded() * step)
        return min(landed, now.addingTimeInterval(-duration))
    }

    /// The days offered: the workout's and three on each side, none after today.
    static func days(around start: Date, now: Date, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: start)
        let last = min(calendar.date(byAdding: .day, value: 3, to: day) ?? day, today)
        return (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: last) }
    }

    /// The same time on another day.
    static func moved(_ start: Date, to day: Date, calendar: Calendar = .current) -> Date {
        let time = calendar.dateComponents([.hour, .minute, .second], from: start)
        return calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0, of: day) ?? start
    }
}

struct FixTimeSheet: View {
    let name: String
    let start: Date
    let duration: TimeInterval
    /// What moving it to another week does to both.
    let weekMove: (Date) -> WorkoutSessionDetailPresenter.WeekMove?
    let onSave: (Date, TimeInterval) -> Void

    @State private var newStart: Date
    @State private var minutes: Double
    @State private var dayline: WorkoutDayline
    @State private var days: [Date]
    @GestureState private var drag: CGFloat = 0

    private static let hourLabel: CGFloat = 52

    init(
        name: String,
        start: Date,
        duration: TimeInterval,
        weekMove: @escaping (Date) -> WorkoutSessionDetailPresenter.WeekMove?,
        onSave: @escaping (Date, TimeInterval) -> Void
    ) {
        self.weekMove = weekMove
        self.name = name
        self.start = start
        self.duration = duration
        self.onSave = onSave
        _newStart = State(initialValue: start)
        _minutes = State(initialValue: max(1, (duration / 60).rounded()))
        _dayline = State(initialValue: WorkoutDayline(start: start, duration: duration))
        _days = State(initialValue: WorkoutDayline.days(around: start, now: Date()))
    }

    /// To the second it was, unless the length was changed.
    private var newDuration: TimeInterval { minutes == max(1, (duration / 60).rounded()) ? duration : minutes * 60 }

    private var shownStart: Date { WorkoutDayline.moved(newStart, by: drag, duration: newDuration, now: Date()) }

    private var isPossible: Bool { WorkoutFix.canStart(at: newStart, duration: newDuration, now: Date()) }

    var body: some View {
        SheetFrame(detents: [.large]) {
            Text("When It Was").plateFont(.title).accessibilityAddTraits(.isHeader)
            week
            timeline
            VStack(alignment: .leading, spacing: 0) {
                Figure(WorkoutSessionDetailPresenter.lengthText(newDuration), font: .figureLarge)
                Ruler(
                    String(localized: "Duration"),
                    value: $minutes,
                    scale: RulerScale(range: 1...720, step: 1, marksPerNumber: 10),
                    spoken: { WorkoutSessionDetailPresenter.lengthText($0 * 60) }
                )
                .reachesEdges()
            }
            .padding(Spacing.l)
            .plateSurface()
            DatePicker(selection: startBinding, in: ...Date(), displayedComponents: [.date, .hourAndMinute]) {
                Text("Started at").plateFont(.plateTitle)
            }
                .padding(Spacing.l)
                .plateSurface()
            if let move = weekMove(newStart) {
                ProgressNote(symbol: Symbol.week, title: move.title, detail: move.detail)
            }
            if !isPossible {
                ProgressNote(
                    symbol: Symbol.warning,
                    title: String(localized: "It can’t end after now"),
                    detail: String(localized: "Start it earlier, or make it shorter."),
                    isWarning: true
                )
            }
        }
        .footAction(
            String(localized: "Save the Time"),
            symbol: Symbol.selected,
            isEnabled: isPossible && (newStart != start || newDuration != duration)
        ) { onSave(newStart, newDuration) }
    }

    // MARK: - The day

    private var week: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(days, id: \.self) { day in
                let isPicked = Calendar.current.isDate(day, inSameDayAs: newStart)
                Button { move(to: WorkoutDayline.moved(newStart, to: day)) } label: {
                    VStack(spacing: 0) {
                        Text(day, format: .dateTime.weekday(.narrow)).plateFont(.note)
                        Text(day, format: .dateTime.day()).plateFont(.figureSmall)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide)
                    .plateSurface(isPicked ? .picked : .surface, radius: PlateMetrics.keyRadius)
                }
                .buttonStyle(.platePress)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).month(.wide).day()))
                .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .sensoryFeedback(.selection, trigger: newStart)
    }

    private var startBinding: Binding<Date> {
        Binding(get: { newStart }, set: { move(to: $0) })
    }

    /// Another day or a time from the picker: the hours shown go with it.
    private func move(to date: Date) {
        newStart = date
        dayline = WorkoutDayline(start: date, duration: newDuration)
        if !days.contains(where: { Calendar.current.isDate($0, inSameDayAs: date) }) {
            days = WorkoutDayline.days(around: date, now: Date())
        }
    }

    // MARK: - The hours

    private var timeline: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<dayline.hours, id: \.self) { hour in
                HStack(spacing: Spacing.s) {
                    Text(dayline.top.addingTimeInterval(TimeInterval(hour) * 3600), format: .dateTime.hour())
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: Self.hourLabel, alignment: .leading)
                    Rectangle().fill(.quietFill).frame(height: PlateMetrics.dash)
                }
                .frame(height: Spacing.l)
                .offset(y: CGFloat(hour) * WorkoutDayline.hourHeight - Spacing.s)
            }
            block
        }
        .frame(height: dayline.height, alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(Spacing.l)
        .plateSurface()
    }

    private var block: some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name).plateFont(.plateTitle)
                Text(shownStart..<shownStart.addingTimeInterval(newDuration), format: .interval.hour().minute()).plateFont(.note)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            Image(systemName: Symbol.choose).plateFont(.detailStrong)
        }
        .padding(.horizontal, Spacing.m)
        .frame(height: WorkoutDayline.height(of: newDuration))
        .plateSurface(.done, radius: PlateMetrics.keyRadius)
        .padding(.leading, Self.hourLabel + Spacing.s)
        .offset(y: dayline.offset(of: shownStart))
        .highPriorityGesture(
            DragGesture(minimumDistance: 4)
                .updating($drag) { value, drag, _ in drag = value.translation.height }
                .onEnded { value in
                    newStart = WorkoutDayline.moved(newStart, by: value.translation.height, duration: newDuration, now: Date())
                }
        )
        .sensoryFeedback(.selection, trigger: shownStart)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Start Time")
        .accessibilityValue(Text(newStart, format: .dateTime.hour().minute()))
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? WorkoutDayline.step : -WorkoutDayline.step
            let moved = newStart.addingTimeInterval(step)
            if WorkoutFix.canStart(at: moved, duration: newDuration, now: Date()) { newStart = moved }
        }
    }
}

#Preview("When it was") {
    FixTimeSheet(name: "Push Day A", start: Date().addingTimeInterval(-26 * 3600), duration: 42 * 60, weekMove: { _ in nil }, onSave: { _, _ in })
}
