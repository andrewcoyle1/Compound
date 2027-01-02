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

    /// One number between everyone, rather than a race to the same one.
    var isTogether = true
    /// Each kind keeps its own number: what is right for one person isn't for several.
    private var togetherTarget = 24
    private var raceTarget = 8
    var durationDays: Int = 14
    private(set) var selectedIds: Set<String> = []
    private(set) var isSaving: Bool = false
    /// The member picked for the user when there was only one to pick; closing does not lose it.
    private var preselectedIds: Set<String>?

    init(interactor: CreateChallengeInteractor, router: CreateChallengeRouter) {
        self.interactor = interactor
        self.router = router
    }

    var targetSessions: Int {
        get { isTogether ? togetherTarget : raceTarget }
        set {
            let value = min(max(newValue, ChallengeModel.targetRange.lowerBound), ChallengeModel.targetRange.upperBound)
            if isTogether { togetherTarget = value } else { raceTarget = value }
        }
    }

    func onLessPressed() { targetSessions -= 1 }
    func onMorePressed() { targetSessions += 1 }

    var targetUnit: String { isTogether ? String(localized: "workouts between you") : String(localized: "workouts each") }

    /// Mutuals only, as for sharing: the other person is asked, so they
    /// must follow the owner back. Anyone the owner has blocked is left out.
    var candidates: [UserModel] {
        guard let reader = interactor.currentUser else { return [] }
        return interactor.followingUsers.filter { user in
            user.userId != reader.userId
                && !reader.hasBlocked(user.userId)
                && (user.followingIds ?? []).contains(reader.userId)
        }
    }

    /// Anything entered that closing would throw away.
    var hasUnsavedChanges: Bool {
        !selectedIds.subtracting(preselectedIds ?? []).isEmpty
    }

    /// Why Create is disabled, shown under the form; nil when it is ready.
    var validationMessage: String? {
        if !ChallengeModel.durations.contains(durationDays) { return String(localized: "Pick a duration.") }
        if selectedMemberIds.isEmpty { return String(localized: "Invite at least one person.") }
        return nil
    }

    var canCreate: Bool {
        validationMessage == nil && !isSaving
    }

    /// What it is called: "24 Together", or "8 in 2 weeks".
    var title: String {
        isTogether ? String(localized: "\(targetSessions) Together") : String(localized: "\(targetSessions) in \(Self.lengthText(durationDays))")
    }

    static func lengthText(_ days: Int) -> String {
        days % 7 == 0 ? String(localized: "\(days / 7) weeks") : String(localized: "\(days) days")
    }

    /// The target, a week at a time.
    var perWeek: Int { Int((Double(targetSessions) * 7 / Double(max(durationDays, 1))).rounded(.up)) }

    /// Set beside each person's own weekly goal, so that nobody is asked for more without it being said.
    var fit: String {
        let everyone = picked + (interactor.currentUser.map { [$0] } ?? [])
        guard let least = everyone.min(by: { CircleWeek.goal(for: $0) < CircleWeek.goal(for: $1) }) else { return "" }
        let goal = CircleWeek.goal(for: least)
        if perWeek <= goal { return String(localized: "Nobody has to do more than their own goal.") }
        return least.userId == interactor.currentUser?.userId
            ? String(localized: "Your own goal is \(goal) a week.")
            : String(localized: "\(least.firstNameCalculated ?? String(localized: "Unknown"))’s own goal is \(goal) a week.")
    }

    private var picked: [UserModel] { candidates.filter(isSelected) }

    /// "Ask Maya and Priya"
    var askTitle: String {
        guard !picked.isEmpty else { return String(localized: "Pick Someone") }
        guard picked.count <= 2 else { return String(localized: "Ask \(picked.count) People") }
        let names = picked.map { $0.firstNameCalculated ?? String(localized: "Unknown") }.formatted(.list(type: .and))
        return String(localized: "Ask \(names)")
    }

    /// The target beside what the people in it already mean to do.
    var note: (title: String, detail: String) {
        guard isTogether else { return (String(localized: "About \(perWeek) a week each"), fit) }
        let goals = (picked + (interactor.currentUser.map { [$0] } ?? [])).map { CircleWeek.goal(for: $0) }
        let total = TogetherMaths.goalsTotal(goals, days: durationDays)
        return (
            String(localized: "Your weekly goals add up to \(total)"),
            targetSessions <= total
                ? String(localized: "So \(targetSessions) is within reach.")
                : String(localized: "So \(targetSessions) asks a little more of everyone.")
        )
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
        let askedIds = selectedMemberIds
        isSaving = true
        interactor.trackEvent(event: Event.createStart(target: targetSessions, days: durationDays, members: askedIds.count, isTogether: isTogether))
        Task {
            do {
                try await interactor.createChallenge(ChallengePlan(
                    title: title, targetSessions: targetSessions, durationDays: durationDays, isTogether: isTogether, askedIds: askedIds
                ))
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
        case createStart(target: Int, days: Int, members: Int, isTogether: Bool)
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
            case .createStart(let target, let days, let members, let isTogether):
                return ["target_sessions": target, "duration_days": days, "member_count": members, "is_together": isTogether]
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
