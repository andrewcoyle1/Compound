//
//  FeedbackPresenterTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
import UIKit
@testable import Compound

/// Feedback goes out of the app, so what matters is that it holds only what the page showed, and that a
/// person's words aren't lost when Mail can't take them.
@MainActor
struct FeedbackPresenterTests {

    private final class Interactor: SpyGlobalInteractor, FeedbackInteractor { }

    private final class Router: SpyScreenRouter, FeedbackRouter {
        private(set) var shared: [Any] = []
        func showShareSheet(items: [Any]) { shared = items }
    }

    @MainActor
    private struct Screen {
        let presenter: FeedbackPresenter
        let interactor = Interactor()
        let router = Router()

        init(picture: UIImage? = nil, hasMail: Bool = true) {
            presenter = FeedbackPresenter(
                interactor: interactor, router: router, delegate: FeedbackDelegate(picture: picture), facts: .sample, hasMail: hasMail
            )
        }
    }

    private static func picture(_ size: CGSize = CGSize(width: 10, height: 20)) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { $0.fill(CGRect(origin: .zero, size: size)) }
    }

    @Test("Test There Must Be Words Or A Picture")
    func testThereMustBeWordsOrAPicture() {
        let screen = Screen()
        screen.presenter.text = "  \n"
        #expect(!screen.presenter.canSend)
        screen.presenter.onSendPressed()
        #expect(screen.presenter.mail == nil)

        screen.presenter.text = "It froze"
        #expect(screen.presenter.canSend)
        #expect(Screen(picture: Self.picture()).presenter.canSend)
    }

    @Test("Test The Mail Holds The Words And The Facts On The Page")
    func testTheMailHoldsTheWordsAndTheFacts() throws {
        let screen = Screen(picture: Self.picture())
        screen.presenter.text = "The rest timer stopped.\n"
        screen.presenter.onSendPressed()

        let mail = try #require(screen.presenter.mail)
        #expect(mail.subject == "Compound feedback 1.3.0 (7)")
        #expect(mail.body == """
        The rest timer stopped.

        ---
        Version: 1.3.0 (7)
        Device: iPhone17,1
        System: iOS 26.5
        Language: es-ES
        Time: 1970-01-01T00:00:00Z
        """)
        #expect(mail.pictureData != nil)
    }

    @Test("Test A Picture Taken Out Is Not Sent")
    func testAPictureTakenOutIsNotSent() throws {
        let screen = Screen(picture: Self.picture())
        screen.presenter.text = "Hello"
        screen.presenter.onRemovePicturePressed()
        screen.presenter.onSendPressed()

        #expect(try #require(screen.presenter.mail).pictureData == nil)
    }

    @Test("Test A Large Photo Is Made Smaller, And A Small One Is Left Alone")
    func testALargePhotoIsMadeSmaller() {
        let screen = Screen()
        screen.presenter.onPictureChosen(Self.picture(CGSize(width: 4_800, height: 2_400)))
        #expect(screen.presenter.picture?.size == CGSize(width: 2_400, height: 1_200))

        screen.presenter.onPictureChosen(Self.picture())
        #expect(screen.presenter.picture?.size == CGSize(width: 10, height: 20))
    }

    @Test("Test Without Mail It Goes To Another App, With The Address")
    func testWithoutMailItGoesToAnotherApp() throws {
        let screen = Screen(picture: Self.picture(), hasMail: false)
        screen.presenter.text = "Hello"
        screen.presenter.onSendPressed()

        #expect(screen.presenter.mail == nil)
        #expect(screen.router.shared.count == 2)
        #expect(try #require(screen.router.shared.first as? String).hasPrefix("To: \(Constants.supportEmail)\n"))
        #expect(screen.router.environmentDismissals == 0)
    }

    @Test("Test Only A Sent Or Saved Mail Closes The Page", arguments: [
        (FeedbackMailView.Outcome.sent, 1, 0), (.saved, 1, 0), (.cancelled, 0, 0), (.failed, 0, 1)
    ])
    func testOnlyASentOrSavedMailClosesThePage(outcome: FeedbackMailView.Outcome, closes: Int, alerts: Int) {
        let screen = Screen()
        screen.presenter.text = "Hello"
        screen.presenter.onSendPressed()
        screen.presenter.onMailFinished(outcome)

        #expect(screen.presenter.mail == nil)
        #expect(screen.presenter.text == "Hello")
        #expect(screen.router.environmentDismissals == closes)
        #expect(screen.router.alertTitles.count == alerts)
        #expect(screen.interactor.shownToasts.count == (outcome == .sent ? 1 : 0))
    }

    @Test("Test Closing Asks Only When There Are Words To Lose")
    func testClosingAsksOnlyWhenThereAreWords() {
        let empty = Screen(picture: Self.picture())
        empty.presenter.onClosePressed()
        #expect(empty.router.environmentDismissals == 1)

        let written = Screen()
        written.presenter.text = "Hello"
        #expect(written.presenter.hasUnsavedWords)
    }

    @Test("Test A Build From Xcode Offers Screenshots")
    func testABuildFromXcodeOffersScreenshots() {
        #expect(Utilities.isTestBuild)
    }

    @Test("Test Statistics Never Hold The Words")
    func testStatisticsNeverHoldTheWords() {
        let screen = Screen()
        screen.presenter.text = "My weight is wrong"
        screen.presenter.onSendPressed()

        let parameters = screen.interactor.lastParameters["FeedbackView_Send_Press"]
        #expect(parameters?.keys.sorted() == ["has_mail", "has_picture"])
    }
}

private extension FeedbackFacts {
    static let sample = FeedbackFacts(
        version: "1.3.0 (7)", device: "iPhone17,1", system: "iOS 26.5", language: "es-ES", date: Date(timeIntervalSince1970: 0)
    )
}
