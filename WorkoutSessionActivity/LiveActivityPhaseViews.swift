//
//  LiveActivityPhaseViews.swift
//  WorkoutSessionActivity
//
//  What each `LiveActivityPhase` draws (spec: docs/specs/live-activity.md §3): a figure with one
//  button beside it, a bar, and a small line under that. The lock-screen banner and the Dynamic
//  Island's expanded region share it. Both are drawn white on black, whatever the appearance.
//

import SwiftUI
import WidgetKit
import AppIntents

#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)

// MARK: - Shared constants

enum LiveActivityLayout {
    /// The banner's content at the default text size, the same in every phase so it does not jump
    /// when a set is logged. With the 14-pt margins it is 156 pt of the 160 the system allows.
    static let contentHeight: CGFloat = 128
    static let pictureSize: CGFloat = 60
    static let buttonHeight: CGFloat = 44
    static let barHeight: CGFloat = 6
    /// The largest text size taken. The small line goes from this size up (see `isRoomy`), which
    /// is what keeps the taller figure inside the 160 pt.
    static let maxDynamicTypeSize = DynamicTypeSize.accessibility1
}

extension Color {
    /// The accent, for what is done and for a rest's countdown.
    static let activityMark = Color.orange
    static let activityTrack = Color.white.opacity(0.2)
    static let activityQuiet = Color.white.opacity(0.62)
}

// MARK: - Phase content

/// `.ended` draws its summary here too; the island passes `showsEnded: false` because it is
/// dismissed when the workout ends.
struct LiveActivityPhaseContent: View {

    let phase: LiveActivityPhase
    let state: WorkoutActivityAttributes.ContentState
    let workoutName: String
    var showsEnded: Bool = true
    /// In the island, whose content starts below the camera and so has less height than the banner.
    var isCompact = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Whether the lines that only add detail fit.
    private var isRoomy: Bool { !dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case let .ready(target, position):
            setStage(target: target, position: position, isRestOver: false)
        case let .restOver(next):
            setStage(target: next, position: LiveActivityPhase.position(state), isRestOver: true)
        case let .resting(until, next, logged, nextExerciseName):
            restStage(until: until, next: next, logged: logged, nextExerciseName: nextExerciseName)
        case let .breathing(until, next, position):
            breathStage(until: until, next: next, position: position)
        case .allSetsDone:
            doneStage
        case .paused, .unknown:
            pausedStage
        case let .ended(summary):
            if showsEnded { endedStage(summary) }
        }
    }

    private func stage(
        @ViewBuilder top: () -> some View,
        @ViewBuilder bar: () -> some View,
        @ViewBuilder foot: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) { top() }
            Spacer(minLength: isCompact ? 6 : 8)
            bar()
            HStack(spacing: 8) { foot() }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.activityQuiet)
                .padding(.top, isCompact ? 4 : 6)
        }
    }

    private var pictureSize: CGFloat { isCompact ? 48 : LiveActivityLayout.pictureSize }

    // MARK: Stages

    private func setStage(target: LiveActivitySetTarget, position: SetPosition, isRestOver: Bool) -> some View {
        let label = target.label(weightUnit: state.weightUnit)
        return stage {
            ExercisePicture(imageName: state.currentExerciseImageName, size: pictureSize)
            VStack(alignment: .leading, spacing: 0) {
                // Which set it is stands under the bar, where the name leaves no room for it.
                Text(verbatim: label == nil ? position.label : state.currentExerciseName ?? workoutName)
                    .stageDetail()
                    .minimumScaleFactor(0.75)
                Text(label ?? state.currentExerciseName ?? workoutName)
                    .stageFigure()
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button(intent: CompleteSetIntent()) {
                Label("Done", systemImage: "checkmark")
            }
            .buttonStyle(ActivityPillStyle())
            .accessibilityLabel("Complete Set")
            // A set the app would refuse (no reps, no time) is entered in the app instead.
            .disabled(state.targetSetId == nil || state.isProcessingIntent || !state.canComplete)
        } bar: {
            WorkoutBar(state: state)
        } foot: {
            if isRoomy {
                if label == nil { setCount } else { Text(position.label).lineLimit(1) }
                if let kind = state.targetKind { KindLabel(kind: kind) }
                Spacer(minLength: 0)
                if isRestOver {
                    Text("Rest over").foregroundStyle(Color.activityMark)
                } else {
                    WorkoutClock(startsAt: state.clockStartsAt)
                }
            }
        }
    }

    private func restStage(until: Date, next: LiveActivitySetTarget?, logged: LoggedSet?, nextExerciseName: String?) -> some View {
        stage {
            VStack(alignment: .leading, spacing: 0) {
                if isRoomy, !isCompact { Text("Rest").stageDetail() }
                RestCountdown(until: until, isCompact: isCompact)
            }
            Spacer(minLength: 0)
            Button(intent: AdjustRestTimerIntent(adjustment: 15)) {
                Text(verbatim: "+15")
            }
            .buttonStyle(ActivityPillStyle(isQuiet: true))
            .accessibilityLabel("Add 15 seconds")
            .disabled(state.isProcessingIntent)
            skipButton
        } bar: {
            RestBar(since: state.restStartedAt, until: until, countsDown: true)
        } foot: {
            nextLine(next, exerciseName: nextExerciseName)
            Spacer(minLength: 0)
            // A set timed or measured has no reps to correct.
            if let reps = logged?.reps {
                correction(reps: reps)
            }
        }
    }

    /// The short breath before a drop or mini-set, seconds long by design: the bar fills as it
    /// passes, and there is nothing to add to it.
    private func breathStage(until: Date, next: LiveActivitySetTarget?, position: SetPosition) -> some View {
        stage {
            VStack(alignment: .leading, spacing: 0) {
                Text("Breathe").stageDetail()
                Text(next?.label(weightUnit: state.weightUnit) ?? state.currentExerciseName ?? workoutName)
                    .stageFigure()
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            skipButton
        } bar: {
            RestBar(since: state.restStartedAt, until: until, countsDown: false)
        } foot: {
            if isRoomy {
                Text(position.label)
                if let kind = state.targetKind { KindLabel(kind: kind) }
            }
        }
    }

    private var doneStage: some View {
        stage {
            DoneMark(size: pictureSize)
            VStack(alignment: .leading, spacing: 0) {
                if let volume = state.volumeKg, volume > 0 {
                    Text("Every set done").stageDetail()
                    Text(LiveActivitySummaryFormat.volume(volume, unit: state.weightUnit)).stageFigure()
                } else {
                    Text(verbatim: workoutName).stageDetail()
                    Text("Every set done").stageFigure()
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button(intent: CompleteWorkoutIntent()) { Text("Finish") }
                .buttonStyle(ActivityPillStyle())
                .disabled(state.isProcessingIntent)
        } bar: {
            WorkoutBar(state: state)
        } foot: {
            if isRoomy {
                setCount
                Spacer(minLength: 0)
                WorkoutClock(startsAt: state.clockStartsAt)
            }
        }
    }

    private var pausedStage: some View {
        stage {
            ExercisePicture(imageName: state.currentExerciseImageName, size: pictureSize)
                .opacity(0.6)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: state.currentExerciseName ?? workoutName).stageDetail()
                if phase == .paused { Text("Paused").stageFigure() }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
        } bar: {
            WorkoutBar(state: state)
        } foot: {
            Text("Resume in the app")
        }
    }

    private func endedStage(_ summary: Summary) -> some View {
        stage {
            DoneMark(size: pictureSize)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: workoutName).stageDetail()
                if let volume = summary.volumeKg, volume > 0 {
                    Text(LiveActivitySummaryFormat.volume(volume, unit: state.weightUnit)).stageFigure()
                } else {
                    Text("Done").stageFigure()
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
        } bar: {
            WorkoutBar(state: state)
        } foot: {
            if isRoomy {
                setCount
                Spacer(minLength: 0)
                if let duration = summary.durationSeconds {
                    Text(LiveActivitySummaryFormat.duration(duration)).activityNumber()
                }
            }
        }
    }

    // MARK: Pieces

    private var setCount: some View {
        // The bar above says the same to VoiceOver.
        Text("\(state.completedSetsCount) of \(state.totalSetsCount) sets")
            .accessibilityHidden(true)
    }

    private var skipButton: some View {
        Button(intent: SkipRestTimerIntent()) { Text("Skip") }
            .buttonStyle(ActivityPillStyle())
            .disabled(state.isProcessingIntent)
    }

    /// The exercise is named only when the rest leads into another one: "Next: 40 kg × 10" alone
    /// would read as another set of the one just done.
    @ViewBuilder
    private func nextLine(_ next: LiveActivitySetTarget?, exerciseName: String?) -> some View {
        let parts = [exerciseName, next?.label(weightUnit: state.weightUnit)].compactMap { $0 }
        if !parts.isEmpty {
            Text("Next: \(parts.joined(separator: ", "))")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    /// Correcting the reps of the set just logged, for as long as its rest runs.
    private func correction(reps: Int) -> some View {
        HStack(spacing: 6) {
            if isRoomy { Text("You did").lineLimit(1) }
            repsButton(delta: -1, systemImage: "minus")
            Text(reps.formatted())
                .heavyFigure(17, relativeTo: .body)
                .foregroundStyle(.white)
                .contentTransition(.numericText())
            repsButton(delta: 1, systemImage: "plus")
        }
        .fixedSize()
    }

    private func repsButton(delta: Int, systemImage: String) -> some View {
        Button(intent: AdjustLastSetRepsIntent(delta: delta)) {
            Image(systemName: systemImage)
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 28)
                .background(Color.activityTrack, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(delta > 0 ? "Add a rep" : "Remove a rep")
        .disabled(state.isProcessingIntent)
        .opacity(state.isProcessingIntent ? 0.5 : 1)
    }
}

// MARK: - Text

private extension View {
    func stageDetail() -> some View {
        font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.activityQuiet)
            .lineLimit(1)
    }

    func stageFigure() -> some View {
        heavyFigure(28, relativeTo: .title)
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.numericText())
    }

    func activityNumber() -> some View {
        font(.system(.footnote, design: .rounded, weight: .bold)).monospacedDigit()
    }
}

/// White for the one thing to do next, gray for the button beside it.
struct ActivityPillStyle: ButtonStyle {
    var isQuiet = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.bold))
            .lineLimit(1)
            .foregroundStyle(isQuiet ? Color.white : Color.black)
            .padding(.horizontal, 16)
            .frame(minHeight: LiveActivityLayout.buttonHeight)
            .background(isQuiet ? Color.activityTrack : Color.white, in: .capsule)
            .fixedSize()
            .opacity(isEnabled ? 1 : 0.5)
    }
}

// MARK: - Bars and clocks

/// How much of the workout is done, a mark for each set.
struct WorkoutBar: View {

    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        Group {
            if let marks = LiveActivityMarks(state: state)?.marks {
                HStack(spacing: 3) {
                    ForEach(marks) { mark in
                        // Beside the marks rather than padding one, so they all stay one width.
                        if mark.opensExercise { Color.clear.frame(width: 1) }
                        HStack(spacing: 1) {
                            ForEach(0..<mark.pieces, id: \.self) { piece in
                                Capsule().fill(piece < mark.done ? Color.activityMark : Color.activityTrack)
                            }
                        }
                    }
                }
            } else {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.activityTrack)
                        Capsule().fill(Color.activityMark)
                            .frame(width: proxy.size.width * min(max(state.progress, 0), 1))
                    }
                }
            }
        }
        .frame(height: LiveActivityLayout.barHeight)
        .accessibilityElement()
        .accessibilityLabel("Workout progress")
        .accessibilityValue("\(state.completedSetsCount) of \(state.totalSetsCount) sets")
    }
}

/// The range a rest's timers draw: from when it began, or from now when that is not known, and
/// never backwards, which would trap.
private func restRange(since: Date?, until: Date) -> ClosedRange<Date> {
    let start = since ?? Date()
    return min(start, until)...until
}

/// A rest draining, or a breath filling. The system moves it, so it needs no updates.
private struct RestBar: View {
    let since: Date?
    let until: Date
    let countsDown: Bool

    var body: some View {
        // Empty labels, not `.labelsHidden()`: the timer style draws its own countdown otherwise.
        ProgressView(timerInterval: restRange(since: since, until: until), countsDown: countsDown) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.linear)
        .tint(Color.activityMark)
        .accessibilityHidden(true)
    }
}

private struct RestCountdown: View {
    let until: Date
    var isCompact = false
    /// Grows with the text size, to a ceiling that keeps the banner inside its 160 pt.
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 46

    var body: some View {
        Text(timerInterval: restRange(since: Date(), until: until), countsDown: true, showsHours: false)
            .font(.system(size: isCompact ? 38 : min(size, 54), weight: .heavy, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: 170, alignment: .leading)
            .accessibilityLabel("Resting")
    }
}

/// How long the workout has run, pauses left out.
private struct WorkoutClock: View {
    let startsAt: Date?

    var body: some View {
        if let startsAt {
            Text(startsAt, style: .timer)
                .activityNumber()
                .multilineTextAlignment(.trailing)
                // A timer takes all the width it is offered.
                .frame(maxWidth: 70, alignment: .trailing)
        }
    }
}

/// A rest as a bare ring, for the island's smallest slots.
struct RestRing: View {
    let since: Date?
    let until: Date
    var size: CGFloat = 20

    var body: some View {
        ProgressView(timerInterval: restRange(since: since, until: until), countsDown: true) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.circular)
        .tint(Color.activityMark)
        .frame(width: size, height: size)
    }
}

// MARK: - Pictures

/// The exercise's picture on a white tile, or a dumbbell when the extension does not have it (a
/// picture the user added lives in the app).
struct ExercisePicture: View {
    let imageName: String?
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(.white)
            .frame(width: size, height: size)
            .overlay {
                if let imageName = Self.shipped(imageName) {
                    // Decorative: the exercise's name beside it says what it is.
                    Image(decorative: imageName)
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.08)
                        // The tile is white whatever the activity is, so the picture for light goes on it.
                        .environment(\.colorScheme, .light)
                } else {
                    Image(systemName: "dumbbell.fill")
                        .font(.system(size: size * 0.4))
                        .foregroundStyle(.black)
                }
            }
            .accessibilityHidden(true)
    }

    /// `name` when the extension's catalog has it. `Image` draws nothing for one it lacks.
    static func shipped(_ name: String?) -> String? {
        guard let name, !name.isEmpty, UIImage(named: name) != nil else { return nil }
        return name
    }
}

private struct DoneMark: View {
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(Color.activityMark)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: "checkmark")
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(.black)
            }
            .accessibilityHidden(true)
    }
}

/// A set's kind as a small filled label: "Drop", "Failure".
struct KindLabel: View {

    let kind: LiveActivitySetKind

    var body: some View {
        Text(verbatim: kind.label)
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Color.activityTrack, in: .capsule)
            .fixedSize()
    }
}

// MARK: - Summary formatting

/// The end-of-workout figures, in the region's number format and the user's weight unit.
enum LiveActivitySummaryFormat {

    /// "52:00", or "1:05:30" past the hour.
    static func duration(_ seconds: TimeInterval, locale: Locale = .current) -> String {
        let whole = max(0, Int(seconds.isFinite ? seconds : 0))
        let pattern: Duration.TimeFormatStyle.Pattern = whole >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(whole).formatted(.time(pattern: pattern).locale(locale))
    }

    /// "5,120 kg"
    static func volume(_ kilograms: Double, unit: LiveActivityWeightUnit, locale: Locale = .current) -> String {
        let value = unit.value(fromKilograms: kilograms)
        return "\(value.formatted(.number.precision(.fractionLength(0)).locale(locale))) \(unit.abbreviation)"
    }
}

#endif
