//
//  RackDrawings.swift
//  Compound
//
//  A gym's plates, bars, dumbbells and bands, drawn by their weight. They are pictures of the thing,
//  so they keep its color in light and dark.
//

import SwiftUI

/// The colors an owner can give a plate or a band, as they are stored.
enum RackColour {
    static let band: [Color] = [.yellow, .red, .green, .blue, .purple, .orange, .gray, .black]

    /// What a plate of this weight usually is, from the colors of competition plates.
    static func ofPlate(_ weight: Double, unit: ExerciseWeightUnit) -> Color {
        let heavy: [Double] = unit == .kilograms ? [25, 20, 15, 10] : [55, 45, 35, 25]
        guard let place = heavy.firstIndex(where: { abs($0 - weight) < 0.001 }) else { return .gray }
        return [Color.red, .blue, .yellow, .green][place]
    }

    static func name(of colour: Color) -> String {
        switch colour {
        case .red: String(localized: "Red")
        case .orange: String(localized: "Orange")
        case .yellow: String(localized: "Yellow")
        case .green: String(localized: "Green")
        case .blue: String(localized: "Blue")
        case .purple: String(localized: "Purple")
        case .gray: String(localized: "Gray")
        case .black: String(localized: "Black")
        default: String(localized: "Color")
        }
    }

    /// A plate's own color, or the usual one where none was chosen: gray is what a plate starts with.
    static func ofItem(_ hex: String?, kind: RackKind, weight: Double, unit: ExerciseWeightUnit) -> Color {
        let own = stored(hex)
        guard kind == .plate, own == .gray || own.asHex().caseInsensitiveCompare(Color.gray.asHex()) == .orderedSame else { return own }
        return ofPlate(weight, unit: unit)
    }

    static func stored(_ hex: String?) -> Color {
        guard let hex, !hex.isEmpty else { return .gray }
        return Color(hex: hex)
    }
}

/// How large something is drawn: from small to full by its weight, against the heaviest there is.
enum RackScale {
    static func share(_ kilograms: Double, heaviest: Double) -> Double {
        guard heaviest > 0 else { return 1 }
        return 0.45 + 0.55 * min(max(kilograms / heaviest, 0), 1).squareRoot()
    }
}

/// A plate from the front, with its weight on it.
struct RackPlateDrawing: View {
    /// `nil` leaves it blank, where the figure is right under it.
    var figure: String?
    let colour: Color
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(colour)
            Circle().strokeBorder(Color.inkPrimary.opacity(0.18), lineWidth: max(1.5, size * 0.06))
            if let figure {
                Text(verbatim: figure)
                    .plateFont(.noteStrong)
                    .foregroundStyle(.onMetric)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(Spacing.xs)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            } else {
                Circle().fill(Color.canvas).frame(width: size * 0.16)
            }
        }
        .frame(width: size, height: size)
    }
}

/// A bar from the side: its sleeves, collars and grip.
struct RackBarDrawing: View {
    let width: CGFloat
    var ink: Color = .inkTertiary

    private var height: CGFloat { max(width * 0.12, 14) }

    var body: some View {
        HStack(spacing: 0) {
            sleeve
            collar
            Rectangle().fill(ink).frame(height: height * 0.4)
            collar
            sleeve
        }
        .frame(width: width, height: height * 1.6)
    }

    private var sleeve: some View {
        RoundedRectangle(cornerRadius: Radius.s, style: .continuous).fill(ink).frame(width: width * 0.22, height: height)
    }

    private var collar: some View {
        Capsule().fill(Color.inkSecondary).frame(width: max(width * 0.025, 3), height: height * 1.6)
    }
}

/// A dumbbell: two plates a side.
struct RackDumbbellDrawing: View {
    let height: CGFloat

    var body: some View {
        HStack(spacing: height * 0.03) {
            head(0.78)
            head(1)
            Rectangle().fill(Color.inkTertiary).frame(width: height * 0.6, height: height * 0.14)
            head(1)
            head(0.78)
        }
    }

    private func head(_ share: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: height * 0.08, style: .continuous)
            .fill(Color.inkSecondary)
            .frame(width: height * 0.2, height: height * share)
    }
}

/// A loop band, thicker for stronger.
struct RackBandDrawing: View {
    let colour: Color
    let width: CGFloat
    /// 0 to 1, how strong it is among the others.
    let strength: Double

    var body: some View {
        Capsule()
            .strokeBorder(colour, lineWidth: width * (0.06 + 0.1 * min(max(strength, 0), 1)))
            .overlay { Capsule().strokeBorder(Color.inkPrimary.opacity(0.18), lineWidth: 1) }
            .frame(width: width, height: width * 0.42)
    }
}

/// Any of the four, at the size a rack or a page asks for.
struct RackDrawing: View {
    let kind: RackKind
    let kilograms: Double
    let heaviest: Double
    let colour: Color
    var figure: String?
    /// The height the heaviest one takes.
    let height: CGFloat

    private var share: CGFloat { CGFloat(RackScale.share(kilograms, heaviest: heaviest)) }

    var body: some View {
        switch kind {
        case .plate: RackPlateDrawing(figure: figure, colour: colour, size: height * share)
        case .bar: RackBarDrawing(width: height * 2.4 * share)
        case .dumbbell: RackDumbbellDrawing(height: height * share)
        case .band: RackBandDrawing(colour: colour, width: height * 1.6, strength: heaviest > 0 ? kilograms / heaviest : 1)
        }
    }
}

extension RackKind {
    var title: String {
        switch self {
        case .plate: String(localized: "Plates")
        case .bar: String(localized: "Bars")
        case .dumbbell: String(localized: "Dumbbells")
        case .band: String(localized: "Bands")
        }
    }

    var oneTitle: String {
        switch self {
        case .plate: String(localized: "Plate")
        case .bar: String(localized: "Bar")
        case .dumbbell: String(localized: "Dumbbell")
        case .band: String(localized: "Band")
        }
    }
}

#Preview {
    VStack(spacing: Spacing.xl) {
        HStack {
            ForEach([25.0, 20, 15, 10, 5, 1.25], id: \.self) {
                RackDrawing(
                    kind: .plate, kilograms: $0, heaviest: 25, colour: RackColour.ofPlate($0, unit: .kilograms), figure: $0.formatted(), height: 52
                )
            }
        }
        RackDrawing(kind: .bar, kilograms: 20, heaviest: 20, colour: .gray, height: 100)
        RackDrawing(kind: .dumbbell, kilograms: 20, heaviest: 20, colour: .gray, height: 100)
        RackDrawing(kind: .band, kilograms: 20, heaviest: 40, colour: .green, height: 100)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.canvas)
}
