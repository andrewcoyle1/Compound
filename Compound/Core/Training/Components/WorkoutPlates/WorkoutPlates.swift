//
//  WorkoutPlates.swift
//  Compound
//
//  A workout on the Training tab: the picked one big, the others small, three across.
//

import SwiftUI

/// One round of one workout, on its card.
struct RoundMark: Identifiable, Equatable {
    enum Kind: Equatable {
        /// With what was lifted, "6.1 t", where there was a weight.
        case done(lifted: String?)
        case next, skipped, easy, open
    }

    /// The round, from 1.
    let id: Int
    let kind: Kind
    /// The round on screen.
    var isShown = false
    /// Its workout has been started.
    var isUnderWay = false

    var spoken: String {
        let what: String
        switch kind {
        case .done(let lifted): what = lifted.map { String(localized: "done, \($0)") } ?? String(localized: "done")
        case .next where isUnderWay: what = String(localized: "under way")
        case .next: what = String(localized: "next")
        case .skipped: what = String(localized: "skipped")
        case .easy: what = String(localized: "easy round")
        case .open: what = String(localized: "to come")
        }
        return String(localized: "Round \(id), \(what)")
    }
}

/// What a workout trains most, with the sets each gets.
struct WorkoutMuscle: Identifiable, Equatable {
    let id: Muscles
    let sets: Double

    /// Its main muscles in full, those that only help soft.
    static func shades(of template: WorkoutTemplateModel) -> [Muscles: MuscleShade] {
        template.exercises.reduce(into: [:]) { shades, exercise in
            guard !exercise.setTargets.isEmpty else { return }
            for (muscle, role) in exercise.exercise.muscleGroups where shades[muscle] != .full {
                shades[muscle] = role == .primary ? .full : .soft
            }
        }
    }

    static func top(of template: WorkoutTemplateModel, limit: Int = 3) -> [WorkoutMuscle] {
        MuscleVolume.targetSummaries(exercises: template.exercises)
            .sorted { ($0.weightedTargetSets, $1.muscle.name) > ($1.weightedTargetSets, $0.muscle.name) }
            .prefix(limit)
            .map { WorkoutMuscle(id: $0.muscle, sets: $0.weightedTargetSets) }
    }
}

/// What a workout came to, short enough for a pill.
enum LiftedWeight {
    /// "6.1 t", or thousands of pounds, "13.4k". Nil when it was next to nothing.
    static func short(_ kilograms: Double, isPounds: Bool) -> String? {
        let thousands = (isPounds ? UnitConversion.kgToLbs(kilograms) : kilograms) / 1_000
        guard thousands >= 0.1 else { return nil }
        let figure = thousands.formatted(.number.precision(.fractionLength(1)))
        return isPounds ? "\(figure)k" : "\(figure)\u{00A0}t"
    }
}

extension WorkoutTemplateModel {
    /// The workout with the sets its round asks for, cut in an easy round. `round` is from 1.
    func trained(inRound round: Int?, isEasy: Bool) -> WorkoutTemplateModel {
        var template = round.map { asTrained(inRound: $0) } ?? self
        guard isEasy else { return template }
        for index in template.exercises.indices {
            let targets = template.exercises[index].setTargets
            guard !targets.isEmpty else { continue }
            template.exercises[index].setTargets = Array(targets.prefix(MesocycleDeload.setCount(from: targets.count)))
        }
        return template
    }
}

/// What a workout trains most: a bar shared between the muscles, with the sets each gets.
struct MuscleSplit: View {
    let muscles: [WorkoutMuscle]

    /// The most trained is the strongest.
    private static let shades = [1.0, 0.65, 0.35]

    var body: some View {
        let total = muscles.reduce(0) { $0 + $1.sets }
        VStack(alignment: .leading, spacing: Spacing.m) {
            if total > 0 {
                GeometryReader { geometry in
                    let width = geometry.size.width - Spacing.xxs * CGFloat(muscles.count - 1)
                    HStack(spacing: Spacing.xxs) {
                        ForEach(Array(muscles.enumerated()), id: \.element.id) { index, muscle in
                            Rectangle().fill(shade(index)).frame(width: max(0, width * muscle.sets / total))
                        }
                    }
                }
                .frame(height: PlateMetrics.padding)
                .clipShape(.capsule)
                .accessibilityHidden(true)
            }
            AdaptiveStack(spacing: Spacing.m) {
                ForEach(Array(muscles.enumerated()), id: \.element.id) { index, muscle in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(muscle.sets, format: .number.precision(.fractionLength(0...1))).plateFont(.figure)
                        HStack(spacing: Spacing.xs) {
                            Circle().fill(shade(index)).frame(width: Spacing.s, height: Spacing.s)
                            Text(verbatim: muscle.id.name).plateFont(.note).foregroundStyle(.inkSecondary).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(muscle.id.name), \(Format.sets(muscle.sets))"))
                }
            }
        }
    }

    private func shade(_ index: Int) -> Color {
        Color.doneMark.opacity(Self.shades[min(index, Self.shades.count - 1)])
    }
}

/// The big one: what it is, what it trains, and how it has gone each round.
struct BigWorkoutPlate<Middle: View>: View {
    /// "Next up"
    let label: String
    let name: String
    let picture: ExercisePicture
    var isRinged = false
    /// Done or skipped, so its picture steps back.
    var isPast = false
    var marks: [RoundMark] = []
    let action: () -> Void
    @ViewBuilder var middle: Middle

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private enum Metrics {
        static var art: CGSize { CGSize(width: 150, height: 132) }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.m) {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.m))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.s))
                layout {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(verbatim: label).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                        Text(verbatim: name)
                            .plateFont(.figureLarge)
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                            // Without it a short name shrinks where the card is tight for height.
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, Spacing.xs)
                        middle
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !picture.isEmpty {
                        ExerciseArt(imageName: picture.imageName, focus: picture.focus)
                            .frame(width: Metrics.art.width, height: Metrics.art.height)
                            .opacity(isPast ? PlateMetrics.leftOut : 1)
                    }
                }
                if !marks.isEmpty { RoundStrip(marks: marks) }
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.chartHeight, alignment: .topLeading)
            .plateSurface(.surface, isRinged: isRinged)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the workout")
    }
}

/// The three muscles a workout trains most.
struct WorkoutMuscleList: View {
    let muscles: [WorkoutMuscle]

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: Spacing.s, verticalSpacing: Spacing.xxs) {
            ForEach(muscles) { muscle in
                GridRow {
                    Text(muscle.sets, format: .number.precision(.fractionLength(0...1))).plateFont(.figureMini)
                    Text(verbatim: muscle.id.name).plateFont(.note).foregroundStyle(.inkSecondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(muscle.id.name), \(Format.sets(muscle.sets))"))
            }
        }
    }
}

/// Every round of one workout, in words while they fit.
private struct RoundStrip: View {
    let marks: [RoundMark]

    /// More than these and there is no room for words.
    private static let worded = 6
    private static let height: CGFloat = 28

    var body: some View {
        if marks.count > Self.worded {
            RoundPips(marks: marks)
        } else {
            HStack(spacing: Spacing.xs) {
                ForEach(marks) { mark in
                    face(mark)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .plateFont(.noteStrong)
                        .padding(.horizontal, Spacing.xs)
                        .frame(maxWidth: .infinity, minHeight: Self.height)
                        .foregroundStyle(mark.kind == .next ? Color.onAccent : isDone(mark) ? .inkPrimary : .inkSecondary)
                        .background(fill(mark), in: .capsule)
                        .overlay {
                            // The round on screen, when it isn't the one that comes next.
                            if mark.isShown, mark.kind != .next {
                                Capsule().inset(by: -Spacing.xxs).strokeBorder(.tint, lineWidth: PlateMetrics.ring)
                            }
                        }
                }
            }
            // They share the width, so they can only grow so far.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: marks.map(\.spoken).joined(separator: ". ")))
        }
    }

    private func isDone(_ mark: RoundMark) -> Bool {
        if case .done = mark.kind { return true }
        return false
    }

    private func fill(_ mark: RoundMark) -> Color {
        switch mark.kind {
        case .done: return .doneArea
        case .next: return .accentColor
        case .skipped, .easy, .open: return .quietFill
        }
    }

    @ViewBuilder
    private func face(_ mark: RoundMark) -> some View {
        switch mark.kind {
        case .done(let lifted?): Text(verbatim: lifted)
        case .done: Image(systemName: Symbol.selected)
        case .next where mark.isUnderWay: Text("Now")
        case .next: Text("Next")
        case .skipped: Image(systemName: Symbol.skip)
        case .easy: Text("Easy")
        case .open: Text(verbatim: "")
        }
    }
}

/// The same rounds as thin bars, for a small card.
struct RoundPips: View {
    let marks: [RoundMark]

    var body: some View {
        HStack(spacing: Spacing.xxs) {
            ForEach(marks) { mark in
                Capsule().fill(fill(mark)).frame(height: PlateMetrics.macroBar)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: String(localized: "\(done) of \(marks.count) rounds done")))
    }

    private var done: Int {
        marks.count { if case .done = $0.kind { true } else { false } }
    }

    private func fill(_ mark: RoundMark) -> Color {
        switch mark.kind {
        case .done: return .doneMark
        case .next: return .accentColor
        case .skipped, .easy, .open: return .quietFill
        }
    }
}

/// One of the others: its place, its picture and its name.
struct SmallWorkoutPlate<Foot: View>: View {
    enum Badge { case done, skipped }

    /// Its place in the round.
    var number: Int?
    let name: String
    let picture: ExercisePicture
    var badge: Badge?
    /// A rest day comes after it.
    var hasRestAfter = false
    var isRinged = false
    let action: () -> Void
    @ViewBuilder var foot: Foot

    private enum Metrics {
        static var badge: CGFloat { 22 }
        static var art: CGFloat { 56 }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.xs) {
                    if let number { Text(number, format: .number).plateFont(.figureMini).foregroundStyle(.inkSecondary) }
                    Spacer(minLength: 0)
                    if let badge { mark(badge) }
                    if hasRestAfter {
                        Image(systemName: Symbol.restDay)
                            .foregroundStyle(.inkSecondary)
                            .accessibilityLabel("Then a rest day")
                    }
                }
                .plateFont(.note)
                .frame(minHeight: Metrics.badge)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                ExerciseArt(imageName: picture.imageName, focus: picture.focus)
                    .frame(maxWidth: .infinity)
                    .frame(height: Metrics.art)
                    .opacity(badge == nil ? 1 : PlateMetrics.leftOut)
                Spacer(minLength: 0)
                Text(verbatim: name)
                    .plateFont(.noteStrong)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                foot
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(.surface, isRinged: isRinged)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Shows it above")
    }

    private func mark(_ badge: Badge) -> some View {
        Image(systemName: badge == .done ? Symbol.selected : Symbol.skip)
            .plateFont(.noteStrong)
            .frame(width: Metrics.badge, height: Metrics.badge)
            .background(badge == .done ? Color.doneArea : .quietFill, in: .circle)
            .accessibilityLabel(badge == .done ? Text("Done") : Text("Skipped"))
    }
}

/// A rest day that is a place of its own in the round. A tap says it was taken.
struct RestPlate: View {
    let isTaken: Bool
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.s) {
                Image(systemName: isTaken ? Symbol.selected : Symbol.restDay).plateFont(.title)
                Text("Rest").plateFont(.noteStrong)
            }
            .foregroundStyle(isTaken ? .inkPrimary : .inkSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(Spacing.m)
            .plateSurface(isTaken ? .done : .missing)
        }
        .buttonStyle(.platePress)
        .disabled(!isEnabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rest day")
        .accessibilityValue(isTaken ? Text("Taken") : Text("Not taken yet"))
        .accessibilityAddTraits(.isButton)
    }
}
