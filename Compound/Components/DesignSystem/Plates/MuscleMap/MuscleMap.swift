//
//  MuscleMap.swift
//  Compound
//

import SwiftUI

/// How strongly a muscle is lit. Always beside the figures: the map alone says nothing to VoiceOver.
enum MuscleShade: Sendable {
    case full, soft

    var color: Color { self == .full ? Color.Metric.muscleGroups : .muscleSoft }
}

/// The body, front and back, with the muscles that were trained lit. Give it `onPick` and each muscle can
/// be tapped; the same must be offered in a list, which is what VoiceOver uses.
struct MuscleMap: View {
    let shades: [Muscles: MuscleShade]
    var sides: [BodySide] = BodySide.allCases
    var onPick: ((Muscles) -> Void)?

    @Environment(\.bodyFigure) private var bodyFigure

    private var box: CGSize { CGSize(width: BodySide.size.width * CGFloat(sides.count), height: BodySide.size.height) }

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / box.width
            Canvas { context, _ in
                context.scaleBy(x: scale, y: scale)
                for (place, side) in sides.enumerated() {
                    context.drawLayer { layer in
                        layer.translateBy(x: BodySide.size.width * CGFloat(place), y: 0)
                        BodyDrawing.draw(side, of: bodyFigure, shades: shades, in: &layer)
                    }
                }
            }
            .contentShape(.rect)
            .gesture(tap(scale: scale), isEnabled: onPick != nil)
        }
        .aspectRatio(box.width / box.height, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func tap(scale: CGFloat) -> some Gesture {
        SpatialTapGesture().onEnded { tap in
            guard scale > 0 else { return }
            let point = CGPoint(x: tap.location.x / scale, y: tap.location.y / scale)
            if let muscle = Self.muscle(at: point, sides: sides, of: bodyFigure) { onPick?(muscle) }
        }
    }

    /// The muscle drawn at a point, in the drawing's own units.
    static func muscle(at point: CGPoint, sides: [BodySide], of figure: BodyFigure = .man) -> Muscles? {
        let place = Int(point.x / BodySide.size.width)
        guard point.x >= 0, sides.indices.contains(place) else { return nil }
        let inside = CGPoint(x: point.x - BodySide.size.width * CGFloat(place), y: point.y)
        return sides[place].muscles(of: figure).first { $0.value.contains(inside) }?.key
    }
}

private enum BodyDrawing {
    /// The figure under the muscles, and a muscle nothing trained.
    static let bodyOpacity = 0.16
    static let untrained = 0.62
    /// Closes the gaps between the parts of the figure.
    static let seam: CGFloat = 5

    static func draw(_ side: BodySide, of figure: BodyFigure, shades: [Muscles: MuscleShade], in context: inout GraphicsContext) {
        context.drawLayer { layer in
            let silhouette = side.silhouette(of: figure)
            layer.opacity = bodyOpacity
            // One flat color inside the layer, so that overlapping parts don't darken each other.
            layer.drawLayer { flat in
                flat.fill(silhouette, with: .color(.inkPrimary), style: FillStyle(eoFill: false))
                flat.stroke(silhouette, with: .color(.inkPrimary), style: StrokeStyle(lineWidth: seam, lineJoin: .round))
            }
        }
        for (muscle, path) in side.muscles(of: figure) {
            if let shade = shades[muscle] {
                context.fill(path, with: .color(shade.color))
            } else {
                context.fill(path, with: .color(.surface.opacity(untrained)))
            }
        }
    }
}

/// What an exercise works, to draw in place of a picture it doesn't have.
struct MuscleFocus: Equatable {
    let shades: [Muscles: MuscleShade]

    init(_ muscles: [Muscles: MuscleTargetType]) {
        shades = muscles.mapValues { $0 == .primary ? .full : .soft }
    }

    init(_ exercise: ExerciseModel) { self.init(exercise.muscleGroups) }

    /// The side that shows more of its main muscles, and the square round them. Nil when the drawing has none.
    func frame(_ figure: BodyFigure = .man) -> (side: BodySide, square: CGRect)? {
        let main = shades.filter { $0.value == .full }.keys
        let shown = main.isEmpty ? Array(shades.keys) : Array(main)
        func drawn(_ side: BodySide) -> [Path] { shown.compactMap { side.muscles(of: figure)[$0] } }
        let side: BodySide = drawn(.back).count > drawn(.front).count ? .back : .front
        let paths = drawn(side)
        guard let first = paths.first else { return nil }
        let bounds = paths.dropFirst().reduce(first.boundingRect) { $0.union($1.boundingRect) }
        let length = max(Self.closest, bounds.height * Self.room)
        let top = max(4, min(bounds.midY - length / 2, BodySide.size.height - length))
        return (side, CGRect(x: BodySide.size.width / 2 - length / 2, y: top, width: length, height: length))
    }

    private static let closest: CGFloat = 170
    private static let room: CGFloat = 1.5
}

/// The body, close up, with what an exercise works lit.
struct MuscleCloseUp: View {
    let focus: MuscleFocus

    @Environment(\.bodyFigure) private var bodyFigure

    var body: some View {
        if let frame = focus.frame(bodyFigure) {
            Canvas { context, size in
                let scale = min(size.width, size.height) / frame.square.width
                context.translateBy(x: size.width / 2, y: 0)
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: -frame.square.midX, y: -frame.square.minY)
                BodyDrawing.draw(frame.side, of: bodyFigure, shades: focus.shades, in: &context)
            }
            .mask { RoundedRectangle(cornerRadius: Radius.m, style: .continuous) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

#Preview {
    VStack {
        MuscleMap(shades: [.chest: .full, .triceps: .soft, .lats: .full, .quads: .soft])
        MuscleCloseUp(focus: MuscleFocus([.lats: .primary, .biceps: .secondary])).frame(width: 120, height: 120)
    }
    .padding()
    .background(Color.surface)
}

#Preview("Woman") {
    MuscleMap(shades: [.chest: .full, .triceps: .soft, .glutes: .full, .quads: .soft])
        .padding()
        .background(Color.surface)
        .environment(\.bodyFigure, .woman)
}
