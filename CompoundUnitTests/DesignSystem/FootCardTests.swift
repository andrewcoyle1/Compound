//
//  FootCardTests.swift
//  CompoundUnitTests
//
//  When the foot card folds beside the collapsed tab bar, and into what room.
//

import Testing
import SwiftUI
@testable import Compound

struct FoldedFootTests {

    /// An iPhone 17 Pro's collapsed tab.
    private let tab = CGRect(x: 28, y: 798, width: 48, height: 48)

    private func fold(
        tab: CGRect?,
        windowWidth: CGFloat = 402,
        screenBottom: CGFloat = 791,
        hasAccessory: Bool = false,
        isCompact: Bool = true,
        typeSize: DynamicTypeSize = .large,
        isMirrored: Bool = false
    ) -> FoldedFoot? {
        FoldedFoot(
            tab: tab, windowWidth: windowWidth, screenBottom: screenBottom,
            hasAccessory: hasAccessory, isCompact: isCompact, typeSize: typeSize, isMirrored: isMirrored
        )
    }

    @Test func fillsTheRowBesideTheTab() throws {
        let row = try #require(fold(tab: tab))
        #expect(row.leading == tab.maxX + Spacing.s)
        #expect(row.trailing == tab.minX)
        #expect(row.height == tab.height)
        #expect(row.bottom == tab.maxY)
    }

    @Test func measuresFromTheRightInARightToLeftLanguage() {
        let mirrored = CGRect(x: 402 - tab.maxX, y: tab.minY, width: tab.width, height: tab.height)
        #expect(fold(tab: mirrored, isMirrored: true) == fold(tab: tab))
    }

    @Test func staysWholeWhileTheBarIsWhole() {
        #expect(fold(tab: nil) == nil)
    }

    @Test func leavesTheRoomToAWorkoutOrADraftMeal() {
        #expect(fold(tab: tab, hasAccessory: true) == nil)
    }

    /// A search field in the row would be typed in unseen.
    @Test func staysWholeAboveAKeyboard() {
        #expect(fold(tab: tab, screenBottom: 538) == nil)
    }

    @Test func staysWholeAtRegularWidth() {
        #expect(fold(tab: tab, windowWidth: 1024, isCompact: false) == nil)
    }

    @Test func staysWholeAtTheAccessibilitySizesOnly() {
        #expect(fold(tab: tab, typeSize: .xxxLarge) != nil)
        #expect(fold(tab: tab, typeSize: .accessibility1) == nil)
    }

    @Test func staysWholeWithTooLittleRoom() {
        #expect(fold(tab: tab, windowWidth: 200) == nil)
    }
}

struct TabBarReadingTests {

    private let tab = CGRect(x: 28, y: 798, width: 48, height: 48)

    @Test func aTabBesideOthersIsNotRound() {
        #expect(TabBarReading.isRound(CGSize(width: 48, height: 48)))
        #expect(!TabBarReading.isRound(CGSize(width: 77, height: 54)))
    }

    @Test func believesTheRoundTabAtOnce() {
        #expect(TabBarReading(tab: tab, isRestFree: false).collapsedTab(roundFor: 0) == tab)
    }

    /// If the bar still takes touches there, a card in the gap would lose its taps.
    @Test func stopsBelievingItIfTheRestNeverComesFree() {
        #expect(TabBarReading(tab: tab, isRestFree: false).collapsedTab(roundFor: TabBarReading.settling) == nil)
        #expect(TabBarReading(tab: tab, isRestFree: true).collapsedTab(roundFor: 60) == tab)
    }

    @Test func isWholeWithoutARoundTab() {
        #expect(TabBarReading(tab: nil, isRestFree: true).collapsedTab(roundFor: 0) == nil)
    }
}
