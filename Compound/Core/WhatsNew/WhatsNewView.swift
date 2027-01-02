//
//  WhatsNewView.swift
//  Compound
//
//  What changed since somebody last updated, from the banner on Today.
//

import SwiftUI

struct WhatsNewDelegate {
    let news: WhatsNews
}

@MainActor
protocol WhatsNewInteractor: GlobalInteractor { }

extension CoreInteractor: WhatsNewInteractor { }

@MainActor
protocol WhatsNewRouter: GlobalRouter {
    func showWhatsNewVersionsView()
    func showAddWidgetView()
}

extension CoreRouter: WhatsNewRouter { }

@Observable
@MainActor
final class WhatsNewPresenter {
    let news: WhatsNews
    private let interactor: WhatsNewInteractor
    private let router: WhatsNewRouter
    private let openTab: (DeepLink.Tab) -> Void

    init(
        interactor: WhatsNewInteractor, router: WhatsNewRouter, delegate: WhatsNewDelegate,
        openTab: @escaping (DeepLink.Tab) -> Void = { DeepLink.tab($0).post() }
    ) {
        self.interactor = interactor
        self.router = router
        self.openTab = openTab
        news = delegate.news
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    func onDonePressed() { router.dismissScreen() }

    func onSmallerPressed() { router.showWhatsNewVersionsView() }

    func onOpen(_ destination: WhatsNewChange.Destination) {
        switch destination {
        case .addWidget: router.showAddWidgetView()
        case .social:
            router.dismissScreen()
            openTab(.social)
        }
    }

    enum Event: LoggableEvent {
        case onAppear
        var eventName: String { "WhatsNewView_Appear" }
        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}

struct WhatsNewView: View {
    @State var presenter: WhatsNewPresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                StageTitle(title: String(localized: "What's New"))
                StageMessage(String(localized: "Since you last updated"))
            }
            .padding(.bottom, Spacing.s)
            ForEach(Array(presenter.news.highlights.enumerated()), id: \.element.id) { index, change in
                WhatsNewCard(change: change) { presenter.onOpen($0) }.settles(index)
            }
            if !presenter.news.smaller.isEmpty {
                Button { presenter.onSmallerPressed() } label: {
                    HStack {
                        Text("\(presenter.news.smaller.count) smaller changes").plateFont(.action)
                        Spacer(minLength: Spacing.s)
                        Image(systemName: Symbol.forward).foregroundStyle(.inkSecondary).accessibilityHidden(true)
                    }
                    .padding(.horizontal, Spacing.m)
                    .frame(minHeight: PlateMetrics.target + Spacing.s)
                    .contentShape(.rect)
                }
                .buttonStyle(.platePress)
            }
        }
        .footAction(String(localized: "Got It"), symbol: Symbol.selected) { presenter.onDonePressed() }
        .onAppear { presenter.onViewAppear() }
    }
}

extension CoreBuilder {
    func whatsNewView(router: AnyRouter, delegate: WhatsNewDelegate) -> some View {
        WhatsNewView(presenter: WhatsNewPresenter(
            interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showWhatsNewView(delegate: WhatsNewDelegate) {
        router.showScreen(.sheet) { router in
            builder.whatsNewView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.whatsNewView(router: $0, delegate: WhatsNewDelegate(news: .sample)) }
}

extension WhatsNews {
    /// What somebody who had 1.3.0 is told. For previews and screenshots.
    static var sample: WhatsNews {
        guard let old = AppVersion("1.3.0"), let new = AppVersion("1.4.0"), let notes = try? WhatsNewNotes.bundled() else {
            return WhatsNews(highlights: [], smaller: [])
        }
        return notes.news(after: old, upTo: new) ?? WhatsNews(highlights: [], smaller: [])
    }
}
