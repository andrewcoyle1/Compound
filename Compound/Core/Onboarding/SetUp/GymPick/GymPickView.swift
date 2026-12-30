//
//  GymPickView.swift
//  Compound
//

import SwiftUI

@MainActor
protocol GymPickInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    func saveGymProfile(profile: GymProfileModel, image: PlatformImage?) async throws
    func updateFavouriteGymProfileId(profileId: String?) async throws
}

extension CoreInteractor: GymPickInteractor { }

@MainActor
protocol GymPickRouter: GlobalRouter {
    func showGymProfileView(delegate: GymProfileDelegate)
}

extension CoreRouter: GymPickRouter { }

/// The first gym: one of three, saved as the usual one. A home gym goes on to its rack.
@Observable
@MainActor
final class GymPickPresenter {
    private let interactor: GymPickInteractor
    private let router: GymPickRouter

    private(set) var kind: GymKind = .full
    var unit: ExerciseWeightUnit
    private(set) var isSaving = false
    private var isSaved = false

    init(interactor: GymPickInteractor, router: GymPickRouter, usesPounds: Bool = Locale.current.measurementSystem == .us) {
        self.interactor = interactor
        self.router = router
        let preferred = interactor.currentUser?.submittedWeightUnitPreference
        unit = preferred.map { $0 == .pounds } ?? usesPounds ? .pounds : .kilograms
    }

    var action: String { kind == .home ? String(localized: "Pick What I Own") : String(localized: "That's My Gym") }

    /// Back from the rack, there is nothing left to do here.
    func onViewAppear() {
        if isSaved { return router.dismissScreen() }
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "GymPickView_Appear"))
    }

    func onPicked(_ kind: GymKind) { self.kind = kind }

    func onSavePressed() async {
        guard !isSaving, let userId = interactor.currentUser?.userId else { return }
        isSaving = true
        defer { isSaving = false }
        let gym = kind.profile(authorId: userId, unit: unit)
        do {
            try await interactor.saveGymProfile(profile: gym, image: nil)
            try await interactor.updateFavouriteGymProfileId(profileId: gym.id)
        } catch {
            interactor.trackEvent(eventName: "GymPickView_Save_Fail", parameters: error.eventParameters, type: .severe)
            router.showAlert(title: String(localized: "Unable to Save Gym Profile"), error: error)
            return
        }
        interactor.trackEvent(eventName: "GymPickView_Save_Success", parameters: ["kind": kind.rawValue], type: .analytic)
        interactor.playHaptic(option: .success)
        isSaved = true
        if kind == .home {
            router.showGymProfileView(delegate: GymProfileDelegate(gymProfile: gym))
        } else {
            router.dismissScreen()
        }
    }
}

struct GymPickView: View {
    @State var presenter: GymPickPresenter

    var body: some View {
        PlanPage(title: String(localized: "Your Gym"), subtitle: "") {
            Text("What can you load?").plateFont(.figureLarge).accessibilityAddTraits(.isHeader)
            Text("Every weight we suggest is one you have.").plateFont(.body).foregroundStyle(.inkSecondary)
            ForEach(GymKind.allCases) { kind in
                ChoiceRow(title: kind.title, detail: kind.detail, symbol: kind.symbol, isPicked: presenter.kind == kind) {
                    presenter.onPicked(kind)
                }
                .accessibilityIdentifier("GymPick.\(kind.rawValue)")
            }
            if presenter.kind == .full {
                SegmentPills(options: [ExerciseWeightUnit.kilograms, .pounds], selection: $presenter.unit) { unit in
                    unit == .pounds ? String(localized: "In pounds") : String(localized: "In kilograms")
                }
                Text(presenter.unit == .pounds
                    ? "The bar is 45 lb. Change any of it later in your gym."
                    : "The bar is 20 kg, plates from 1.25. Change any of it later in your gym.")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
        }
        .footActions {
            Button(presenter.action, systemImage: Symbol.selected) { Task { await presenter.onSavePressed() } }
                .buttonStyle(.platePrimaryWide)
                .disabled(presenter.isSaving)
                .accessibilityIdentifier("GymPick.save")
        }
        .onAppear { presenter.onViewAppear() }
    }
}

extension CoreBuilder {
    func gymPickView(router: AnyRouter) -> some View {
        // Weights are suggested from here on.
        afterHealthNotice(router: router) {
            GymPickView(presenter: GymPickPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
        }
    }
}

extension CoreRouter {
    func showGymPickView() {
        router.showScreen(.push) { router in
            builder.gymPickView(router: router)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.gymPickView(router: router)
    }
}
