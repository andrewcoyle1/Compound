//
//  PlanSessionPieces.swift
//  Compound
//

import SwiftUI

/// One session of a week: its day, what it is, and how long. Soft orange with a check once it is done.
struct PlanSessionRow: View {
    let planned: PlanMatches.Planned
    let workout: PlanWorkout?
    let thresholds: PlanThresholds
    let wording: PlanWording
    /// The day is said once for everything on it.
    let showsDay: Bool
    /// Nil for a lift, which the program opens.
    var action: (() -> Void)?

    static let dayWidth: CGFloat = 38

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var session: PlanSession { planned.session }
    private var isDone: Bool { planned.done != nil }
    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        if let action {
            Button(action: action) { face }.buttonStyle(.platePress)
        } else {
            face
        }
    }

    private var face: some View {
        HStack(spacing: Spacing.m) {
            if !isLarge { day.frame(width: Self.dayWidth, alignment: .leading) }
            Image(systemName: isDone ? Symbol.selected : session.kind.symbol)
                .plateFont(.detailStrong)
                .foregroundStyle(isDone ? Color.onDone : .inkPrimary)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: ControlSize.thumbnail, height: ControlSize.thumbnail)
                .background(isDone ? Color.doneMark : .quietFill, in: .circle)
            AdaptiveStack(spacing: Spacing.s) {
                VStack(alignment: .leading, spacing: 0) {
                    if isLarge { day }
                    Text(verbatim: wording.name(session, workout)).plateFont(.plateTitle)
                    Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary).plateLines(1)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: wording.length(session.minutes)).plateFont(.figureMini)
            }
        }
        .opacity(planned.isSkipped && !isDone ? PlateMetrics.leftOut : 1)
        .padding(.vertical, Spacing.s)
        .frame(minHeight: PlateMetrics.actionWide)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityAddTraits(action == nil ? [] : .isButton)
    }

    private var day: some View {
        Text(verbatim: showsDay || isLarge ? wording.shortWeekday(session.day) : "")
            .plateFont(.detailStrong)
            .foregroundStyle(.inkSecondary)
            .minimumScaleFactor(0.7)
            .lineLimit(1)
    }

    private var detail: String {
        if planned.isSkipped, !isDone { return String(localized: "Left out") }
        return wording.line(session, workout, thresholds)
    }

    private var spoken: String {
        var words = [wording.weekday(session.day), wording.name(session, workout), detail, wording.spoken(session.minutes)]
        if isDone { words.append(String(localized: "Done")) }
        return words.joined(separator: ", ")
    }
}

/// How hard each part of a workout is, in order: taller is harder.
struct WorkoutShape: View {
    let workout: PlanWorkout

    private static let height: CGFloat = 108

    private var steps: [PlanWorkoutStep] {
        workout.parts.flatMap { part in (0..<part.repeat).flatMap { _ in part.steps } }
    }

    var body: some View {
        let steps = steps
        let total = max(steps.reduce(0) { $0 + $1.minutes }, 1)
        GeometryReader { space in
            let room = space.size.width - Spacing.xxs * CGFloat(max(steps.count - 1, 0))
            HStack(alignment: .bottom, spacing: Spacing.xxs) {
                ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                    RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                        .fill(Self.color(step.zone))
                        .frame(width: max(0, room * CGFloat(step.minutes) / CGFloat(total)), height: Self.height * Self.share(step.zone))
                }
            }
            .frame(height: Self.height, alignment: .bottom)
        }
        .frame(height: Self.height)
        // The steps under it say the same in words.
        .accessibilityHidden(true)
    }

    private static func color(_ zone: PlanZone) -> Color {
        switch zone {
        case .one, .two: .quietFill
        case .three: .doneMark
        case .four, .five: .accentColor
        }
    }

    private static func share(_ zone: PlanZone) -> CGFloat {
        switch zone {
        case .one: 0.31
        case .two: 0.48
        case .three: 0.65
        case .four: 0.83
        case .five: 1
        }
    }
}

/// A figure with a step either way. A tap on the figure types it.
struct PlanStepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let unit: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: Spacing.s) {
            Button("Less", systemImage: Symbol.decrease) { change(-step) }.disabled(value <= range.lowerBound)
            VStack(spacing: 0) {
                AutoSelectNumberField(prompt: "0", value: typed, alignment: .center)
                    .textFieldStyle(.plain)
                    .plateFont(.figureHuge)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .accessibilityHidden(true)
                Text(verbatim: unit).plateFont(.detail).foregroundStyle(.inkSecondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            Button("More", systemImage: Symbol.add) { change(step) }.disabled(value >= range.upperBound)
        }
        .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide))
        .buttonRepeatBehavior(.enabled)
        .padding(Spacing.l)
        .plateSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: "\(value) \(unit)"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: change(step)
            case .decrement: change(-step)
            @unknown default: break
            }
        }
        .sensoryFeedback(.selection, trigger: value)
    }

    private var typed: Binding<Double?> {
        Binding {
            Double(value)
        } set: { new in
            guard let new, new.isFinite else { return }
            value = min(max(Int(min(new, Double(range.upperBound)).rounded()), 0), range.upperBound)
        }
    }

    private func change(_ amount: Int) {
        // To the next whole step, where the figure started or was typed between two.
        let next = amount > 0 ? (value / step + 1) * step : (value - 1) / step * step
        value = min(max(next, range.lowerBound), range.upperBound)
    }
}

/// The week's hours so far, over its days.
struct WeekHoursTitle: View {
    let content: RacePlanWeek
    let wording: PlanWording

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(verbatim: wording.hours(content.matches.doneMinutes)).plateFont(.figureHuge)
                Text("of \(wording.hours(content.plannedMinutes)) hours").plateFont(.title)
            }
            Text(verbatim: "\(wording.date(content.week.week.monday)), \(content.week.week.phaseTitle)")
                .plateFont(.detailStrong)
                .foregroundStyle(.inkSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ScrollView {
        VStack {
            if let plan = RacePlan(.mock), let week = plan.week(of: "2027-03-10") {
                let content = RacePlanWeek(week, of: plan, record: nil, sessions: [])
                WeekHoursTitle(content: content, wording: PlanWording())
                PlateRows {
                    ForEach(content.matches.planned) { planned in
                        PlanSessionRow(
                            planned: planned, workout: content.workouts[planned.index], thresholds: PlanThresholds(ftp: 200),
                            wording: PlanWording(), showsDay: true
                        )
                    }
                }
                if let workout = content.workouts.values.first(where: { $0.name == .threshold }) { WorkoutShape(workout: workout) }
            }
        }
        .padding()
    }
    .background(Color.canvas)
}
