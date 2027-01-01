//
//  YourPermissionView.swift
//  Compound
//
//  What was agreed to on the first open, the statistics switch, and how to take it back.
//

import SwiftUI

@MainActor
protocol YourPermissionInteractor: GlobalInteractor {
    var dataPermission: DataPermission? { get }
    var sharesStatistics: Bool { get }
    func setSharesStatistics(_ isOn: Bool)
}

extension CoreInteractor: YourPermissionInteractor { }

@MainActor
protocol YourPermissionRouter: GlobalRouter {
    func showTakeDataOutView()
    func showDeleteAccountView()
}

extension CoreRouter: YourPermissionRouter { }

@Observable
@MainActor
final class YourPermissionPresenter {
    private let interactor: YourPermissionInteractor
    private let router: YourPermissionRouter

    init(interactor: YourPermissionInteractor, router: YourPermissionRouter) {
        self.interactor = interactor
        self.router = router
    }

    var agreedOn: Date? { interactor.dataPermission?.date }

    var sharesStatistics: Bool {
        get { interactor.sharesStatistics }
        set { interactor.setSharesStatistics(newValue) }
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "YourPermissionView_Appear"))
    }

    func onTakeOutPressed() {
        router.showTakeDataOutView()
    }

    func onDeletePressed() {
        router.showDeleteAccountView()
    }
}

struct YourPermissionView: View {
    @State var presenter: YourPermissionPresenter

    var body: some View {
        PlanPage(title: String(localized: "Your Permission"), subtitle: "") {
            SettingSection(title: "Your Health Data") {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("You agreed that Compound keeps and uses your health data to run the app.").plateFont(.detailStrong)
                    if let date = presenter.agreedOn {
                        Text(date, format: .dateTime.day().month(.wide).year()).plateFont(.note).foregroundStyle(.inkSecondary)
                    }
                }
                .padding(PlateMetrics.padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .plateSurface()
            }
            SettingSection(title: "Statistics") {
                StatisticsSwitch(isOn: $presenter.sharesStatistics)
            }
            SettingSection(title: "Changed Your Mind?") {
                Text("The app can't work without keeping what you log, so taking your permission back means deleting your account and everything in it.")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                Button("Take My Data Out", systemImage: Symbol.spreadsheet) { presenter.onTakeOutPressed() }
                    .buttonStyle(.plateQuietWide)
                Button("Delete Account", role: .destructive) { presenter.onDeletePressed() }
                    .buttonStyle(.plateQuietWide)
            }
        }
        .onAppear { presenter.onViewAppear() }
    }
}

extension CoreBuilder {
    func yourPermissionView(router: AnyRouter) -> some View {
        YourPermissionView(presenter: YourPermissionPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }
}

extension CoreRouter {
    func showYourPermissionView() {
        router.showScreen(.push) { router in
            builder.yourPermissionView(router: router)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.yourPermissionView(router: router)
    }
}
