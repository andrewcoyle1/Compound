//
//  TrackerSheets.swift
//  Compound
//
//  What opens over the workout: adding a set, everything else, and the three questions it asks.
//

import SwiftUI

/// A small card of a sheet: a symbol, what it does, and what it is now.
private struct SheetTile: View {
    let title: LocalizedStringKey
    var detail: String?
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: symbol).plateFont(.action).frame(minHeight: 26)
                Spacer(minLength: Spacing.s)
                Text(title).plateFont(.detailStrong)
                if let detail {
                    Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary)
                }
            }
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .leading)
            .padding(PlateMetrics.padding)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
    }
}

private struct SheetFrame<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.xl)
                .padding(.bottom, Spacing.l)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// "+": one more of any kind of set, and what the next one is.
struct AddSetSheet: View {
    enum Choice {
        case set
        case warmup
        case drop
        case mini
        case toFailure
        case sides
    }

    let exerciseName: String
    /// "60 kg × 10", which one more set copies.
    let last: String?
    let canAddWarmup: Bool
    /// The set a drop or mini-sets go under: "after set 2".
    let extended: String?
    let isToFailure: Bool
    /// `nil` for an exercise that isn't done a side at a time.
    let isSplit: Bool?
    /// "Set 2 is", with the kind it has; `nil` when there is no set to say it of.
    let kindTitle: String?
    let kind: SetKind
    let onChoice: (Choice) -> Void
    let onKind: (SetKind) -> Void

    private static let kinds: [SetKind] = [.standard, .partials, .stretch, .hold]

    var body: some View {
        SheetFrame {
            Text("Add to \(exerciseName)").plateFont(.title).accessibilityAddTraits(.isHeader)
            PlateGrid(columns: 3) {
                SheetTile(title: "Set", detail: last.map { String(localized: "\($0) again") }, symbol: Symbol.add) { onChoice(.set) }
                if canAddWarmup {
                    SheetTile(title: "Warm-Up", detail: String(localized: "goes first"), symbol: Symbol.warmup) { onChoice(.warmup) }
                }
                if let extended {
                    SheetTile(title: "Drop", detail: String(localized: "lighter, \(extended)"), symbol: Symbol.dropSet) { onChoice(.drop) }
                    SheetTile(title: "Mini-Set", detail: String(localized: "a few breaths, \(extended)"), symbol: Symbol.miniSets) { onChoice(.mini) }
                }
                if kindTitle != nil {
                    SheetTile(
                        title: "To Failure",
                        detail: isToFailure ? String(localized: "on, tap to turn off") : String(localized: "as many as you can"),
                        symbol: Symbol.toFailure
                    ) { onChoice(.toFailure) }
                }
                if let isSplit {
                    SheetTile(
                        title: "Left and Right",
                        detail: isSplit ? String(localized: "on, tap to join them") : String(localized: "one at a time"),
                        symbol: Symbol.splitSides
                    ) { onChoice(.sides) }
                }
            }
            if let kindTitle {
                Text(verbatim: kindTitle).plateFont(.title).accessibilityAddTraits(.isHeader)
                PlateGrid(columns: 4) {
                    ForEach(Self.kinds, id: \.self) { choice in
                        Button(choice.pieceName ?? String(localized: "Normal")) { onKind(choice) }
                            .buttonStyle(PickStyle(isPicked: choice == kind, isWide: true))
                    }
                }
            }
        }
    }
}

/// "…": everything else, for the exercise and for the workout.
struct MoreSheet: View {
    enum Choice {
        case swap
        case doLater
        case superset
        case plates
        case equipment
        case note
        case targets
        case rest
        case units
        case video
        case exerciseSettings
        case pause
        case gym
        case workoutNote
        case workoutSettings
        case finish
        case discard
    }

    struct Tile: Identifiable, Equatable {
        let choice: Choice
        var detail: String?

        var id: Choice { choice }
    }

    /// `nil` for a workout with nothing in it.
    let exerciseName: String?
    let exerciseTiles: [Tile]
    let workoutTiles: [Tile]
    let isPaused: Bool
    let isInSuperset: Bool
    let onChoice: (Choice) -> Void

    var body: some View {
        SheetFrame {
            if let exerciseName {
                Text(verbatim: exerciseName).plateFont(.title).accessibilityAddTraits(.isHeader)
                grid(exerciseTiles)
            }
            Text("Workout").plateFont(.title).accessibilityAddTraits(.isHeader)
            grid(workoutTiles)
            Button("Discard Workout", systemImage: Symbol.delete, role: .destructive) { onChoice(.discard) }
                .buttonStyle(PlateCanvasStyle())
        }
    }

    private func grid(_ tiles: [Tile]) -> some View {
        PlateGrid(columns: 3) {
            ForEach(tiles) { tile in
                SheetTile(title: title(of: tile.choice), detail: tile.detail, symbol: symbol(of: tile.choice)) { onChoice(tile.choice) }
            }
        }
    }

    private static let titles: [Choice: LocalizedStringKey] = [
        .swap: "Swap", .doLater: "Do Later", .superset: "Superset", .plates: "Plates", .equipment: "Equipment", .note: "Note",
        .targets: "Targets", .rest: "Rest", .units: "Units", .video: "Video", .exerciseSettings: "Settings", .pause: "Pause",
        .gym: "Gym", .workoutNote: "Note", .workoutSettings: "Settings", .finish: "Finish", .discard: "Discard"
    ]

    private static let symbols: [Choice: String] = [
        .swap: Symbol.swap, .doLater: Symbol.doLater, .superset: Symbol.superset, .plates: Symbol.plateCalculator,
        .equipment: Symbol.equipment, .note: Symbol.note, .targets: Symbol.goal, .rest: Symbol.rest, .units: Symbol.scaleWeight,
        .video: Symbol.video, .exerciseSettings: Symbol.settings, .pause: Symbol.pause, .gym: Symbol.gym, .workoutNote: Symbol.note,
        .workoutSettings: Symbol.settings, .finish: Symbol.finish, .discard: Symbol.delete
    ]

    private func title(of choice: Choice) -> LocalizedStringKey {
        switch choice {
        case .pause where isPaused: "Resume"
        case .superset where isInSuperset: "Leave Superset"
        default: Self.titles[choice] ?? ""
        }
    }

    private func symbol(of choice: Choice) -> String {
        choice == .pause && isPaused ? Symbol.start : Self.symbols[choice] ?? Symbol.more
    }
}

/// Finishing with sets left, which are left out.
struct FinishSheet: View {
    let unfinished: [UnfinishedExercise]
    let onFinish: () -> Void
    let onKeepGoing: () -> Void

    var body: some View {
        let sets = unfinished.reduce(0) { $0 + $1.sets }
        SheetFrame {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("\(sets) sets left").plateFont(.footFigure)
                Text("Finish now and they’re left out. Everything you logged is kept.")
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
            ForEach(unfinished) { item in
                HStack(spacing: Spacing.m) {
                    ExerciseArt(imageName: item.exercise.imageName).frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: item.exercise.name).plateFont(.plateTitle)
                        Text("\(item.sets) sets left").plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(Spacing.s)
                .plateSurface()
                .accessibilityElement(children: .combine)
            }
        }
        .safeAreaInset(edge: .bottom) {
            SheetFoot(quiet: String(localized: "Finish Now"), onQuiet: onFinish, onKeepGoing: onKeepGoing)
        }
    }
}

/// Nothing logged for over an hour.
struct StillTrainingSheet: View {
    let lastSet: Date
    let onFinish: () -> Void
    let onKeepGoing: () -> Void

    var body: some View {
        let time = lastSet.formatted(date: .omitted, time: .shortened)
        SheetFrame {
            Text("Still training?").plateFont(.footFigure)
            Text("Your last set was at \(time), over an hour ago.").plateFont(.body).foregroundStyle(.inkSecondary)
        }
        .safeAreaInset(edge: .bottom) {
            SheetFoot(quiet: String(localized: "Finish It at \(time)"), onQuiet: onFinish, onKeepGoing: onKeepGoing)
        }
    }
}

private struct SheetFoot: View {
    let quiet: String
    let onQuiet: () -> Void
    let onKeepGoing: () -> Void

    var body: some View {
        VStack(spacing: Spacing.m) {
            Button(quiet, systemImage: Symbol.finish, action: onQuiet).buttonStyle(PlateCanvasStyle())
            Button("Keep Going", systemImage: Symbol.start, action: onKeepGoing).buttonStyle(.platePrimaryWide)
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
    }
}

/// Another exercise for the sets still to do. What is logged stays where it was done.
struct SwapSheet: View {
    let exerciseName: String
    let setsLeft: Int
    let keptSets: Int
    let choices: [UsualExercise]
    let onSwap: (ExerciseModel) -> Void
    let onSearch: () -> Void

    @State private var pickedId: String?

    private var picked: UsualExercise? { choices.first { $0.id == pickedId } ?? choices.first }

    var body: some View {
        SheetFrame {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Swap \(exerciseName)").plateFont(.title).accessibilityAddTraits(.isHeader)
                if setsLeft > 0 {
                    Text("for the \(setsLeft) sets you have left").plateFont(.body).foregroundStyle(.inkSecondary)
                }
            }
            PlateGrid {
                ForEach(choices) { choice in card(choice) }
            }
            if keptSets > 0 {
                Text("Your \(keptSets) sets stay with \(exerciseName).").plateFont(.body).foregroundStyle(.inkSecondary)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.m) {
                Button("Look for Another", systemImage: Symbol.search, action: onSearch).buttonStyle(PlateCanvasStyle())
                if let picked {
                    Button("Swap In \(picked.model.name)", systemImage: Symbol.swap) { onSwap(picked.model) }
                        .buttonStyle(.platePrimaryWide)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
    }

    private func card(_ choice: UsualExercise) -> some View {
        let isPicked = choice.id == picked?.id
        return Button { pickedId = choice.id } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ExerciseArt(imageName: Constants.exerciseImageName(for: choice.model))
                    .padding(Spacing.xs)
                    .frame(width: 60, height: 60)
                    // The drawing is black and gray, so it keeps a light plate on black.
                    .background(Color.surface, in: .rect(cornerRadius: PlateMetrics.keyRadius, style: .continuous))
                Spacer(minLength: 0)
                Text(verbatim: choice.model.name).plateFont(.plateTitle).lineLimit(2).multilineTextAlignment(.leading)
                if let last = choice.last { Text("last \(last)").plateFont(.detailStrong).lineLimit(1).minimumScaleFactor(0.6) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(PlateMetrics.padding)
            .plateSurface(isPicked ? .picked : .surface)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}

/// Which exercise a set really was.
struct MoveSetSheet: View {
    /// "60 kg × 11".
    let figure: String
    let targets: [WorkoutExerciseModel]
    let onMove: (String) -> Void

    var body: some View {
        SheetFrame {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Which exercise was it?").plateFont(.title).accessibilityAddTraits(.isHeader)
                Text("\(figure) moves there and stays logged.").plateFont(.body).foregroundStyle(.inkSecondary)
            }
            ForEach(targets) { target in
                Button { onMove(target.id) } label: {
                    HStack(spacing: Spacing.m) {
                        ExerciseArt(imageName: target.imageName).frame(width: 52, height: 52)
                        Text(verbatim: target.name).plateFont(.plateTitle).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(Spacing.s)
                    .plateSurface()
                }
                .buttonStyle(.platePress)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

#Preview("Add") {
    AddSetSheet(
        exerciseName: "T-Bar Row", last: "60 kg × 10", canAddWarmup: true, extended: "after set 2", isToFailure: false,
        isSplit: false, kindTitle: "Set 2 is", kind: .standard, onChoice: { _ in }, onKind: { _ in }
    )
}

#Preview("Finish early") {
    FinishSheet(unfinished: [UnfinishedExercise(exercise: .mock, sets: 3)], onFinish: { }, onKeepGoing: { })
}

#Preview("Still training") {
    StillTrainingSheet(lastSet: .now.addingTimeInterval(-4000), onFinish: { }, onKeepGoing: { })
}
