//
//  WeekPlateBar.swift
//  Compound
//

import SwiftUI

/// The week as plates on one bar: one for each workout, smaller for a ten-minute one, hollow for one still to
/// do. At the goal a collar holds them on. `isNew` is the plate that was just earned: black, and it slides on.
struct WeekPlateBar: View {

    struct Plate: Equatable {
        var isShort = false
        var isNew = false
    }

    let plates: [Plate]
    let goal: Int
    var isLarge = false
    /// All of it in words: "2 of 3 workouts".
    let spoken: String

    /// When the last of `LittleWin.weekDone` sounds.
    static let lastNote = 0.92

    private struct Metrics {
        let height: CGFloat
        let whole: CGFloat
        let short: CGFloat
        let widest: CGFloat
        let bar: CGFloat
        let collar: CGSize
        let before: CGFloat
        let radius: CGFloat

        static let small = Metrics(
            height: 84, whole: 72, short: 42, widest: 52, bar: 9, collar: CGSize(width: 10, height: 24), before: 20, radius: 9
        )
        static let large = Metrics(
            height: 212, whole: 168, short: 96, widest: 66, bar: 14, collar: CGSize(width: 15, height: 44), before: 36, radius: 12
        )
        static let gap: CGFloat = 5
        /// How far the new one comes along the bar.
        static let travel: CGFloat = 120
        /// On the notes of `LittleWin.weekDone`.
        static let collarDelay = 0.24
        static let ripple = 0.6
        static let rippleStep = 0.08
    }

    /// The plate that was just earned filled the bar: a collar goes on after it, and then they all jump.
    private var justFilled: Bool { isLarge && plates.count == goal && plates.contains(where: \.isNew) }

    private var metrics: Metrics { isLarge ? .large : .small }

    var body: some View {
        HStack(spacing: Metrics.gap) {
            collar.padding(.leading, metrics.before)
            ForEach(0..<max(goal, plates.count), id: \.self) { place in
                face(place < plates.count ? plates[place] : nil)
                    .hops(justFilled, after: Metrics.ripple + Double(place) * Metrics.rippleStep)
            }
            if plates.count >= goal { collar.entersStage(from: isLarge ? Metrics.travel : 0, after: justFilled ? Metrics.collarDelay : 0) }
            Spacer(minLength: Spacing.m)
        }
        .frame(height: metrics.height)
        .background { Capsule().fill(.inkTertiary).frame(height: metrics.bar) }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .reducedMotionAnimation(.plate, value: plates)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    private var collar: some View {
        RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
            .fill(.inkSecondary)
            .frame(width: metrics.collar.width, height: metrics.collar.height)
    }

    @ViewBuilder
    private func face(_ plate: Plate?) -> some View {
        let isShort = plate?.isShort == true
        let isNew = plate?.isNew == true
        let shape = RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)
        let drawn = Color.clear
            .frame(maxWidth: metrics.widest)
            .frame(height: isShort ? metrics.short : metrics.whole)
            .background {
                if plate == nil {
                    DashedOutline(radius: metrics.radius)
                } else if isNew {
                    shape.fill(.tint)
                } else {
                    // Solid under the soft orange, so that the bar doesn't show through it.
                    shape.fill(Color.surface).overlay { shape.fill(Color.doneArea) }
                }
            }
            .overlay {
                if isShort {
                    Text(TrainingHabit.shortMinutes, format: .number)
                        .plateFont(.figureMini)
                        .foregroundStyle(isNew ? Color.onAccent : .inkPrimary)
                }
            }
        if isNew { drawn.entersStage(from: Metrics.travel) } else { drawn }
    }
}

extension WeekPlateBar.Plate {
    /// The week's workouts in the order they were done. `new` is the one just finished.
    static func plates(
        of sessions: [WorkoutSessionModel], inWeekOf date: Date, new: String? = nil, calendar: Calendar = .current
    ) -> [WeekPlateBar.Plate] {
        let week = calendar.weekRange(of: date)
        return sessions
            .filter { week.contains($0.dateCreated) && $0.isFinishedWorkout }
            .sorted { $0.dateCreated < $1.dateCreated }
            .map { WeekPlateBar.Plate(isShort: $0.isShort == true, isNew: $0.id == new) }
    }
}

#Preview {
    VStack(spacing: Spacing.xl) {
        WeekPlateBar(plates: [.init(), .init(isShort: true)], goal: 3, spoken: "2 of 3 workouts")
        WeekPlateBar(plates: [.init(), .init(isShort: true), .init(isNew: true)], goal: 3, isLarge: true, spoken: "3 of 3 workouts")
        WeekPlateBar(plates: Array(repeating: .init(), count: 7), goal: 4, spoken: "7 of 4 workouts")
    }
    .padding()
    .background(Color.canvas)
}
