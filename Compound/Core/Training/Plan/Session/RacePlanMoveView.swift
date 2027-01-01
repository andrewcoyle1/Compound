//
//  RacePlanMoveView.swift
//  Compound
//

import SwiftUI

struct RacePlanMoveView: View {
    @State var presenter: RacePlanMovePresenter

    var body: some View {
        SheetFrame {
            SheetTitle(title: presenter.title, detail: presenter.detail)
            PlateRows {
                ForEach(presenter.days) { day in
                    TapRow(
                        title: presenter.wording.weekday(day.day), detail: day.detail, isPicked: presenter.picked == day.day
                    ) { presenter.onDayPressed(day.day) }
                }
            }
            ProgressNote(symbol: Symbol.info, title: presenter.onlyThisMoves, detail: String(localized: "The rest of the week stays as it is."))
        }
        .footAction(String(localized: "Move It"), symbol: Symbol.selected, isEnabled: presenter.canSave) {
            Task { await presenter.onSavePressed() }
        }
        .onAppear { presenter.onViewAppear() }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    let week = builder.interactor.racePlan?.weeks.last { $0.week.sessions.count > 3 }
    RouterView { builder.racePlanMoveView(router: $0, delegate: RacePlanSessionDelegate(weekId: week?.id ?? "", index: 1)) }
}
