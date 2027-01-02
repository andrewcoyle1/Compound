//
//  WorkoutTrackerView+Stage.swift
//  Compound
//
//  The header, the sets across the top, and what is under them at each moment of the workout.
//

import SwiftUI

extension WorkoutTrackerView {

    // MARK: - Top

    @ViewBuilder
    var top: some View {
        switch presenter.moment {
        case .list:
            bar(title: presenter.workoutSession.name, detail: String(localized: "tap one to do it now, hold to move it"))
                .clearsWindowControls()
        case .empty, .allDone:
            bar(title: nil, detail: nil)
                .clearsWindowControls()
        default:
            TimelineView(.periodic(from: presenter.workoutSession.dateCreated, by: 1)) { context in
                TrackerHeader(
                    name: presenter.currentExercise?.name ?? presenter.workoutSession.name,
                    imageName: presenter.currentExercise?.imageName,
                    exerciseId: presenter.currentExercise?.templateId,
                    detail: headerDetail(at: context.date),
                    onMinimize: presenter.onMinimizePressed,
                    onName: presenter.onNamePressed,
                    onMore: { presenter.stage.sheet = .more }
                )
            }
            .clearsWindowControls()
            // The largest text needs the room for the figures; the name says which set it is.
            if !dynamicTypeSize.isAccessibilitySize {
                SetStrip(
                    tiles: presenter.tiles,
                    removedName: removedName,
                    onTile: presenter.onTilePressed,
                    onNotDone: { presenter.onNotDonePressed($0.id, in: $0.exerciseId) },
                    onDelete: { deleteSet($0.id, in: $0.exerciseId) },
                    onPutBack: presenter.onPutBackPressed,
                    onAdd: { presenter.stage.sheet = .add }
                )
                .opacity(presenter.moment == .paused ? PlateMetrics.leftOut : 1)
                .disabled(presenter.moment == .paused)
            }
        }
    }

    private func headerDetail(at date: Date) -> String {
        if let fixing = presenter.stage.fixing {
            return fixing.isLogged ? String(localized: "fixing a logged set") : String(localized: "changing a later set")
        }
        if dynamicTypeSize.isAccessibilitySize, let next = presenter.nextSet, next.exercise.id == presenter.currentExercise?.id, !next.set.isWarmup {
            return String(localized: "Set \(next.exercise.workingSetNumber(for: next.set)) of \(next.exercise.workingSetCount)")
        }
        return "\(presenter.placeText) · \(presenter.clockText(at: date))"
    }

    var removedName: String? {
        guard let removed = presenter.stage.removed, presenter.openMembers.contains(where: { $0.id == removed.exerciseId }) else { return nil }
        let first = removed.sets.first { !$0.set.isSubSet } ?? removed.sets.first
        guard let first else { return nil }
        return ActiveWorkout.figures(
            of: first.set,
            trackingMode: presenter.currentExercise?.trackingMode ?? .weightReps,
            unit: presenter.currentExercise.map { presenter.units(for: $0).weightUnit } ?? .kilograms,
            distanceUnit: presenter.currentExercise.map { presenter.units(for: $0).distanceUnit } ?? .meters
        ) ?? String(localized: "Deleted")
    }

    private func bar(title: String?, detail: String?) -> some View {
        HStack(spacing: Spacing.m) {
            if title == nil {
                Button("Minimize workout", systemImage: Symbol.minimize, action: presenter.onMinimizePressed)
            } else {
                Button("Back", systemImage: Symbol.back, action: presenter.onNamePressed)
            }
            VStack(alignment: .leading, spacing: 0) {
                if let title { Text(verbatim: title).plateFont(.title).plateLines(1).minimumScaleFactor(0.7) }
                if let detail { Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary).plateLines(2) }
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Workout options", systemImage: Symbol.more) { presenter.stage.sheet = .more }
                .accessibilityIdentifier("WorkoutTracker.more")
        }
        .buttonStyle(.plateRoundOnCanvas)
    }

    // MARK: - Stage

    @ViewBuilder
    var stage: some View {
        switch presenter.moment {
        case .paused:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                PausedStage(clock: presenter.elapsedTime(at: context.date))
            }
        case .holding:
            if let hold = presenter.hold, let next = presenter.nextSet {
                HoldStage(startedAt: hold.startedAt, aim: next.set.durationSec, lastTime: presenter.lastTime(for: next)?.durationSec)
            }
        case .empty:
            scrolling { EmptyStage(usual: presenter.usualExercises, onPick: presenter.onUsualExercisePressed) }
        case .list:
            scrolling { list }
        case .allDone:
            scrolling {
                recordPill
                AllDoneStage(
                    sets: presenter.loggedSets,
                    minutes: Int(presenter.elapsedSeconds(at: .now) / 60),
                    exercises: presenter.doneExercises,
                    isShort: presenter.isTenMinutesUp,
                    onExercise: { presenter.onExerciseSelected($0) }
                )
                if presenter.isTenMinutesUp { tenMinutesUp }
                if dynamicTypeSize.isAccessibilitySize, !presenter.isTenMinutesUp { allDoneButtons.padding(.top, Spacing.s) }
            }
        case .set, .fixing:
            // The way out of a weight that can't be loaded is under both rulers, so it's brought into sight.
            ScrollViewReader { proxy in
                scrolling {
                    recordPill
                    figures
                }
                    .onChange(of: presenter.unloadable != nil) { _, isShown in
                        guard isShown else { return }
                        Task { withReducedMotionAnimation(.standard) { proxy.scrollTo(UnloadableCard.scrollID, anchor: .bottom) } }
                    }
            }
        case .between:
            scrolling { between }
        }
    }

    /// Where the last set has no card of its own to say it on.
    @ViewBuilder
    private var recordPill: some View {
        if let record = presenter.shownRecord, presenter.stage.fixing == nil {
            RecordPill(text: record, isNew: presenter.isRecordNew)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, Spacing.s)
        }
    }

    private func scrolling<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            content()
                .padding(.vertical, Spacing.xs)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private var figures: some View {
        if let item = presenter.figureSet {
            SetFigures(
                rulers: presenter.rulers,
                isAssisted: presenter.isAssisted(item.exercise),
                isPerHand: exerciseActions.tracksWeightPerSide(item.exercise),
                loading: presenter.loading(for: item),
                note: presenter.noteLine,
                typing: presenter.stage.typing?.metric,
                bands: presenter.bands,
                onChange: presenter.setFigure,
                onStep: presenter.onStepPressed,
                onFigure: presenter.onFigurePressed,
                onLastTime: presenter.onLastTimePressed,
                onBand: presenter.onBandPressed,
                onLoading: { openPlates(for: item) }
            )
            // Each set has its own rulers, which start on its figures.
            .id(item.set.id)
            .transition(.opacity)
            if let note = presenter.warmNote {
                ReasonPlate(symbol: Symbol.warmup, title: note.title, detail: note.outcome)
                    .padding(.top, Spacing.s)
            }
            if let weight = presenter.unloadable {
                UnloadableCard(
                    weight: weight,
                    gymName: presenter.workoutGymName,
                    text: presenter.loadText,
                    onPick: presenter.onLoadablePressed,
                    onAdd: presenter.onAddMissingPressed
                )
                .id(UnloadableCard.scrollID)
                .padding(.top, Spacing.s)
            }
            if let contribution = presenter.bodyweightContribution(for: item.exercise) {
                BodyweightContributionBadge(contribution: contribution)
                    .padding(.top, Spacing.s)
            }
        }
    }

    private var list: some View {
        TrackerExerciseList(
            items: presenter.listItems,
            nowId: presenter.currentExercise?.id,
            canDoLater: presenter.currentExercise.map(presenter.canDoLater) ?? false,
            onOpen: presenter.onListExercisePressed,
            onDoLater: { if let id = presenter.currentExercise?.id { presenter.onDoLaterPressed(id) } },
            onSwap: { presenter.stage.sheet = .swap },
            onMove: presenter.onListItemMoved,
            onDrop: presenter.onListItemDropped,
            onDelete: confirmDelete,
            onAdd: presenter.onAddExercisePressed
        )
    }

    // MARK: - Between sets

    @ViewBuilder
    private var between: some View {
        VStack(spacing: Spacing.s) {
            if let end = presenter.runningRestEnd {
                RestCard(
                    title: String(localized: "Rest"),
                    startedAt: min(presenter.restStartedAt ?? .now, end),
                    endsAt: end,
                    onAdd: presenter.onAddRestTimePressed,
                    onTake: presenter.onTakeRestTimePressed
                )
            }
            if let last = presenter.lastLogged { lastSet(last) }
            if let next = presenter.nextSet {
                if presenter.openMembers.contains(where: { $0.id == next.exercise.id }) {
                    nextSetCard(next)
                } else {
                    NextExerciseCard(
                        title: String(localized: "Next exercise"),
                        name: next.exercise.name,
                        detail: [presenter.figuresText(next), presenter.loading(for: next)?.text].compactMap { $0 }.joined(separator: ", "),
                        imageName: next.exercise.imageName,
                        exerciseId: next.exercise.templateId,
                        onOpen: presenter.onNextSetPressed
                    )
                    Button {
                        presenter.onAddSetPressed()
                    } label: {
                        Label("One More Set of \(presenter.currentExercise?.name ?? "")", systemImage: Symbol.add)
                    }
                    .buttonStyle(PlateCanvasStyle())
                    .accessibilityIdentifier("WorkoutTracker.oneMoreSet")
                }
            }
            if let receipt = presenter.logReceipt {
                Text(verbatim: receipt).plateFont(.detail).foregroundStyle(.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func lastSet(_ last: StageSet) -> some View {
        let countsReps = SetKeyboardField.fields(for: last.set, trackingMode: last.exercise.trackingMode).contains(.reps) && last.set.reps != nil
        let name = ActiveWorkout.tileName(of: last.set, in: last.exercise, members: [last.exercise])
        // A set logged from the Lock Screen may be another exercise's.
        let title = last.exercise.id == presenter.currentExercise?.id ? name : "\(last.exercise.name), \(name)"
        let units = presenter.units(for: last.exercise)
        let load = last.set.levelText ?? last.set.loadKg.map { Format.weight(kg: $0, unit: units.weightUnit) }
        return LastSetCard(
            title: String(localized: "\(title), how did it go?"),
            figure: countsReps ? load ?? "" : presenter.figuresText(last),
            reps: countsReps ? last.set.reps : nil,
            repsLeft: ActiveWorkout.rirChip(forRPE: last.set.rpe),
            asksRepsLeft: !last.set.isWarmup,
            record: presenter.shownRecord,
            isNew: presenter.isRecordNew,
            onReps: presenter.onCorrectRepsPressed,
            onRepsLeft: presenter.onRepsLeftPressed,
            onUndo: presenter.onUndoLogPressed
        )
    }

    private func nextSetCard(_ next: StageSet) -> some View {
        let name = ActiveWorkout.tileName(of: next.set, in: next.exercise, members: presenter.openMembers)
        return NextSetCard(
            title: String(localized: "Next: \(name)"),
            figure: presenter.figuresText(next),
            loading: presenter.loading(for: next),
            onChange: presenter.onNextSetPressed
        )
    }
}
