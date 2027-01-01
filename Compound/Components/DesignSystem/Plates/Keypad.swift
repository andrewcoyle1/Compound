//
//  Keypad.swift
//  Compound
//

import SwiftUI

/// What has been typed on a `Keypad`. It opens on the value the ruler had, and the first digit replaces
/// it, as typing over a selection does.
struct KeypadEntry: Equatable {
    enum Key: Hashable {
        case digit(Int)
        case point
        case delete
    }

    /// With a point, whatever the locale; `display` writes the locale's own.
    private(set) var text: String
    private(set) var isFresh = true
    let fractionDigits: Int
    let wholeDigits: Int

    init(_ value: Double, fractionDigits: Int, wholeDigits: Int = 4) {
        self.fractionDigits = max(0, fractionDigits)
        self.wholeDigits = max(1, wholeDigits)
        text = value.formatted(
            .number.grouping(.never).precision(.fractionLength(0...max(0, fractionDigits))).locale(Locale(identifier: "en_US_POSIX"))
        )
    }

    var value: Double { Double(text) ?? 0 }

    func display(locale: Locale = .autoupdatingCurrent) -> String {
        text.replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".")
    }

    /// Whether the key did anything. One that didn't gets no tap.
    @discardableResult
    mutating func press(_ key: Key) -> Bool {
        let before = self
        switch key {
        case .digit(let digit): add(digit)
        case .point: addPoint()
        case .delete: delete()
        }
        isFresh = false
        return before.text != text
    }

    private mutating func add(_ digit: Int) {
        if isFresh || text == "0" {
            text = String(digit)
            return
        }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let hasRoom = parts.count == 2 ? parts[1].count < fractionDigits : parts[0].count < wholeDigits
        if hasRoom { text.append(String(digit)) }
    }

    private mutating func addPoint() {
        guard fractionDigits > 0 else { return }
        if isFresh { text = "0" }
        if !text.contains(".") { text.append(".") }
    }

    private mutating func delete() {
        text = isFresh || text.count <= 1 ? "0" : String(text.dropLast())
    }
}

/// The keypad in the foot, for typing a number instead. It takes the ruler's place inside the same card,
/// so the system's keyboard never covers what is being edited. Give it the entry being typed; the fields
/// above it are `KeypadField`.
struct Keypad: View {
    /// Keeps the number. It has a key of its own because "Set" alone is a workout's.
    static var setTitle: String { String(localized: "keypad.set", defaultValue: "Set") }

    @Binding var entry: KeypadEntry

    @State private var presses = 0

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(1..<10) { digit in key(.digit(digit)) }
            if entry.fractionDigits > 0 { key(.point) } else { Color.clear }
            key(.digit(0))
            key(.delete)
        }
        // The keys can't grow without hiding what they are typing into.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.impact(weight: .light), trigger: presses)
    }

    private func key(_ key: KeypadEntry.Key) -> some View {
        Button {
            if entry.press(key) { presses += 1 }
        } label: {
            face(key)
                .plateFont(.figure)
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.key)
                .background {
                    if case .digit = key {
                        RoundedRectangle(cornerRadius: PlateMetrics.keyRadius, style: .continuous).fill(.quietFill)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .foregroundStyle(.inkPrimary)
    }

    @ViewBuilder
    private func face(_ key: KeypadEntry.Key) -> some View {
        switch key {
        case .digit(let digit):
            Text(digit, format: .number)
        case .point:
            Text(verbatim: Locale.autoupdatingCurrent.decimalSeparator ?? ".").accessibilityLabel("Decimal point")
        case .delete:
            Image(systemName: Symbol.deleteBackward).accessibilityLabel("Delete")
        }
    }
}

extension Binding where Value == KeypadEntry {
    /// What is being typed, for as long as something is. `Binding($typing)` does the same but crashes when the
    /// keypad closes: SwiftUI reads it once more on the way out, when there is nothing left to unwrap.
    init?(whileTyping typing: Binding<KeypadEntry?>) {
        guard let last = typing.wrappedValue else { return nil }
        self.init(
            get: { typing.wrappedValue ?? last },
            // A key pressed as the keypad leaves doesn't open it again.
            set: { if typing.wrappedValue != nil { typing.wrappedValue = $0 } }
        )
    }
}

/// A number over the keypad. The one being typed is ringed.
struct KeypadField: View {
    let text: String
    let unit: String
    let isTyping: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Figure(text, unit: unit, font: .footFigure)
                .padding(.horizontal, Spacing.l)
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                .background(.quietFill)
                .plateSurfaceRing(isTyping)
        }
        .buttonStyle(.platePress)
        .foregroundStyle(.inkPrimary)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityAddTraits(isTyping ? .isSelected : [])
    }
}

/// Changes a ruler for the keypad, and back.
struct RulerKeypadButton: View {
    let isTyping: Bool
    let onPress: () -> Void

    var body: some View {
        Button(
            isTyping ? String(localized: "Back to the Ruler") : String(localized: "Type It Instead"),
            systemImage: isTyping ? Symbol.ruler : Symbol.keypad,
            action: onPress
        )
        .buttonStyle(.plateQuietWide)
    }
}

private extension View {
    func plateSurfaceRing(_ isOn: Bool) -> some View {
        clipShape(.rect(cornerRadius: PlateMetrics.footPadding, style: .continuous))
            .overlay {
                if isOn {
                    RoundedRectangle(cornerRadius: PlateMetrics.footPadding, style: .continuous)
                        .strokeBorder(.tint, lineWidth: PlateMetrics.ring)
                }
            }
    }
}
