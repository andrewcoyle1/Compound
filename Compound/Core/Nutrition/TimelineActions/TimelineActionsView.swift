import SwiftUI

struct TimelineActionsDelegate {
    /// The day the timeline is showing. Copy and Clear both act on it.
    var date: Date = Date()

    var eventParameters: [String: Any]? {
        nil
    }
}

struct TimelineActionsView: View {

    @State var presenter: TimelineActionsPresenter
    let delegate: TimelineActionsDelegate

    var body: some View {
        SheetFrame {
            SheetTitle(title: String(localized: "Timeline Actions"), detail: delegate.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            PlateGrid {
                SheetTile(title: "Copy Day", symbol: "doc.on.doc") { presenter.onCopyDayPressed(delegate: delegate) }
                SheetTile(
                    title: "Hide Food Details",
                    detail: presenter.hideFoodDetails ? String(localized: "On") : String(localized: "Off"),
                    symbol: "eye.slash"
                ) { presenter.hideFoodDetails.toggle() }
                .accessibilityAddTraits(presenter.hideFoodDetails ? .isSelected : [])
            }
            Button("Clear Day", systemImage: Symbol.delete, role: .destructive) { presenter.onClearDayPressed(delegate: delegate) }
                .buttonStyle(PlateCanvasStyle())
                .disabled(presenter.isWorking)
        }
        .sheet(isPresented: $presenter.isChoosingCopyDestination) {
            WhenSheet(
                title: String(localized: "Copy Day"),
                detail: String(localized: "Pick the day to copy it to."),
                components: .date,
                actionTitle: String(localized: "Copy"),
                date: presenter.copyDestination
            ) { day in
                presenter.copyDestination = day
                presenter.onCopyDayConfirmed(delegate: delegate)
            }
        }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
        }
        .onDisappear {
            presenter.onViewDisappear(delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = TimelineActionsDelegate()

    return RouterView { router in
        builder.timelineActionsView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {

    func timelineActionsView(router: AnyRouter, delegate: TimelineActionsDelegate) -> some View {
        TimelineActionsView(
            presenter: TimelineActionsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showTimelineActionsView(delegate: TimelineActionsDelegate) {
        router.showScreen(.sheetConfig(config: .compact)) { router in
            builder.timelineActionsView(router: router, delegate: delegate)
        }
    }

}
