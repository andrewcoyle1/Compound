//
//  TrainingWeeks.swift
//  Compound
//
//  Someone's last thirteen weeks, one piece to a workout. A short week is a shorter stack and nothing more.
//

import SwiftUI

/// One week of someone's training.
struct TrainingWeek: Identifiable {
    /// How many a profile shows: a quarter of a year, Compound's own choice.
    static let shown = 13

    let interval: DateInterval
    /// Finished, oldest first.
    let sessions: [WorkoutSessionModel]
    /// Nothing was done, and a break says why.
    let isBreak: Bool

    var id: Date { interval.start }

    /// The first instant of the oldest week shown.
    static func firstDay(until now: Date = .now, calendar: Calendar = .current) -> Date {
        let week = calendar.weekRange(of: now).lowerBound
        return calendar.date(byAdding: .weekOfYear, value: 1 - shown, to: week) ?? week
    }

    /// Oldest first, each from the calendar's own first day, and the last is this one.
    static func all(
        of sessions: [WorkoutSessionModel], breaks: [TrainingBreak] = [], until now: Date = .now, calendar: Calendar = .current
    ) -> [TrainingWeek] {
        let first = firstDay(until: now, calendar: calendar)
        let recent = sessions.filter { $0.dateCreated >= first }.sorted { $0.dateCreated < $1.dateCreated }
        return (0..<shown).compactMap { index in
            guard let day = calendar.date(byAdding: .weekOfYear, value: index, to: first),
                  let week = calendar.dateInterval(of: .weekOfYear, for: day) else { return nil }
            let done = recent.filter { $0.dateCreated >= week.start && $0.dateCreated < week.end }
            // Of this week, only the days so far: a break can be planned for the rest of it.
            let soFar = DateInterval(start: week.start, end: max(week.start, min(week.end, now)))
            return TrainingWeek(interval: week, sessions: done, isBreak: done.isEmpty && breaks.contains { $0.touches(soFar) })
        }
    }

    /// "This week", "Last week", "Dec 1 – 7"
    func title(now: Date = .now, calendar: Calendar = .current) -> String {
        if interval.contains(now), now < interval.end { return String(localized: "This week") }
        if let before = calendar.date(byAdding: .weekOfYear, value: -1, to: now), before >= interval.start, before < interval.end {
            return String(localized: "Last week")
        }
        let last = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.end
        return (interval.start..<last).formatted(.interval.month(.abbreviated).day())
    }

    /// "Push Day, Leg Day × 2"
    var detail: String {
        guard !sessions.isEmpty else { return isBreak ? String(localized: "On a break") : String(localized: "No workouts") }
        var names: [String] = []
        var counts: [String: Int] = [:]
        for name in sessions.map(\.name) {
            if counts[name] == nil { names.append(name) }
            counts[name, default: 0] += 1
        }
        return names.map { name in
            let count = counts[name] ?? 1
            return count > 1 ? String(localized: "\(name) × \(count)") : name
        }
        .joined(separator: ", ")
    }

    /// The short name of its month over the first week that begins in it. The first is left out where the next would
    /// run into it.
    static func months(of weeks: [TrainingWeek], calendar: Calendar = .current) -> [String?] {
        let months = weeks.map { calendar.component(.month, from: $0.interval.start) }
        var isFirst = months.indices.map { $0 == 0 || months[$0] != months[$0 - 1] }
        if isFirst.dropFirst().prefix(2).contains(true) { isFirst[0] = false }
        return weeks.indices.map { isFirst[$0] ? weeks[$0].interval.start.formatted(.dateTime.month(.abbreviated)) : nil }
    }
}

/// The weeks as stacks of pieces. Tap one to read its workouts under it.
struct TrainingWeeksPlate: View {
    let weeks: [TrainingWeek]
    /// The weeks met in a row, where there are two or more.
    let streak: Int?
    /// Since someone's first workout, where that is fewer than are drawn.
    let weeksCounted: Int
    let picked: TrainingWeek?
    let onPick: (TrainingWeek) -> Void
    let onOpen: (TrainingWeek) -> Void

    private static let height: CGFloat = 80
    private static let piece: CGFloat = 13
    private static let gap: CGFloat = 3

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.s) {
                Figure(count.formatted(), unit: unit, font: .figureLarge, unitColor: .inkPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let streak {
                    Text("\(streak) in a row")
                        .plateFont(.detailStrong)
                        .foregroundStyle(.inkSecondary)
                        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
                        .accessibilityLabel("\(streak) weeks in a row")
                }
            }
            VStack(spacing: Spacing.xs) {
                stacks
                months
            }
            if let picked { row(picked) }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, PlateMetrics.padding)
        .padding(.bottom, picked == nil ? PlateMetrics.padding : Spacing.xs)
        .plateSurface()
        .vibrates(.selection, trigger: picked?.id)
    }

    private var count: Int { weeks.reduce(0) { $0 + $1.sessions.count } }

    private var unit: String {
        switch (count, weeksCounted) {
        case (1, 1): String(localized: "workout this week")
        case (_, 1): String(localized: "workouts this week")
        case (1, _): String(localized: "workout in \(weeksCounted) weeks")
        default: String(localized: "workouts in \(weeksCounted) weeks")
        }
    }

    private var stacks: some View {
        HStack(spacing: 0) {
            ForEach(Array(weeks.enumerated()), id: \.element.id) { index, week in
                Button { onPick(week) } label: {
                    stack(week)
                        .settles(index)
                        .padding(.horizontal, Self.gap)
                        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .bottom)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: week.title()))
                .accessibilityValue(Text(verbatim: week.isBreak ? String(localized: "On a break") : String(localized: "\(week.sessions.count) workouts")))
                .accessibilityAddTraits(week.id == picked?.id ? .isSelected : [])
            }
        }
        // The first and the last reach the edges of the words over them.
        .padding(.horizontal, -Self.gap)
    }

    @ViewBuilder
    private func stack(_ week: TrainingWeek) -> some View {
        let isPicked = week.id == picked?.id
        if week.sessions.isEmpty {
            if week.isBreak {
                Image(systemName: Symbol.away)
                    .plateFont(.noteStrong)
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .foregroundStyle(isPicked ? .inkPrimary : .inkSecondary)
            } else {
                Capsule().fill(isPicked ? Color.accentColor : .quietFill).frame(height: Spacing.xs)
            }
        } else {
            // A full week of two a day still fits.
            let count = CGFloat(week.sessions.count)
            let piece = min(Self.piece, (Self.height - Self.gap * (count - 1)) / count)
            VStack(spacing: Self.gap) {
                ForEach(week.sessions.indices, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: piece * 0.4, style: .continuous)
                        .fill(isPicked ? Color.accentColor : .doneMark)
                        .frame(height: max(piece, 1))
                }
            }
        }
    }

    private var months: some View {
        HStack(spacing: 0) {
            ForEach(Array(TrainingWeek.months(of: weeks).enumerated()), id: \.offset) { _, name in
                Text(verbatim: name ?? "")
                    .plateFont(.noteStrong)
                    .foregroundStyle(.inkSecondary)
                    .fixedSize()
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func row(_ week: TrainingWeek) -> some View {
        if week.sessions.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: week.title()).plateFont(.plateTitle)
                Text(verbatim: week.detail).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.action, alignment: .leading)
            .accessibilityElement(children: .combine)
        } else {
            TapRow(title: week.title(), detail: week.detail) { onOpen(week) }
        }
    }
}

#Preview {
    let sessions = WorkoutSessionModel.mocks
    let weeks = TrainingWeek.all(of: sessions)
    ScrollView {
        TrainingWeeksPlate(weeks: weeks, streak: 14, weeksCounted: 13, picked: weeks.last, onPick: { _ in }, onOpen: { _ in })
        TrainingWeeksPlate(weeks: weeks, streak: nil, weeksCounted: 5, picked: weeks.first, onPick: { _ in }, onOpen: { _ in })
    }
    .padding()
    .background(Color.canvas)
}
