//
//  RacePlanShareTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

@MainActor
@Suite("Sharing a week of the training plan")
struct RacePlanShareTests {

    private let interactor = RacePlanSpyInteractor()
    private let router = RacePlanSpyRouter()

    private func presenter(_ card: RacePlanShareCard = .bar) -> RacePlanSharePresenter {
        RacePlanSharePresenter(interactor: interactor, router: router, weekId: interactor.weekId, card: card)
    }

    private func lift(on day: String, minutes: Double = 50, by author: String = "me") -> WorkoutSessionModel {
        let start = (Date(dayKey: day) ?? .distantPast).addingTimeInterval(18 * 3600)
        return WorkoutSessionModel(authorId: author, name: "Upper", dateCreated: start, endedAt: start.addingTimeInterval(minutes * 60), exercises: [])
    }

    // MARK: - What a card says

    @Test("It counts what was done, lifts from the program included, and nobody else's")
    func whatWasDone() throws {
        interactor.train(1, in: RacePlanSpyInteractor.monday...RacePlanSpyInteractor.monday)
        interactor.workoutSessions = [
            lift(on: "2027-03-08"), lift(on: "2027-03-11"), lift(on: "2027-03-15"), lift(on: "2027-03-09", by: "friend")
        ]
        let content = try #require(presenter().content)
        #expect(content.sessions.filter { $0.sport == nil }.map(\.day) == ["2027-03-08", "2027-03-11"])
        #expect(content.sessions.map(\.day) == content.sessions.map(\.day).sorted())
        #expect(content.minutes == interactor.week?.matches.doneMinutes)
        #expect(content.number == 10)
        #expect(content.weekCount == interactor.racePlan?.weeks.count)
        #expect(content.cards == [.bar, .road, .sports])
    }

    @Test("The weeks to go are those left once this one is over, so that they add up with its number")
    func countdown() throws {
        interactor.train(1, in: RacePlanSpyInteractor.monday...RacePlanSpyInteractor.monday)
        let content = try #require(presenter().content)
        #expect(content.countdown == .weeks(15, .half))
        #expect(content.number + 15 == content.weekCount)
        #expect(content.countdownWords == "15 weeks to the 70.3")
        #expect(content.headline == .init(figure: "15", words: "weeks", detail: "to the 70.3"))
    }

    @Test("The road is what was done up to this week, and the plan after it")
    func road() throws {
        interactor.train(0.5, in: "2027-01-04"..."2027-03-08")
        let plan = try #require(interactor.racePlan)
        let content = try #require(presenter().content)
        #expect(content.road[9] == content.minutes)
        #expect(content.road[0] < plan.weeks[0].week.minutes)
        #expect(Array(content.road[10...]) == plan.weeks[10...].map(\.week.minutes))
        #expect(content.racePlace == plan.weeks.count - 1)
    }

    @Test("In race week it says so, and counts nothing")
    func raceWeek() throws {
        let plan = try #require(interactor.racePlan)
        let last = try #require(plan.weeks.last)
        interactor.train(1, in: last.week.monday...last.week.monday)
        let content = try #require(interactor.shareContent(ofWeek: last.id))
        #expect(content.countdown == .raceWeek(.half))
        #expect(content.countdownWords == "Race week, 70.3")
        #expect(content.headline.figure == nil)
    }

    @Test("Without a race it says how far into the year it is")
    func noRace() throws {
        interactor.record = .mockWithoutRace
        let plan = try #require(interactor.racePlan)
        let week = try #require(plan.weeks.first)
        interactor.train(1, in: week.week.monday...week.week.monday)
        let content = try #require(interactor.shareContent(ofWeek: week.id))
        #expect(content.countdownWords == nil)
        #expect(content.racePlace == nil)
        #expect(content.headline == .init(figure: "1", words: "of 52 weeks", detail: nil))
        #expect(content.sports.map(\.sport) == [.ride, .run])
    }

    @Test("A week of lifts alone has no hours by sport, and an empty one has nothing to share")
    func shortWeeks() throws {
        #expect(presenter().content == nil)
        interactor.workoutSessions = [lift(on: "2027-03-08")]
        let content = try #require(presenter().content)
        #expect(content.cards == [.bar, .road])
        #expect(content.sessionsWord == "session")
        #expect(content.hoursWords == nil)
    }

    // MARK: - Where things go

    @Test("Plates are as tall as their sessions were long, and stay on the card however many there are")
    func plates() throws {
        let few = LoadedBarLayout(RacePlanShareContent.mock.sessions)
        #expect(few.days.count == 7)
        let ride = try #require(few.plates.first { $0.session.minutes == 160 })
        let swim = try #require(few.plates.first { $0.session.minutes == 60 })
        #expect(abs(ride.frame.height / swim.frame.height - 160 / 60) < 0.01)

        let many = LoadedBarLayout((0..<24).map { .init(day: "2027-03-\(22 + $0 / 4)", sport: .run, minutes: $0 == 0 ? 400 : 5) })
        #expect(many.plates.allSatisfy { $0.frame.minX >= 0 && $0.frame.maxX <= 360 && $0.frame.height <= LoadedBarLayout.tallest })
    }

    @Test("The week's words stay on the card and clear of the bars and the flag", arguments: [1, 2, 12, 25, 26, 27])
    func words(number: Int) {
        let layout = RoadLayout(.mock(.weeks(1, .half), number: number))
        let words = layout.words
        let span = words.isLeading ? words.edge...(words.edge + 80) : (words.edge - 80)...words.edge
        #expect(span.lowerBound >= 0 && span.upperBound <= 360)
        #expect(layout.bars.filter { $0.maxX > span.lowerBound && $0.minX < span.upperBound }.allSatisfy { $0.minY > words.bottom })
        if let pole = layout.pole { #expect(span.upperBound <= pole.x - RoadLayout.flagSize.width || words.isLeading) }
    }

    // MARK: - Sharing

    @Test("Each card is a 1080 by 1350 picture", arguments: RacePlanShareCard.allCases, [ColorScheme.light, .dark])
    func rendering(card: RacePlanShareCard, colorScheme: ColorScheme) throws {
        let image = try #require(RacePlanShareCardView.render(.mock, as: card, in: colorScheme))
        #expect(image.cgImage?.width == 1080)
        #expect(image.cgImage?.height == 1350)
    }

    @Test("A picture has the app's accent, not the system's blue", arguments: [(ColorScheme.light, UInt8(0)), (.dark, 255)])
    func accent(colorScheme: ColorScheme, expected: UInt8) throws {
        // The run's band, which is the accent, fills the bottom of this card.
        let image = try #require(RacePlanShareCardView.render(.mock, as: .sports, in: colorScheme)?.cgImage)
        let corner = try #require(image.cropping(to: CGRect(x: 5, y: image.height - 5, width: 1, height: 1)))
        var pixel = [UInt8](repeating: 128, count: 4)
        let context = try #require(CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(corner, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(pixel.prefix(3).allSatisfy { $0 == expected })
    }

    @Test("Share hands over the card on screen")
    func sharing() {
        interactor.train(1, in: RacePlanSpyInteractor.monday...RacePlanSpyInteractor.monday)
        let presenter = presenter()
        presenter.card = .road
        presenter.onSharePressed(in: .light)
        #expect(router.sharedItems.count == 1)
        #expect(interactor.trackedEventNames == ["RacePlanShare_Share_Road"])
    }

    @Test("The week offers to share once something is done")
    func wayIn() {
        let week = RacePlanWeekPresenter(interactor: interactor, router: router, weekId: interactor.weekId, now: { RacePlanSpyInteractor.now })
        #expect(!week.canShare)
        interactor.train(1, in: RacePlanSpyInteractor.monday...RacePlanSpyInteractor.monday)
        #expect(week.canShare)
        week.onSharePressed()
        #expect(router.shown == ["share \(interactor.weekId)"])
    }
}
