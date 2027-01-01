//
//  BlockedWordsTests.swift
//  CompoundUnitTests
//

import Testing
@testable import Compound

/// The words kept out of comments, names and titles. The samples are in ROT13, as the list is.
struct BlockedWordsTests {

    private func decode(_ text: String) -> String {
        String(text.map { letter in
            guard let value = letter.asciiValue, (97...122).contains(value) else { return letter }
            return Character(UnicodeScalar(97 + (value - 97 + 13) % 26))
        })
    }

    @Test("A slur is found in capitals, with an accent, in the plural and with digits for letters")
    func found() {
        #expect(BlockedWords.contains(in: "You " + decode("snttbg").uppercased() + "!"))
        #expect(BlockedWords.contains(in: decode("snttbg") + "s"))
        #expect(BlockedWords.contains(in: decode("snttbg").replacing("o", with: "0")))
        #expect(BlockedWords.contains(in: "x_" + decode("snttbg") + "_99"))
        #expect(BlockedWords.contains(in: decode("znevpba").replacing("on", with: "ón")))
    }

    @Test("A threat is found across its words")
    func phrase() {
        #expect(BlockedWords.contains(in: "just " + decode("xvyy lbhefrys") + "."))
        #expect(!BlockedWords.contains(in: "Don't kill the last set, pace yourself"))
    }

    @Test("Ordinary words, swearing and names pass", arguments: [
        "", "Strong!", "That was fucking heavy", "Grape and spice", "Van Dyke", "Marica", "Hace 5 semanas", "100 kg x 5", "💪💪"
    ])
    func passes(text: String) {
        #expect(!BlockedWords.contains(in: text))
    }
}
