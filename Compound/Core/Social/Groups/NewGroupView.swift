//
//  NewGroupView.swift
//  Compound
//

import SwiftUI

struct NewGroupDelegate {
    /// One to ask more people into, in place of making one.
    var group: FriendGroup?
}

@MainActor
protocol NewGroupInteractor: GlobalInteractor, GroupSharing {
    var currentUser: UserModel? { get }
    var followingUsers: [UserModel] { get }
}

extension CoreInteractor: NewGroupInteractor { }

@MainActor
protocol NewGroupRouter: GlobalRouter { }

extension CoreRouter: NewGroupRouter { }

@Observable
@MainActor
final class NewGroupPresenter {
    private let interactor: NewGroupInteractor
    private let router: NewGroupRouter
    private let group: FriendGroup?

    var name = ""
    private(set) var pickedIds: Set<String> = []
    private(set) var isSaving = false

    init(interactor: NewGroupInteractor, router: NewGroupRouter, delegate: NewGroupDelegate) {
        self.interactor = interactor
        self.router = router
        self.group = delegate.group
    }

    var isNew: Bool { group == nil }

    /// Friends who follow back, and aren't in it or asked already: the server asks nobody else.
    var candidates: [UserModel] {
        guard let reader = interactor.currentUser else { return [] }
        let known = Set((group?.memberIds ?? []) + (group?.invitedIds ?? []))
        return SharedBar.whoFollowBack(reader, among: interactor.followingUsers).filter { !known.contains($0.userId) }
    }

    /// The reader has one of the eight places.
    var most: Int { group?.room ?? FriendGroup.mostPeople - 1 }

    private var askedIds: [String] { candidates.map(\.userId).filter(pickedIds.contains) }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Nil while it is only not typed yet.
    var nameProblem: String? {
        if trimmedName.count > FriendGroup.nameMaxLength {
            return String(localized: "Keep the name under \(FriendGroup.nameMaxLength) characters.")
        }
        return BlockedWords.contains(in: trimmedName) ? BlockedWords.detail : nil
    }

    var canAsk: Bool {
        !isSaving && !askedIds.isEmpty && (!isNew || (!trimmedName.isEmpty && nameProblem == nil))
    }

    var hasUnsavedChanges: Bool { !trimmedName.isEmpty || !pickedIds.isEmpty }

    var askTitle: String { askedIds.isEmpty ? String(localized: "Pick Someone") : String(localized: "Ask \(askedIds.count) People") }

    /// "3 of 7"
    var count: String { String(localized: "\(askedIds.count) of \(most)") }

    func isPicked(_ user: UserModel) -> Bool { pickedIds.contains(user.userId) }

    func onPicked(_ user: UserModel) {
        if pickedIds.remove(user.userId) != nil { return }
        guard askedIds.count < most else {
            interactor.playHaptic(option: .warning)
            return
        }
        pickedIds.insert(user.userId)
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "NewGroupView_Appear"))
    }

    func onAskPressed() {
        guard canAsk else { return }
        isSaving = true
        let askedIds = askedIds
        Task {
            do {
                let id: String
                if let group {
                    try await interactor.ask(askedIds, into: group)
                    id = group.id
                } else {
                    id = try await interactor.createGroup(name: trimmedName, askedIds: askedIds).id
                }
                interactor.trackEvent(eventName: "NewGroupView_Ask_Success", parameters: ["count": askedIds.count], type: .analytic)
                interactor.playHaptic(option: .success)
                router.dismissScreen()
                DeepLink.group(id: id).post()
            } catch {
                isSaving = false
                interactor.trackEvent(eventName: "NewGroupView_Ask_Fail", parameters: error.eventParameters, type: .severe)
                router.showAlert(title: isNew ? String(localized: "Unable to Make the Group") : String(localized: "Unable to Ask Them"), error: error)
            }
        }
    }

    func onClosePressed() {
        guard hasUnsavedChanges else {
            router.dismissScreen()
            return
        }
        router.showDiscardChangesDialog { [weak self] in
            Task { @MainActor in self?.router.dismissScreen() }
        }
    }
}

/// A name, and whom to ask. Nobody is in it until they say yes.
struct NewGroupView: View {
    @State var presenter: NewGroupPresenter
    @FocusState private var isNaming: Bool

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            StageTitle(title: presenter.isNew ? String(localized: "New group") : String(localized: "Ask more people"))
            StageMessage(String(localized: "Everyone in it sees the same bar."))
            if presenter.isNew { nameField }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text("Ask").plateFont(.plateTitle)
                Text(verbatim: presenter.count).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if presenter.candidates.isEmpty {
                ProgressNote(
                    symbol: Symbol.friends, title: String(localized: "No one to invite"),
                    detail: String(localized: "You can invite people you follow who follow you back.")
                )
            } else {
                PersonPicker(users: presenter.candidates, isPicked: presenter.isPicked, onPick: presenter.onPicked)
            }
            ProgressNote(
                symbol: Symbol.friends, title: String(localized: "They may not know each other"),
                detail: String(localized: "In a group, everyone sees everyone’s plates and week, even without following. Who can open whose workouts doesn’t change.")
            )
            ProgressNote(
                symbol: Symbol.addFriend, title: String(localized: "Eight people at most"),
                detail: String(localized: "More than that and a plate is too thin to see.")
            )
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onClosePressed() }
            }
        }
        .footAction(presenter.askTitle, symbol: Symbol.sendPlan, isEnabled: presenter.canAsk) { presenter.onAskPressed() }
        .onAppear { presenter.onViewAppear() }
        .interactiveDismissDisabled(presenter.hasUnsavedChanges)
    }

    @ViewBuilder
    private var nameField: some View {
        TextField("Name", text: $presenter.name)
            .plateFont(.plateTitle)
            .textInputAutocapitalization(.words)
            .submitLabel(.done)
            .focused($isNaming)
            .padding(.horizontal, Spacing.l)
            .frame(minHeight: PlateMetrics.actionWide)
            .plateSurface(isRinged: isNaming)
            .accessibilityIdentifier("NewGroup.name")
        if let problem = presenter.nameProblem {
            Text(verbatim: problem).plateFont(.detail).foregroundStyle(.danger)
        }
    }
}

extension CoreBuilder {
    func newGroupView(router: AnyRouter, delegate: NewGroupDelegate) -> some View {
        NewGroupView(presenter: NewGroupPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate))
    }
}

extension CoreRouter {
    func showNewGroupView(delegate: NewGroupDelegate) {
        router.showScreen(.sheet) { router in builder.newGroupView(router: router, delegate: delegate) }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in builder.newGroupView(router: router, delegate: NewGroupDelegate()) }
}
