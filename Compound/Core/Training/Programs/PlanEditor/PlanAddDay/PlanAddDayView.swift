//
//  PlanAddDayView.swift
//  Compound
//

import SwiftUI

/// One more day for a plan: a copy of one of its workouts, a saved workout, or an empty day.
struct PlanAddDayView: View {
    @State var presenter: PlanAddDayPresenter

    private var editor: PlanEditor { presenter.editor }

    var body: some View {
        PlanPage(title: String(localized: "Add a Day"), subtitle: String(localized: "to \(editor.plan.name)")) {
            PlateGrid {
                ForEach(presenter.copies) { day in
                    choice(
                        .copy(dayId: day.id),
                        title: String(localized: "Copy of \(day.name)"),
                        figure: editor.sets(in: day),
                        detail: String(localized: "then change it"),
                        picture: day.picture
                    )
                }
                if !presenter.templates.isEmpty { templates }
                choice(
                    .empty,
                    title: String(localized: "An Empty Day"),
                    figure: nil,
                    detail: String(localized: "a rest day until you add an exercise"),
                    picture: ExercisePicture()
                )
            }
            ProgressNote(symbol: Symbol.calendar, title: presenter.placeTitle, detail: presenter.placeDetail)
        }
        .footCard(foldsBesideTab: true) {
            PlanFoot(
                figure: presenter.setsARound.formatted(),
                unit: String(localized: "sets a round"),
                detail: presenter.setsARound == editor.setsARound ? nil : String(localized: "was \(editor.setsARound)"),
                changes: 0,
                onChanges: { },
                title: presenter.buttonTitle,
                symbol: Symbol.add,
                isEnabled: presenter.made != nil,
                identifier: "PlanAddDay.add",
                action: { presenter.onAddPressed() }
            )
        }
        .onAppear { presenter.onViewAppear() }
    }

    private func choice(_ start: PlanAddDayPresenter.Start, title: String, figure: Int?, detail: String, picture: ExercisePicture) -> some View {
        let isPicked = presenter.picked == start
        return Button { presenter.onPicked(start) } label: {
            ArtPlate(
                title: title,
                figure: figure?.formatted(),
                unit: figure == nil ? nil : String(localized: "sets"),
                detail: detail,
                imageName: picture.imageName,
                focus: picture.focus,
                surface: isPicked ? .picked : .surface
            )
        }
        .buttonStyle(.platePress)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private var templates: some View {
        let picked = presenter.pickedTemplate
        return Menu {
            ForEach(presenter.templates) { template in
                Button(template.name) { presenter.onPicked(.template(id: template.id)) }
            }
        } label: {
            ArtPlate(
                title: picked?.name ?? String(localized: "From Your Workouts"),
                figure: (picked?.plannedSets ?? presenter.templates.count).formatted(),
                unit: picked == nil ? String(localized: "saved") : String(localized: "sets"),
                detail: picked == nil ? nil : String(localized: "from your workouts"),
                imageName: picked?.picture.imageName,
                focus: picked?.picture.focus,
                surface: picked == nil ? .surface : .picked
            )
        }
        .buttonStyle(.platePress)
    }
}

extension CoreBuilder {
    func planAddDayView(router: AnyRouter, delegate: PlanEditorDelegate) -> some View {
        PlanAddDayView(presenter: PlanAddDayPresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showPlanAddDayView(delegate: PlanEditorDelegate) {
        router.showScreen(.push) { router in
            builder.planAddDayView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.planAddDayView(
            router: router,
            delegate: PlanEditorDelegate(editor: PlanEditor(interactor: builder.interactor, plan: .mock, isNew: false))
        )
    }
}
