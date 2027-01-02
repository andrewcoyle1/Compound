//
//  RestCards.swift
//  Compound
//
//  Between two sets: the rest, how the last one went, and what comes next.
//

import SwiftUI

/// The rest, draining out of its card. It runs by the clock: a phone left in a pocket shows the right
/// time when it comes out.
struct RestCard: View {
    let title: String
    let startedAt: Date
    let endsAt: Date
    var isCompact = false
    var onAdd: (() -> Void)?
    var onTake: (() -> Void)?

    var body: some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title).plateFont(isCompact ? .detailStrong : .plateTitle)
                Text(timerInterval: startedAt...max(startedAt, endsAt), countsDown: true)
                    .plateFont(isCompact ? .figureLarge : .hero)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let onAdd, let onTake {
                VStack(spacing: Spacing.s) {
                    step("+15", label: "Add 15 seconds", action: onAdd)
                    step("−15", label: "Take off 15 seconds", action: onTake)
                }
            }
        }
        .padding(.horizontal, PlateMetrics.footPadding)
        .padding(.vertical, isCompact ? Spacing.s : Spacing.l)
        .foregroundStyle(.inkPrimary)
        .background { DrainingFill(startedAt: startedAt, endsAt: endsAt) }
        .background(Color.surface)
        .clipShape(.rect(cornerRadius: Radius.xl, style: .continuous))
    }

    private func step(_ title: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .plateFont(.action)
                .monospacedDigit()
                .padding(.horizontal, Spacing.l)
                .frame(minWidth: 76, minHeight: PlateMetrics.action)
                .background(Color.canvas, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.platePress)
        .accessibilityLabel(Text(label))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// Soft orange that sinks as the time goes, with a slow wave on top. With Reduce Motion it sinks flat,
/// a second at a time.
private struct DrainingFill: View {
    let startedAt: Date
    let endsAt: Date

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 1 / 30)) { context in
            Canvas { canvas, size in
                let total = max(1, endsAt.timeIntervalSince(startedAt))
                let left = min(max(endsAt.timeIntervalSince(context.date) / total, 0), 1)
                let top = size.height * (1 - left)
                let height: CGFloat = reduceMotion || left == 0 ? 0 : 4
                let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) / 4 * 2 * .pi
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height))
                for step in 0...40 {
                    let along = CGFloat(step) / 40
                    path.addLine(to: CGPoint(x: along * size.width, y: top + height * CGFloat(sin(Double(along) * 2 * .pi + phase))))
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.closeSubpath()
                canvas.fill(path, with: .color(.doneArea))
            }
        }
        .accessibilityHidden(true)
    }
}

/// How the last set went: its reps put right, how many more there were, or taken back.
struct LastSetCard: View {
    /// "Set 2, how did it go?"
    let title: String
    /// "60 kg", or all of its figures for a set that isn't counted in reps.
    let figure: String
    /// `nil` where there are no reps to correct.
    let reps: Int?
    let repsLeft: Int?
    /// Not asked of a warm-up.
    var asksRepsLeft = true
    /// "Best yet, up 2.5 kg", when it was.
    var record: String?
    /// It was logged a moment ago, so the record plays in.
    var isNew = false
    let onReps: (Int) -> Void
    let onRepsLeft: (Int) -> Void
    let onUndo: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text(verbatim: title).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                Spacer(minLength: Spacing.s)
                Button(action: onUndo) {
                    Label("Undo", systemImage: Symbol.undo)
                        .plateFont(.detailStrong)
                        .lineLimit(1)
                        // The question beside it wraps; one word can't.
                        .fixedSize()
                        .contentShape(.rect.inset(by: -Spacing.m))
                }
                .buttonStyle(.platePress)
                .accessibilityIdentifier("WorkoutTracker.undo")
            }
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s))
                : AnyLayout(HStackLayout(spacing: Spacing.s))
            layout {
                Text(verbatim: figure).plateFont(.figure).plateLines(1).minimumScaleFactor(0.7)
                    .popsIn(isNew && record != nil)
                if let reps {
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    HStack(spacing: Spacing.s) {
                        Button("One rep fewer", systemImage: Symbol.decrease) { onReps(-1) }
                            .disabled(reps <= 1)
                        Figure("\(reps)", unit: String(localized: "reps"), font: .figure)
                            .frame(minWidth: 72)
                        Button("One rep more", systemImage: Symbol.add) { onReps(1) }
                    }
                    .buttonStyle(PlateRoundStyle(size: PlateMetrics.target))
                }
            }
            if let record { RecordPill(text: record, isNew: isNew) }
            if reps != nil, asksRepsLeft {
                Text("Could have done this many more").plateFont(.noteStrong).foregroundStyle(.inkSecondary)
                HStack(spacing: Spacing.xs) {
                    ForEach(0..<5) { count in
                        Button { onRepsLeft(count) } label: {
                            Text(verbatim: count == 4 ? "4+" : "\(count)")
                        }
                        .buttonStyle(PickStyle(isPicked: repsLeft == count, isWide: true, isOnCanvas: false))
                        .accessibilityLabel(count == 4 ? Text("4 or more left") : Text("\(count) left"))
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
        }
        .foregroundStyle(.inkPrimary)
        .padding(PlateMetrics.padding)
        .plateSurface()
    }
}

/// The set that comes next, and how its weight goes on. A tap opens its rulers.
struct NextSetCard: View {
    let title: String
    let figure: String
    let loading: StageLoading?
    let onChange: () -> Void

    var body: some View {
        Button(action: onChange) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.xs) {
                    Text(verbatim: title).plateFont(.detailStrong)
                    Spacer(minLength: Spacing.s)
                    Text("change").plateFont(.detail).foregroundStyle(.inkSecondary)
                    Image(systemName: "chevron.right").plateFont(.note).foregroundStyle(.inkSecondary)
                }
                AdaptiveStack(spacing: Spacing.m) {
                    Text(verbatim: figure)
                        .plateFont(.footFigure)
                        .plateLines(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let loading {
                        VStack(spacing: Spacing.xs) {
                            if !loading.plates.isEmpty { BarbellPicture(plates: loading.plates) }
                            Text(verbatim: loading.text).plateFont(.noteStrong).foregroundStyle(.inkSecondary)
                        }
                    }
                }
            }
            .padding(PlateMetrics.padding)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens its figures")
        .accessibilityIdentifier("WorkoutTracker.nextSet")
    }
}

/// The exercise that comes next.
struct NextExerciseCard: View {
    let title: String
    let name: String
    let detail: String
    let imageName: String?
    var exerciseId: String?
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: Spacing.m) {
                LoggedExerciseArt(imageName: imageName, exerciseId: exerciseId).frame(width: 84, height: 84)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: title).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                    Text(verbatim: name).plateFont(.title).plateLines(2).minimumScaleFactor(0.8)
                    Text(verbatim: detail).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(PlateMetrics.padding)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("WorkoutTracker.nextExercise")
    }
}

/// A bar with its plates on, both sides, larger for heavier.
struct BarbellPicture: View {
    /// One sleeve's plates, heaviest first.
    let plates: [Double]

    var body: some View {
        Canvas { context, size in
            let middle = size.height / 2
            let bar = CGRect(x: 0, y: middle - 2, width: size.width, height: 4)
            context.fill(Path(roundedRect: bar, cornerRadius: 2), with: .color(.inkTertiary))
            let heaviest = plates.max() ?? 1
            let room = size.width * 0.32
            let width = min(12, room / CGFloat(max(plates.count, 1)) - 2)
            for (index, plate) in plates.enumerated() {
                let height = size.height * (0.45 + 0.55 * CGFloat(plate / heaviest))
                let out = room - CGFloat(index) * (width + 2)
                for left in [out - width, size.width - out] {
                    let rect = CGRect(x: left, y: middle - height / 2, width: width, height: height)
                    context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(.inkPrimary))
                }
            }
        }
        .frame(width: 104, height: 42)
        .accessibilityHidden(true)
    }
}

#Preview("Between sets") {
    ScrollView {
        VStack(spacing: Spacing.s) {
            RestCard(title: "Rest", startedAt: .now, endsAt: .now.addingTimeInterval(106), onAdd: { }, onTake: { })
            LastSetCard(title: "Set 2, how did it go?", figure: "60 kg", reps: 10, repsLeft: 2, onReps: { _ in }, onRepsLeft: { _ in }, onUndo: { })
            LastSetCard(
                title: "Set 3, how did it go?", figure: "62.5 kg", reps: 10, repsLeft: 2, record: "Best yet, up 2.5 kg", isNew: true,
                onReps: { _ in }, onRepsLeft: { _ in }, onUndo: { }
            )
            NextSetCard(title: "Next, set 3", figure: "60 kg × 10", loading: StageLoading(text: "20 a side", plates: [15, 5], isPlates: true), onChange: { })
            NextExerciseCard(title: "Next exercise", name: "Lat Pulldown", detail: "55 kg × 10", imageName: nil, onOpen: { })
        }
        .padding()
    }
    .background(Color.canvas)
}
