//
//  ChallengesPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import SwiftUI
@testable import Compound

/// Circle challenges: the create screen's validation, the standings order and the progress ring,
/// on the detail screen and on the Dashboard card.
private struct CreatedChallenge {
    let title: String
    let target: Int
    let days: Int
    let members: [String]
    let isTogether: Bool
}

@MainActor
struct ChallengesPresenterTests {

    // MARK: Doubles

    private final class CreateInteractor: SpyGlobalInteractor, CreateChallengeInteractor {
        var currentUser: UserModel? = UserModel(userId: "me", submittedFirstName: "Me", blockedUserIds: ["blocked"])
        var followingUsers: [UserModel] = [
            UserModel(userId: "mutual", submittedFirstName: "Mutual", followingIds: ["me"]),
            UserModel(userId: "oneway", submittedFirstName: "One Way", followingIds: []),
            UserModel(userId: "blocked", submittedFirstName: "Blocked", followingIds: ["me"])
        ]
        var error: Error?
        private(set) var created: [CreatedChallenge] = []

        func createChallenge(_ plan: ChallengePlan) async throws -> ChallengeModel {
            if let error { throw error }
            created.append(CreatedChallenge(
                title: plan.title, target: plan.targetSessions, days: plan.durationDays, members: plan.askedIds, isTogether: plan.isTogether
            ))
            return ChallengeModel(ownerId: "me", title: plan.title, targetSessions: plan.targetSessions, startsAt: .now, endsAt: .now, memberIds: ["me"])
        }
    }

    private final class CreateRouter: CreateChallengeRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var alertTitles: [String] = []
        func showDevSettingsView() { }
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { alertTitles.append(title) }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    private final class DetailInteractor: SpyGlobalInteractor, ChallengeDetailInteractor {
        var currentUser: UserModel? = UserModel(userId: "me", submittedFirstName: "Me")
        var followingUsers: [UserModel] = [
            UserModel(userId: "amy", submittedFirstName: "Amy"),
            UserModel(userId: "zed", submittedFirstName: "Zed")
        ]
        var challenges: [ChallengeModel] = []
        var progress: [String: Int] = [:]
        var fetchable: [UserModel] = [UserModel(userId: "stranger", submittedFirstName: "Stranger")]
        private(set) var left: [String] = []

        func challengeProgress(challengeId: String) -> [String: Int] { progress }
        func refreshChallengeProgress(challengeId: String) async throws { }
        func getUser(userId: String) async throws -> UserModel {
            guard let user = fetchable.first(where: { $0.userId == userId }) else { throw URLError(.fileDoesNotExist) }
            return user
        }
        func leaveChallenge(id: String) async throws { left.append(id) }
    }

    private final class DetailRouter: ChallengeDetailRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var alertTitles: [String] = []
        func showDevSettingsView() { }
        func showSocialProfileView(delegate: SocialProfileDelegate) { shown.append("profile:\(delegate.user.userId)") }
        func showCreateChallengeView() { shown.append("createChallenge") }
        func showShareSheet(items: [Any]) { shown.append("share: \(items.first as? String ?? "")") }
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { alertTitles.append(title) }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    private func challenge(target: Int = 4, members: [String] = ["me", "amy", "zed", "stranger"], isOver: Bool = false) -> ChallengeModel {
        ChallengeModel(
            id: "c1",
            ownerId: "me",
            title: "Grind",
            targetSessions: target,
            startsAt: Date().addingTimeInterval(-86_400 * 9),
            endsAt: Date().addingTimeInterval(86_400 * (isOver ? -2 : 5)),
            memberIds: members
        )
    }

    // MARK: Create

    @Test("Test Create Offers Only Unblocked Mutuals")
    func testCreateOffersOnlyUnblockedMutuals() {
        let presenter = CreateChallengePresenter(interactor: CreateInteractor(), router: CreateRouter())
        #expect(presenter.candidates.map(\.userId) == ["mutual"])
    }

    @Test("Test Create Needs At Least One Member And No Name")
    func testCreateNeedsAtLeastOneMemberAndNoName() {
        let presenter = CreateChallengePresenter(interactor: CreateInteractor(), router: CreateRouter())
        #expect(!presenter.canCreate)
        #expect(presenter.validationMessage == "Invite at least one person.")

        presenter.onCandidatePressed(presenter.candidates[0])
        #expect(presenter.validationMessage == nil)
        #expect(presenter.canCreate)

        presenter.onCandidatePressed(presenter.candidates[0])
        #expect(!presenter.canCreate, "tapping again deselects")
    }

    /// One person to invite means no choice: they are ticked on appear, and that alone is not
    /// something closing the sheet would lose.
    @Test("Test Create Preselects The Only Candidate Without Counting It As A Change")
    func testCreatePreselectsTheOnlyCandidate() {
        let presenter = CreateChallengePresenter(interactor: CreateInteractor(), router: CreateRouter())
        presenter.onViewAppear()

        #expect(presenter.isSelected(presenter.candidates[0]))
        #expect(!presenter.hasUnsavedChanges)

        presenter.onCandidatePressed(presenter.candidates[0])
        presenter.onViewAppear()
        #expect(!presenter.isSelected(presenter.candidates[0]), "a later appear does not re-tick")
    }

    @Test("Test Create Preselects No One When There Is A Choice")
    func testCreatePreselectsNoOneWhenThereIsAChoice() {
        let interactor = CreateInteractor()
        interactor.followingUsers.append(UserModel(userId: "mutual2", submittedFirstName: "Mutual 2", followingIds: ["me"]))
        let presenter = CreateChallengePresenter(interactor: interactor, router: CreateRouter())
        presenter.onViewAppear()

        #expect(presenter.selectedIds.isEmpty)
    }

    @Test("The target stays in range, and a length that isn't offered is refused")
    func targetAndLength() {
        let presenter = CreateChallengePresenter(interactor: CreateInteractor(), router: CreateRouter())
        presenter.onCandidatePressed(presenter.candidates[0])

        presenter.targetSessions = 0
        #expect(presenter.targetSessions == ChallengeModel.targetRange.lowerBound)
        presenter.targetSessions = 1_000
        #expect(presenter.targetSessions == ChallengeModel.targetRange.upperBound)

        presenter.durationDays = 9
        #expect(presenter.validationMessage == "Pick a duration.")
        presenter.durationDays = 30
        #expect(presenter.canCreate)
    }

    @Test("Together comes first, names itself and asks the people picked")
    func togetherIsAsked() async {
        let interactor = CreateInteractor()
        let presenter = CreateChallengePresenter(interactor: interactor, router: CreateRouter())
        presenter.onCandidatePressed(presenter.candidates[0])
        #expect(presenter.askTitle == "Ask Mutual")
        presenter.onCreatePressed()

        #expect(await TestManagers.eventually { !interactor.created.isEmpty })
        #expect(interactor.created.first?.title == "24 Together")
        #expect(interactor.created.first?.isTogether == true)
        #expect(interactor.created.first?.members == ["mutual"])
        #expect(interactor.trackedEventNames.contains("CreateChallengeView_Create_Success"))
        #expect(interactor.playedHaptics.map { "\($0)" } == ["success"])
    }

    /// Each kind keeps its own number, so a look at the other one changes nothing.
    @Test("A race has its own target and name")
    func raceHasItsOwnTarget() async {
        let interactor = CreateInteractor()
        let presenter = CreateChallengePresenter(interactor: interactor, router: CreateRouter())
        presenter.targetSessions = 30
        presenter.isTogether = false
        #expect(presenter.targetSessions == 8)
        presenter.durationDays = 14
        presenter.onCandidatePressed(presenter.candidates[0])
        presenter.onCreatePressed()

        #expect(await TestManagers.eventually { interactor.created.first?.title == "8 in 2 weeks" })
        #expect(interactor.created.first?.isTogether == false)
        presenter.isTogether = true
        #expect(presenter.targetSessions == 30)
    }

    @Test("A shared target is set beside what everyone already means to do")
    func togetherNote() {
        let interactor = CreateInteractor()
        interactor.currentUser = UserModel(userId: "me", weeklySessionGoal: 5)
        interactor.followingUsers = [UserModel(userId: "mutual", submittedFirstName: "Maya", followingIds: ["me"], weeklySessionGoal: 3)]
        let presenter = CreateChallengePresenter(interactor: interactor, router: CreateRouter())
        presenter.onCandidatePressed(presenter.candidates[0])

        presenter.targetSessions = 16
        #expect(presenter.note.title == "Your weekly goals add up to 16")
        #expect(presenter.note.detail == "So 16 is within reach.")
        presenter.targetSessions = 17
        #expect(presenter.note.detail == "So 17 asks a little more of everyone.")
    }

    /// Someone whose own goal is lower than the challenge asks is said before it starts.
    @Test("The target is set beside the lowest goal in it")
    func fitNamesTheLowestGoal() {
        let interactor = CreateInteractor()
        interactor.currentUser = UserModel(userId: "me", weeklySessionGoal: 5)
        interactor.followingUsers = [UserModel(userId: "mutual", submittedFirstName: "Maya", followingIds: ["me"], weeklySessionGoal: 3)]
        let presenter = CreateChallengePresenter(interactor: interactor, router: CreateRouter())
        presenter.onCandidatePressed(presenter.candidates[0])
        presenter.isTogether = false
        presenter.durationDays = 14

        presenter.targetSessions = 8
        #expect(presenter.perWeek == 4)
        #expect(presenter.fit == "Maya’s own goal is 3 a week.")

        presenter.targetSessions = 6
        #expect(presenter.fit == "Nobody has to do more than their own goal.")
    }

    @Test("Test A Failed Create Alerts And Allows A Retry")
    func testAFailedCreateAlertsAndAllowsARetry() async {
        let interactor = CreateInteractor()
        interactor.error = URLError(.notConnectedToInternet)
        let router = CreateRouter()
        let presenter = CreateChallengePresenter(interactor: interactor, router: router)
        presenter.onCandidatePressed(presenter.candidates[0])

        presenter.onCreatePressed()
        await TestManagers.eventually { !router.alertTitles.isEmpty }

        #expect(router.alertTitles == ["Unable to Create Challenge"])
        #expect(presenter.canCreate)
        #expect(interactor.trackedEventNames.contains("CreateChallengeView_Create_Fail"))
        #expect(interactor.playedHaptics.map { "\($0)" } == ["error"])
    }

    // MARK: Standings

    @Test("Test Standings Rank By Sessions Then Name, With Absent Members At Zero")
    func testStandingsOrder() async {
        let interactor = DetailInteractor()
        interactor.progress = ["zed": 3, "amy": 3, "me": 5]
        let presenter = ChallengeDetailPresenter(
            interactor: interactor,
            router: DetailRouter(),
            delegate: ChallengeDetailDelegate(challenge: challenge())
        )
        await presenter.loadStandings()

        #expect(presenter.standings.map(\.userId) == ["me", "amy", "zed", "stranger"])
        #expect(presenter.standings.map(\.sessions) == [5, 3, 3, 0])
        #expect(presenter.standings.map(\.isComplete) == [true, false, false, false])
        #expect(presenter.standings.last?.name == "Stranger", "a member the reader does not follow is fetched")
    }

    @Test("Test The End Of A Challenge Plays Once, For Whoever Trained In It")
    func testTheEndPlaysOnce() async {
        let defaults = TestManagers.scratchDefaults("challenge-end")
        func open(isOver: Bool, sessions: Int) async -> DetailInteractor {
            let interactor = DetailInteractor()
            interactor.progress = ["amy": 4, "me": sessions]
            let presenter = ChallengeDetailPresenter(
                interactor: interactor, router: DetailRouter(),
                delegate: ChallengeDetailDelegate(challenge: challenge(isOver: isOver)), defaults: defaults
            )
            await presenter.loadStandings()
            return interactor
        }
        #expect(await open(isOver: false, sessions: 4).celebrated.isEmpty)
        #expect(await open(isOver: true, sessions: 0).celebrated.isEmpty)
        #expect(await open(isOver: true, sessions: 1).celebrated == [.challengeFinished])
        #expect(await open(isOver: true, sessions: 1).celebrated.isEmpty)
    }

    @Test("Test A Member Who Cannot Be Fetched Still Ranks, As Member")
    func testUnfetchableMemberStillRanks() async {
        let interactor = DetailInteractor()
        interactor.fetchable = []
        let presenter = ChallengeDetailPresenter(
            interactor: interactor,
            router: DetailRouter(),
            delegate: ChallengeDetailDelegate(challenge: challenge())
        )
        await presenter.loadStandings()

        #expect(presenter.standings.count == 4)
        #expect(presenter.standings.first { $0.userId == "stranger" }?.name == "Member")
    }

    @Test("Test Tapping A Known Member Opens Their Profile")
    func testTappingAMemberOpensTheirProfile() {
        let router = DetailRouter()
        let presenter = ChallengeDetailPresenter(
            interactor: DetailInteractor(),
            router: router,
            delegate: ChallengeDetailDelegate(challenge: challenge())
        )
        let amy = presenter.standings.first { $0.userId == "amy" }
        if let amy { presenter.onMemberPressed(amy) }
        #expect(router.shown == ["profile:amy"])
    }

    @Test("Test Leaving Confirms First")
    func testLeavingConfirmsFirst() async {
        let interactor = DetailInteractor()
        let router = DetailRouter()
        let presenter = ChallengeDetailPresenter(
            interactor: interactor,
            router: router,
            delegate: ChallengeDetailDelegate(challenge: challenge())
        )
        presenter.onLeavePressed()
        #expect(router.alertTitles == ["Leave Grind?"])
        #expect(interactor.left.isEmpty)

        presenter.leave()
        await TestManagers.eventually { !interactor.left.isEmpty }
        #expect(interactor.left == ["c1"])
    }

    // MARK: Progress ring

    @Test("Test The Ring Fills In Proportion And Stops At Full")
    func testRingProgress() {
        #expect(ChallengeStandings.ringProgress(sessions: 0, target: 4) == 0)
        #expect(ChallengeStandings.ringProgress(sessions: 1, target: 4) == 0.25)
        #expect(ChallengeStandings.ringProgress(sessions: 4, target: 4) == 1)
        #expect(ChallengeStandings.ringProgress(sessions: 9, target: 4) == 1)
        #expect(ChallengeStandings.ringProgress(sessions: 3, target: 0) == 0)
    }

    @Test("Test The Detail Says What The Reader Still Needs")
    func testDetailSaysWhatTheReaderStillNeeds() {
        let interactor = DetailInteractor()
        interactor.progress = ["me": 2, "amy": 4]
        let presenter = ChallengeDetailPresenter(
            interactor: interactor,
            router: DetailRouter(),
            delegate: ChallengeDetailDelegate(challenge: challenge(target: 8))
        )
        #expect(presenter.mySessions == 2)
        #expect(presenter.myNote?.title.hasPrefix("You need 6 more in") == true)
    }

    @Test("Test Days Left Counts Today And Reads Ended Afterwards")
    func testDaysLeft() {
        let now = Date()
        var model = challenge()
        #expect(model.daysLeft(from: now) >= 5)
        model = ChallengeModel(ownerId: "me", title: "Old", targetSessions: 1, startsAt: now.addingTimeInterval(-864_000), endsAt: now.addingTimeInterval(-1), memberIds: ["me"])
        #expect(model.daysLeft(from: now) == 0)
        #expect(!model.isActive(at: now))
    }

    // MARK: Dashboard card

    @Test("Test The Dashboard Card Shows My Sessions And The Top Three")
    func testTodayCard() async {
        let interactor = SocialFeedPresenterTests.Interactor()
        interactor.followingUsers = [DashboardFixture.user("amy"), DashboardFixture.user("zed")]
        let running = challenge()
        let ended = ChallengeModel(
            id: "old", ownerId: "me", title: "Old", targetSessions: 1,
            startsAt: Date().addingTimeInterval(-864_000), endsAt: Date().addingTimeInterval(-1), memberIds: ["me"]
        )
        interactor.challenges = [running, ended]
        interactor.challengeProgressById = ["c1": ["amy": 4, "me": 2, "zed": 3, "stranger": 1]]
        let router = SocialFeedPresenterTests.Router()
        let presenter = SocialPresenter(interactor: interactor, router: router)

        #expect(presenter.challengeCards.map(\.id) == ["c1"], "ended challenges drop off the Dashboard")
        let card = presenter.challengeCards.first
        #expect(card?.mySessions == 2)
        #expect(card?.topThree.map(\.userId) == ["amy", "zed", "me"])
        #expect(presenter.showsChallengesSection)

        if let card { presenter.onChallengePressed(card) }
        presenter.onCreateChallengePressed()
        #expect(router.shown == ["challenge:c1", "createChallenge"])

        await presenter.loadChallenges()
        #expect(interactor.challengeRefreshCount == 1)
    }

    @Test("Test The Section Hides With No Circle And No Challenges")
    func testSectionHidesWhenEmpty() {
        let presenter = SocialPresenter(interactor: SocialFeedPresenterTests.Interactor(), router: SocialFeedPresenterTests.Router())
        #expect(!presenter.showsChallengesSection)
    }
}
