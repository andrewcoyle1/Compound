//
//  FinishedWorkout.swift
//  Compound
//
//  A finished workout: what it came to, and each exercise with its sets. For its author every set is a
//  button that opens it to be put right.
//

import SwiftUI

/// One exercise of a finished workout.
struct FinishedExercisePlate: View {
    struct Row: Identifiable, Equatable {
        let id: String
        /// "80 × 8"
        let figures: String
        /// "Set 1, 80 kg × 8 reps"
        let spoken: String
        var isWarmup = false
        /// A drop or a mini-set, under the set it belongs to.
        var isSubSet = false
        /// "L", for one half of a pair.
        var side: String?
        /// The last fix was made here.
        var isFixed = false
    }

    enum Action {
        case addSet
        case wrongExercise
        case note
    }

    let name: String
    let imageName: String?
    var exerciseId: String?
    let note: String?
    let rows: [Row]
    /// Someone else's workout is read, not fixed.
    let canFix: Bool
    let onSet: (String) -> Void
    let onAction: (Action) -> Void

    private static let art: CGFloat = 48

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            header
            if let note, !note.isEmpty {
                Text(verbatim: note).plateFont(.note).foregroundStyle(.inkSecondary).lineLimit(3)
            }
            VStack(spacing: 0) {
                ForEach(rows) { row in line(row) }
            }
            .padding(.horizontal, -Spacing.s)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface()
    }

    @ViewBuilder
    private var header: some View {
        if canFix {
            Menu {
                Button("Add a Set", systemImage: Symbol.add) { onAction(.addSet) }
                Button("Wrong Exercise", systemImage: Symbol.swap) { onAction(.wrongExercise) }
                Button(note == nil ? "Add a Note" : "Change the Note", systemImage: Symbol.note) { onAction(.note) }
            } label: {
                title
            }
            .accessibilityLabel(Text(verbatim: name))
            .accessibilityHint("Adds a set or a note, or changes the exercise")
        } else {
            title.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        }
    }

    private var title: some View {
        HStack(alignment: .center, spacing: Spacing.xs) {
            Text(verbatim: name)
                .plateFont(.plateTitle)
                .plateLines(horizontalSizeClass == .regular ? 3 : 2)
                .multilineTextAlignment(.leading)
                .foregroundStyle(.inkPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            LoggedExerciseArt(imageName: imageName, exerciseId: exerciseId).frame(width: Self.art, height: Self.art)
        }
        .frame(minHeight: Self.art)
        .contentShape(.rect)
    }

    @ViewBuilder
    private func line(_ row: Row) -> some View {
        if canFix {
            Button { onSet(row.id) } label: { figures(row) }
                .buttonStyle(.platePress)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: row.spoken))
                .accessibilityHint("Double tap to fix")
                .accessibilityAddTraits(.isButton)
        } else {
            figures(row)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: row.spoken))
        }
    }

    private func figures(_ row: Row) -> some View {
        HStack(spacing: Spacing.xs) {
            if row.isWarmup {
                Image(systemName: Symbol.warmup).plateFont(.note).foregroundStyle(.inkSecondary)
            } else if row.isSubSet {
                Image(systemName: Symbol.subSet).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            Text(verbatim: row.figures)
                .plateFont(.figureSmall)
                .foregroundStyle(row.isWarmup ? .inkSecondary : .inkPrimary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let side = row.side {
                Text(verbatim: side).plateFont(.noteStrong).foregroundStyle(.inkSecondary)
            }
            Spacer(minLength: 0)
            if row.isFixed {
                Image(systemName: Symbol.selected).plateFont(.noteStrong)
            } else if canFix {
                Image(systemName: Symbol.edit).plateFont(.note).foregroundStyle(.inkSecondary)
            }
        }
        .padding(.horizontal, Spacing.s)
        .frame(minHeight: PlateMetrics.target)
        .background {
            if row.isFixed { RoundedRectangle(cornerRadius: Radius.m, style: .continuous).fill(.doneArea) }
        }
        .contentShape(.rect)
    }
}

/// The total, as large as the screen lets it be, and what the last fix did to it.
struct FinishedTotal: View {
    let figure: String
    let unit: String
    let detail: String
    /// It was finished just now.
    var isNew = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Figure(figure, unit: String(localized: "\(unit) lifted"), font: .figureHuge, unitColor: .inkPrimary)
                    .popsIn(isNew)
                    .burstsPlates(isNew, after: 0.28)
                Spacer(minLength: 0)
                MethodInfoButton(.tonnage, color: .inkSecondary)
            }
            Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary)
        }
        .accessibilityElement(children: .contain)
    }
}

#Preview("An exercise") {
    PlateGrid {
        FinishedExercisePlate(
            name: "Bench Press", imageName: nil, note: nil,
            rows: [
                .init(id: "0", figures: "40 × 10", spoken: "", isWarmup: true),
                .init(id: "1", figures: "80 × 6", spoken: "", isFixed: true),
                .init(id: "2", figures: "60 × 9", spoken: "", isSubSet: true),
                .init(id: "3", figures: "77.5 × 8", spoken: "")
            ],
            canFix: true, onSet: { _ in }, onAction: { _ in }
        )
        FinishedExercisePlate(
            name: "Incline Press", imageName: nil, note: "Bench at 30 degrees",
            rows: [.init(id: "1", figures: "50 × 10", spoken: "")],
            canFix: false, onSet: { _ in }, onAction: { _ in }
        )
    }
    .padding()
    .background(Color.canvas)
}
