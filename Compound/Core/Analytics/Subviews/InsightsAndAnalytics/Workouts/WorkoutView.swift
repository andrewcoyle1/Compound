//
//  WorkoutView.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

struct WorkoutDelegate {
}

/// Each workout is a bar loaded with its sets, and a dashed line shows where that same workout usually ends.
struct WorkoutView: View {

    @State var presenter: WorkoutPresenter
    let delegate: WorkoutDelegate

    var body: some View {
        let log = presenter.log
        let page = presenter.page(log)
        PlanPage(title: String(localized: "Volume"), subtitle: page.subtitle) {
            SegmentPills(
                options: LoadMeasure.allCases,
                selection: Binding { presenter.measure } set: { presenter.onMeasurePicked($0) },
                title: { $0.name(isPounds: presenter.isPounds) }
            )
            headline(page)
            ForEach(page.rows) { row in
                let isPicked = row.id == presenter.pickedId
                WorkoutLoadRow(presenter: presenter, row: row, scale: page.scale, isPicked: isPicked)
                if isPicked { PickedLoad(presenter: presenter, row: row, notes: presenter.notes(of: row, log: log)) }
            }
            if page.rows.isEmpty {
                ProgressNote(
                    symbol: Symbol.volume,
                    title: String(localized: "Each workout gets a bar here"),
                    detail: String(localized: "Loaded with its sets, beside what you usually do.")
                )
            }
            if let note = presenter.note(page) {
                ProgressNote(symbol: Symbol.volume, title: note.title, detail: note.detail)
            }
            if presenter.measure == .hardSets, !page.done.isEmpty {
                ChoiceRow(
                    title: String(localized: "By Muscle"), detail: String(localized: "where the sets went"),
                    symbol: Symbol.muscleGroup, isPicked: false
                ) { presenter.onMusclesPressed() }
            }
        }
        .reducedMotionAnimation(.plate, value: presenter.pickedId)
        .toolbar {
            AskCoachToolbarItem { presenter.onAskCoachPressed() }
            ToolbarItem(placement: .topBarTrailing) { menu }
        }
        .footAction(presenter.footTitle(page), symbol: page.next == nil && page.hasPlan ? Symbol.history : Symbol.start) {
            presenter.onFootPressed(page)
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func headline(_ page: WorkoutPresenter.Page) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                HeadlineFigure(value: presenter.figure(page.total), unit: presenter.unit)
                Text(verbatim: presenter.caption(page)).plateFont(.body).foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            MethodInfoButton(.usualLoad)
        }
    }

    private var menu: some View {
        Menu("More", systemImage: Symbol.more) {
            Button("What Counts?", systemImage: Symbol.info) { presenter.onWhatCountsPressed() }
            Button("This Year", systemImage: Symbol.calendar) { presenter.onYearPressed() }
            Button("Past Workouts", systemImage: Symbol.history) { presenter.onPastWorkoutsPressed() }
        }
    }
}

private struct WorkoutLoadRow: View {
    let presenter: WorkoutPresenter
    let row: WorkoutPresenter.Row
    let scale: Double
    let isPicked: Bool

    @ScaledMetric(relativeTo: .headline) private var nameWidth: CGFloat = 84
    @ScaledMetric(relativeTo: .headline) private var figureWidth: CGFloat = 44

    private var surface: PlateSurface { isPicked ? .picked : .surface }

    var body: some View {
        Button { presenter.onRowPressed(row) } label: {
            AdaptiveStack(spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: row.name).plateFont(.plateTitle).lineLimit(2).minimumScaleFactor(0.7)
                    Text(verbatim: row.day).plateFont(.detail).foregroundStyle(surface.softInk)
                }
                .multilineTextAlignment(.leading)
                .frame(width: nameWidth, alignment: .leading)
                PlatedBar(parts: row.parts, usual: row.usual, scale: scale, isPicked: isPicked)
                Text(verbatim: value).plateFont(.figureSmall).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: figureWidth, alignment: .trailing)
            }
            .foregroundStyle(surface.ink)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .plateSurface(surface)
        }
        .buttonStyle(.platePress)
        .disabled(!row.isDone)
        .accessibilityLabel(Text(verbatim: presenter.spoken(row)))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private var value: String {
        guard row.isDone else { return "" }
        return row.amount.map(presenter.figure) ?? "?"
    }
}

/// What the picked workout did differently, and the way to it.
private struct PickedLoad: View {
    let presenter: WorkoutPresenter
    let row: WorkoutPresenter.Row
    let notes: [WorkoutPresenter.Note]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ForEach(notes) { note in
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: note.title).plateFont(.plateTitle)
                    if let detail = note.detail { Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary) }
                }
                .accessibilityElement(children: .combine)
            }
            Button("See Workout") { presenter.onSeeWorkoutPressed(row) }.buttonStyle(.plateQuiet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.l)
        .plateSurface()
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.workoutView(router: router, delegate: WorkoutDelegate())
    }
}

extension CoreBuilder {

    func workoutView(router: AnyRouter, delegate: WorkoutDelegate) -> some View {
        let coreRouter = CoreRouter(router: router, builder: self)
        return WorkoutView(
            presenter: WorkoutPresenter(
                interactor: interactor,
                router: coreRouter,
                plan: ActiveMesocyclePresenter(interactor: interactor, router: coreRouter)
            ),
            delegate: delegate
        )
    }
}

extension CoreRouter {

    func showWorkoutView(delegate: WorkoutDelegate, themeColor: Color? = nil) {
        router.showScreen(.push) { router in
            builder.workoutView(router: router, delegate: delegate)
        }
    }
}
