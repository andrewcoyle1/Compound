//
//  KeypadBindingTests.swift
//  CompoundUnitTests
//

import SwiftUI
import Testing
@testable import Compound

@MainActor
struct KeypadBindingTests {

    @MainActor
    private final class Typing {
        var entry: KeypadEntry?
        init(_ entry: KeypadEntry?) { self.entry = entry }
        var binding: Binding<KeypadEntry?> { Binding(get: { self.entry }, set: { self.entry = $0 }) }
    }

    /// SwiftUI reads a keypad's binding once more as it closes. That used to end the app.
    @Test("Test A Keypad That Has Closed Can Still Be Read")
    func testAKeypadThatHasClosedCanStillBeRead() throws {
        let typing = Typing(KeypadEntry(12, fractionDigits: 1))
        let binding = try #require(Binding(whileTyping: typing.binding))

        binding.wrappedValue.press(.digit(7))
        #expect(typing.entry?.text == "7")

        typing.entry = nil
        #expect(binding.wrappedValue.text == "12")
        binding.wrappedValue.press(.digit(3))
        #expect(typing.entry == nil)
    }

    @Test("Test Nothing Typed Is No Binding")
    func testNothingTypedIsNoBinding() {
        let binding = Binding(whileTyping: Typing(nil).binding)
        #expect(binding?.wrappedValue == nil)
    }
}
