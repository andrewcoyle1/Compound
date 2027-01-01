//
//  CreateChallengePresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
class CreateChallengePresenter {
    private let interactor: CreateChallengeInteractor
    private let router: CreateChallengeRouter

    var title: String = ""
    var targetSessions: Int = 8
    var durationDays: Int = 14
    private(set) var selectedIds: Set<String> = []
    private(set) var isSaving: Bool = false
    /// The member picked for the user when there was only one to pick; closing does not lose it.
    private var preselectedIds: Set<String>?

    init(interactor: CreateChallengeInteractor, router: CreateChallengeRouter) {
        self.interactor = interactor
        self.router = router
    }

    /// Mutuals only, as for sharing: a challenge lands in the other person's Dashboard, so they
    /// must follow the owner back. Anyone the owner has blocked is left out.
    var candidates: [UserModel] {
        guard let reader = interactor.currentUser else { return [] }
        return interactor.followingUsers.filter { user in
            user.userId != reader.userId
                && !reader.hasBlocked(user.userId)
                && (user.followingIds ?? []).contains(reader.userId)
        }
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedTitleFits: Bool { trimmedTitle.count <= ChallengeModel.titleMaxLength }

    /// Anything entered that closing would throw away.
    var hasUnsavedChanges: Bool {
        !trimmedTitle.isEmpty || !selectedIds.subtracting(preselectedIds ?? []).isEmpty
    }

    /// Why Create is disabled, shown under the form; nil when it is ready.
    var validationMessage: String? {
        if !trimmedTitleFits {
            return String(localized: "Keep the name under \(ChallengeModel.titleMaxLength) characters.")
        }
        if BlockedWords.contains(in: trimmedTitle) { return BlockedWords.detail }
        if !ChallengeModel.targetRange.contains(targetSessions) {
            return String(localized: "Pick a target between \(String(describing: ChallengeModel.targetRange.lowerBound)) and \(String(describing: ChallengeModel.targetRange.upperBound)) sessions.")
        }
        if !ChallengeModel.durations.contains(durationDays) { return String(localized: "Pick a duration.") }
        if selectedMemberIds.isEmpty { return String(localized: "Invite at least one person.") }
        return nil
    }

    var canCreate: Bool {
        validationMessage == nil && !isSaving
    }

    /// What it is called until someone names it: "8 in 2 weeks".
    var defaultTitle: String {
        String(localized: "\(targetSessions) in \(Self.lengthText(durationDays))")
    }

    static func lengthText(_ days: Int) -> String {
        days % 7 == 0 ? String(localized: "\(days / 7) weeks") : String(localized: "\(days) days")
    }

    /// The target, a week at a time.
    var perWeek: Int { Int((Double(targetSessions) * 7 / Double(max(durationDays, 1))).rounded(.up)) }

    /// Set beside each person's own weekly goal, so that nobody is asked for more without it being said.
    var fit: String {
        let everyone = candidates.filter(isSelected) + (interactor.currentUser.map { [$0] } ?? [])
        guard let least = everyone.min(by: { CircleWeek.goal(for: $0) < CircleWeek.goal(for: $1) }) else { return "" }
        let goal = CircleWeek.goal(for: least)
        if perWeek <= goal { return String(localized: "Nobody has to do more than their own goal.") }
        return least.userId == interactor.currentUser?.userId
            ? String(localized: "Your own goal is \(goal) a week.")
            : String(localized: "\(least.firstNameCalculated ?? String(localized: "Unknown"))’s own goal is \(goal) a week.")
    }

    /// "Start With Maya and Priya"
    var startTitle: String {
        let picked = candidates.filter(isSelected)
        guard !picked.isEmpty else { return String(localized: "Pick Someone") }
        guard picked.count <= 2 else { return String(localized: "Start With \(picked.count) People") }
        let names = picked.map { $0.firstNameCalculated ?? String(localized: "Unknown") }.formatted(.list(type: .and))
        return String(localized: "Start With \(names)")
    }

    /// Selected ids still in the candidate list, in its order.
    private var selectedMemberIds: [String] {
        candidates.map(\.userId).filter(selectedIds.contains)
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
        // With exactly one person to invite there is no choice to make, so make it — once, so a
        // later appear cannot re-tick someone the user has unticked.
        if preselectedIds == nil {
            let candidateIds = candidates.map(\.userId)
            preselectedIds = candidateIds.count == 1 && selectedIds.isEmpty ? Set(candidateIds) : []
            selectedIds.formUnion(preselectedIds ?? [])
        }
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func isSelected(_ user: UserModel) -> Bool {
        selectedIds.contains(user.userId)
    }

    func onCandidatePressed(_ user: UserModel) {
        if selectedIds.remove(user.userId) == nil {
            selectedIds.insert(user.userId)
        }
    }

    func onCreatePressed() {
        guard canCreate else { return }
        let memberIds = selectedMemberIds
        isSaving = true
        interactor.trackEvent(event: Event.createStart(target: targetSessions, days: durationDays, members: memberIds.count))
        Task {
            do {
                try await interactor.createChallenge(
                    title: trimmedTitle.isEmpty ? defaultTitle : trimmedTitle,
                    targetSessions: targetSessions,
                    durationDays: durationDays,
                    memberIds: memberIds
                )
                interactor.trackEvent(event: Event.createSuccess)
                interactor.playHaptic(option: .success)
                router.dismissScreen()
            } catch {
                isSaving = false
                interactor.playHaptic(option: .error)
                interactor.trackEvent(event: Event.createFail(error: error))
                router.showSimpleAlert(title: String(localized: "Unable to Create Challenge"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    func onCancelPressed() {
        guard hasUnsavedChanges else {
            router.dismissScreen()
            return
        }
        router.showDiscardChangesDialog { [weak self] in
            Task { @MainActor in self?.router.dismissScreen() }
        }
    }
}

extension CreateChallengePresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case createStart(target: Int, days: Int, members: Int)
        case createSuccess
        case createFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:         return "CreateChallengeView_Appear"
            case .onDisappear:      return "CreateChallengeView_Disappear"
            case .createStart:      return "CreateChallengeView_Create_Start"
            case .createSuccess:    return "CreateChallengeView_Create_Success"
            case .createFail:       return "CreateChallengeView_Create_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .createStart(let target, let days, let members):
                return ["target_sessions": target, "duration_days": days, "member_count": members]
            case .createFail(let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .createFail: return .severe
            default: return .analytic
            }
        }
    }
}
