//
//  WhatsNewMomentScreen.swift
//  Compound
//
//  The news of a version and the tips, for screenshots and previews.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum WhatsNewMoment: String, CaseIterable {
    case banner = "STARTSCREEN_WHATS_NEW_BANNER"
    case sheet = "STARTSCREEN_WHATS_NEW_SHEET"
    case versions = "STARTSCREEN_WHATS_NEW_VERSIONS"
    case addWidget = "STARTSCREEN_WHATS_NEW_ADD_WIDGET"
    case lighterTip = "STARTSCREEN_TIP_LIGHTER"
    case widgetTip = "STARTSCREEN_TIP_WIDGET"
    case privateTip = "STARTSCREEN_TIP_PRIVATE"

    fileprivate var tip: AppTip? {
        switch self {
        case .lighterTip: .lighterDay
        case .widgetTip: .homeScreenLog
        case .privateTip: .privateWorkout
        default: nil
        }
    }
}

struct WhatsNewMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: WhatsNewMoment

    @State private var isReady = false

    var body: some View {
        if isReady {
            page
        } else {
            Color.canvas.ignoresSafeArea().task {
                if moment == .banner { builder.interactor.whatsNewManager.begin(hadTheApp: true) }
                if let tip = moment.tip { AppTips.startForScreenshots(showing: tip) }
                isReady = true
            }
        }
    }

    @ViewBuilder private var page: some View {
        switch moment {
        case .banner: builder.todayView(router: router, delegate: TodayDelegate())
        case .sheet: builder.whatsNewView(router: router, delegate: WhatsNewDelegate(news: .sample))
        case .versions: builder.whatsNewVersionsView()
        case .addWidget: AddWidgetView()
        case .lighterTip: builder.todayView(router: router, delegate: TodayDelegate(opensOn: { $0 == .workout }))
        case .widgetTip: TodayMomentScreen(builder: builder, router: router, moment: .lunch)
        case .privateTip: TrackerMomentScreen(builder: builder, router: router, moment: .allDone)
        }
    }
}

#Preview("Banner") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { WhatsNewMomentScreen(builder: builder, router: $0, moment: .banner) }
}
