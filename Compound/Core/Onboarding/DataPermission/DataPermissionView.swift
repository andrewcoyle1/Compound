//
//  DataPermissionView.swift
//  Compound
//
//  Asked on the first open, before there is an account or anything saved. `AppView` keeps the rest of the app
//  away until the yes, so this is the one way in.
//

import SwiftUI

@MainActor
protocol DataPermissionInteractor: GlobalInteractor {
    var auth: UserAuthInfo? { get }
    func agreeToKeepData(sharesStatistics: Bool)
}

extension CoreInteractor: DataPermissionInteractor { }

@MainActor
protocol DataPermissionRouter: GlobalRouter {
    func showDeleteAccountView(delegate: DeleteAccountDelegate)
}

extension CoreRouter: DataPermissionRouter { }

@Observable
@MainActor
final class DataPermissionPresenter {
    private let interactor: DataPermissionInteractor
    private let router: DataPermissionRouter

    var isAdult = false
    var agreesToHealthData = false
    var sharesStatistics = false
    private(set) var saidNo = false

    init(interactor: DataPermissionInteractor, router: DataPermissionRouter) {
        self.interactor = interactor
        self.router = router
    }

    var canContinue: Bool { isAdult && agreesToHealthData }

    /// Somebody from before this was asked, whose logs are already kept.
    var hasAccount: Bool { interactor.auth != nil }

    func onContinuePressed() {
        guard canContinue else { return }
        interactor.playHaptic(option: .success)
        interactor.agreeToKeepData(sharesStatistics: sharesStatistics)
    }

    func onNoPressed() {
        saidNo = true
    }

    /// Deleted from here: whoever comes next is asked from the start.
    func onAccountChanged() {
        guard !hasAccount else { return }
        isAdult = false
        agreesToHealthData = false
        sharesStatistics = false
        saidNo = false
    }

    func onDeleteAccountPressed() {
        router.showDeleteAccountView(delegate: DeleteAccountDelegate(isBeforePermission: true))
    }
}

struct DataPermissionView: View {
    @State var presenter: DataPermissionPresenter

    /// How far an iPad window's own controls reach into the page, which has no navigation bar to clear them.
    @State private var windowControls: CGFloat = 0

    var body: some View {
        ScrollViewReader { proxy in
            PlanPage(title: "", subtitle: "") {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("Before you start").plateFont(.figureLarge).accessibilityAddTraits(.isHeader)
                    Text("Compound keeps what you log, such as your weight, food and workouts, on our servers so that it's there when you need it. That is health data, so we need your permission.")
                        .plateFont(.body)
                        .foregroundStyle(.inkSecondary)
                }
                .padding(.top, windowControls)
                TickPlate(title: String(localized: "I'm 18 or over"), isOn: $presenter.isAdult)
                    .accessibilityIdentifier("DataPermission.adult")
                TickPlate(
                    title: String(localized: "I agree that Compound keeps and uses my health data to run the app"),
                    detail: String(localized: "If you ask the app to read a meal, the photo or your words go to Google's AI. You can delete your account, and what you logged in it, in Settings."),
                    isOn: $presenter.agreesToHealthData
                )
                .accessibilityIdentifier("DataPermission.health")
                StatisticsSwitch(isOn: $presenter.sharesStatistics)
                documents
                if presenter.saidNo { refusal.id(Self.refusalId) }
            }
            .onChange(of: presenter.hasAccount) { presenter.onAccountChanged() }
            .onChange(of: presenter.saidNo) { proxy.scrollTo(Self.refusalId, anchor: .bottom) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.containerCornerInsets.topLeading.height } action: { windowControls = $0 }
        .footActions {
            Button("Continue", systemImage: Symbol.nextField) { presenter.onContinuePressed() }
                .buttonStyle(.platePrimaryWide)
                .disabled(!presenter.canContinue)
                .accessibilityIdentifier("DataPermission.continue")
            if !presenter.saidNo {
                Button("I Don't Agree") { presenter.onNoPressed() }
                    .buttonStyle(PlateCanvasStyle())
                    .accessibilityIdentifier("DataPermission.no")
            }
        }
    }

    private static let refusalId = "refusal"

    /// Not there until they are published.
    @ViewBuilder
    private var documents: some View {
        let published = [LegalDocument.privacyPolicy, .consumerHealthPrivacy, .termsOfService].filter { $0.url != nil }
        if !published.isEmpty {
            FlowLayout(spacing: Spacing.m) {
                ForEach(published) { document in
                    if let url = document.url {
                        Link(document.title, destination: url)
                            .plateFont(.noteStrong)
                            .underline()
                            .frame(minHeight: PlateMetrics.target)
                    }
                }
            }
        }
    }

    private var refusal: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Compound needs your permission to keep what you log, so it can't work without it.").plateFont(.plateTitle)
            if presenter.hasAccount {
                Text("What you logged before is untouched. You can come back to this screen, or delete your account and everything in it.")
                    .plateFont(.detail)
                Button("Delete Account", role: .destructive) { presenter.onDeleteAccountPressed() }
                    .buttonStyle(.plateQuietWide)
            } else {
                Text("Nothing has been saved.").plateFont(.detail)
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .accessibilityElement(children: .contain)
        .task {
            AccessibilityNotification.Announcement(
                String(localized: "Compound needs your permission to keep what you log, so it can't work without it.")
            ).post()
        }
    }
}

/// A statement to agree to, never ticked for anybody.
struct TickPlate: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.m) {
                Image(systemName: isOn ? Symbol.success : Symbol.notDone).plateFont(.title)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(verbatim: title).plateFont(.detailStrong)
                    if let detail { Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary) }
                }
                .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.target, alignment: .leading)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .plateSurface()
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isOn)
    }
}

/// The same words wherever it is asked.
struct StatisticsSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Share usage statistics").plateFont(.detailStrong)
                Text("Which screens you open and which buttons you press, never what you log. It helps improve the app. You can change this in Settings.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
        .plateSurface()
        .accessibilityIdentifier("DataPermission.statistics")
    }
}

extension CoreBuilder {
    func dataPermissionView() -> some View {
        RouterView { router in
            DataPermissionView(
                presenter: DataPermissionPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self))
            )
        }
    }
}

#Preview {
    CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container())).dataPermissionView()
}
