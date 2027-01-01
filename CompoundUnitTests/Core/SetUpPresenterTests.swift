//
//  SetUpPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// The health notice, the five answers and the first gym.
@MainActor
struct SetUpPresenterTests {

    private final class Interactor: SpyGlobalInteractor, AboutYouInteractor, HealthNoticeInteractor, GymPickInteractor {
        var currentUser: UserModel? = UserModel(userId: "me")
        var currentWeightKilograms: Double?
        var saveError: Error?
        var healthHeight: Double?
        private(set) var inputs: [[String: any DMCodableSendable]] = []
        private(set) var consents: [String] = []
        private(set) var gyms: [GymProfileModel] = []
        private(set) var favourites: [String?] = []

        func saveUserCompleteAccountSetup(input: [String: any DMCodableSendable]) async throws {
            if let saveError { throw saveError }
            inputs.append(input)
        }
        func readSexFromAppleHealth() async -> Gender? { nil }
        func readDateOfBirthFromAppleHealth() async -> Date? { nil }
        func readHeightCentimetersFromAppleHealth() async -> Double? { healthHeight }
        func readWeightKilogramsFromAppleHealth() async -> Double? { nil }
        func updateHealthConsents(disclaimerVersion: String, privacyVersion: String, acceptedAt: Date) async throws {
            if let saveError { throw saveError }
            consents.append(disclaimerVersion)
        }
        func saveGymProfile(profile: GymProfileModel, image: PlatformImage?) async throws {
            if let saveError { throw saveError }
            gyms.append(profile)
        }
        func updateFavouriteGymProfileId(profileId: String?) async throws { favourites.append(profileId) }
    }

    private final class Router: AboutYouRouter, HealthNoticeRouter, GymPickRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var racks: [GymProfileModel] = []
        private(set) var alerts: [String] = []
        func showGymProfileView(delegate: GymProfileDelegate) { racks.append(delegate.gymProfile) }
        func showAlert(title: String, error: Error) { alerts.append(title) }
    }

    private let interactor = Interactor()
    private let router = Router()
    /// 15 October 2026.
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 15, hour: 12)) ?? .distantPast

    private func aboutYou(isImperial: Bool = false) -> AboutYouPresenter {
        AboutYouPresenter(
            interactor: interactor,
            router: router,
            notice: HealthNoticePresenter(interactor: interactor, router: router),
            isImperial: isImperial,
            now: now
        )
    }

    // MARK: - The health notice

    @Test("Test Both Notices Are Needed Before The First Number")
    func testNotice() async {
        let notice = HealthNoticePresenter(interactor: interactor, router: router)
        #expect(!notice.isAccepted)
        notice.acceptsHealth = true
        await notice.onAcceptPressed()
        #expect(interactor.consents.isEmpty)

        notice.acceptsPrivacy = true
        await notice.onAcceptPressed()
        #expect(interactor.consents == [UserModel.currentHealthDisclaimerVersion])
        #expect(notice.isAccepted)
    }

    @Test("Test A Notice That Isn't Saved Isn't Accepted")
    func testNoticeFails() async {
        interactor.saveError = URLError(.cannotWriteToFile)
        let notice = HealthNoticePresenter(interactor: interactor, router: router)
        notice.acceptsHealth = true
        notice.acceptsPrivacy = true
        await notice.onAcceptPressed()
        #expect(!notice.isAccepted)
        #expect(router.alerts == ["Unable to Save Consent"])
    }

    @Test("Test Whoever Finished Setting Up Before Isn't Asked Again")
    func testNoticeBefore() {
        interactor.currentUser = UserModel(userId: "me", didCompleteOnboarding: true)
        #expect(HealthNoticePresenter(interactor: interactor, router: router).isAccepted)
    }

    // MARK: - The five answers

    @Test("Test Five Answers, The Notice, Then The Number")
    func testAnswers() async throws {
        let presenter = aboutYou()
        #expect(presenter.stage == .asking(.sex))
        await presenter.onNextPressed()
        #expect(presenter.stage == .asking(.sex))

        presenter.onSexPicked(.male)
        await presenter.onNextPressed()
        presenter.year = 1990
        await presenter.onNextPressed()
        presenter.height = 180
        await presenter.onNextPressed()
        presenter.weight = 80
        await presenter.onNextPressed()
        #expect(presenter.isLast)
        presenter.onDayPicked(.moderate)
        await presenter.onNextPressed()

        let saved = try #require(interactor.inputs.first)
        #expect(saved[UserModel.CodingKeys.submittedHeightCentimeters.rawValue] as? Double == 180)
        #expect(saved[UserModel.CodingKeys.submittedWeightKilograms.rawValue] as? Double == 80)
        #expect(presenter.stage == .notice)
        presenter.onNoticeAccepted()
        #expect(presenter.stage == .number)
        #expect((presenter.burnKcal ?? 0) > 2_000)
    }

    @Test("Test Answers That Aren't Saved Stay, And Can Be Saved Again")
    func testAnswersFail() async {
        interactor.currentUser = UserModel(
            userId: "me", submittedDateOfBirth: Date(timeIntervalSince1970: 0), submittedGender: .female, submittedHeightCentimeters: 165
        )
        interactor.currentWeightKilograms = 61.4
        interactor.saveError = URLError(.cannotWriteToFile)
        let presenter = aboutYou()
        presenter.onDayPicked(.light)
        await presenter.onNextPressed()
        #expect(router.alerts == ["Unable to Save Profile"])
        #expect(presenter.stage == .asking(.day))
        #expect(presenter.day == .light)

        interactor.saveError = nil
        await presenter.onNextPressed()
        #expect(interactor.inputs.count == 1)
        #expect(presenter.stage == .notice)
    }

    @Test("Test What Was Answered Before Is Kept")
    func testAnsweredBefore() {
        interactor.currentUser = UserModel(userId: "me", submittedGender: .female, submittedHeightCentimeters: 165)
        interactor.currentWeightKilograms = 61.4
        let presenter = aboutYou()
        #expect(presenter.stage == .asking(.born))
        #expect(presenter.answered == [.sex, .height, .weight])
        #expect(presenter.weight == 61.4)
    }

    @Test("Test Where A Ruler Starts Is Nobody's Answer")
    func testUntouchedRulers() async {
        let presenter = aboutYou()
        for question in [AboutYouPresenter.Question.born, .height, .weight] {
            presenter.onQuestionPressed(question)
            #expect(!presenter.canGoOn)
            #expect(presenter.figure("172 cm") == "?")
            await presenter.onNextPressed()
            #expect(presenter.stage == .asking(question))
        }
        // The same height in feet is no more an answer than it was.
        presenter.onQuestionPressed(.height)
        presenter.onLengthUnitPicked(.inches)
        #expect(!presenter.canGoOn)
        presenter.height = 70
        #expect(presenter.canGoOn)
    }

    @Test("Test A Number Can Be Typed, And Counts Once It Is A Possible One")
    func testTyping() throws {
        let presenter = aboutYou()
        presenter.onQuestionPressed(.weight)
        presenter.onTypePressed()
        var entry = try #require(presenter.typing)
        #expect(!presenter.canGoOn)

        entry.press(.digit(8))
        presenter.onTyped(entry)
        #expect(presenter.figure("75.0") == "8")
        #expect(!presenter.canGoOn)

        entry.press(.digit(2))
        entry.press(.point)
        entry.press(.digit(4))
        presenter.onTyped(entry)
        #expect(presenter.canGoOn)
        #expect(presenter.weight == 82.4)

        // Put away half typed, the last possible number stays.
        presenter.onTypePressed()
        presenter.onTypePressed()
        var second = try #require(presenter.typing)
        second.press(.digit(9))
        presenter.onTyped(second)
        presenter.onTypePressed()
        #expect(presenter.typing == nil)
        #expect(presenter.weight == 82.4)
    }

    @Test("Test Feet And Inches Stay On The Ruler")
    func testTypingHeight() {
        let presenter = aboutYou(isImperial: true)
        presenter.onQuestionPressed(.height)
        #expect(!presenter.canType)
        presenter.onLengthUnitPicked(.centimeters)
        #expect(presenter.canType)
    }

    @Test("Test Inches And Pounds Are Saved In Metric")
    func testUnits() {
        let presenter = aboutYou(isImperial: true)
        presenter.height = 70
        presenter.weight = 180
        #expect(abs(presenter.heightCentimeters - 177.8) < 0.01)
        #expect(abs(presenter.weightKilograms - 81.65) < 0.01)
        #expect(presenter.words(height: 71) == "5′11″")
    }

    @Test("Test Apple Health Fills Only What The Ruler Can Show")
    func testHealth() async {
        let presenter = aboutYou()
        presenter.onQuestionPressed(.height)
        interactor.healthHeight = 20
        await presenter.onFillFromHealthPressed()
        #expect(presenter.fill == .notFound)
        interactor.healthHeight = 183.4
        await presenter.onFillFromHealthPressed()
        #expect(presenter.fill == .idle)
        #expect(presenter.height == 183)
    }

    // MARK: - The first gym

    @Test("Test A Full Gym Is Saved As The Usual One")
    func testFullGym() async throws {
        let presenter = GymPickPresenter(interactor: interactor, router: router, usesPounds: false)
        await presenter.onSavePressed()
        let gym = try #require(interactor.gyms.first)
        #expect(interactor.favourites == [gym.id])
        #expect(gym.loadableBars.contains { $0.isActive })
        #expect(router.racks.isEmpty)
    }

    @Test("Test A Home Gym Starts Empty And Goes On To Its Rack")
    func testHomeGym() async throws {
        let presenter = GymPickPresenter(interactor: interactor, router: router, usesPounds: true)
        presenter.onPicked(.home)
        await presenter.onSavePressed()
        let gym = try #require(router.racks.first)
        #expect(!gym.loadableBars.contains { $0.isActive })
        #expect(!gym.freeWeights.contains { $0.isActive })
        #expect(!gym.pinLoadedMachines.contains { $0.isActive })
    }
}
