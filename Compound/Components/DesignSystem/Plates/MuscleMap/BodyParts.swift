//
//  BodyParts.swift
//  Compound
//
//  How the muscle map's drawing goes together. Its shapes are Claude's own, in BodyParts+Shapes.swift.
//

import SwiftUI

/// One muscle's shape: x from the middle line, then y, over and over. A muscle can have several.
struct BodyPart: Sendable {
    let muscle: Muscles
    let points: [CGFloat]

    /// The shape on one side of a middle line at 80.
    func path(isLeft: Bool) -> Path {
        Path.closed(Path.corners(points, isLeft: isLeft))
    }
}

private extension Path {
    static func corners(_ points: [CGFloat], isLeft: Bool) -> [CGPoint] {
        stride(from: 0, to: points.count - 1, by: 2).map { index in
            CGPoint(x: 80 + (isLeft ? -points[index] : points[index]), y: points[index + 1])
        }
    }

    static func closed(_ corners: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(corners)
        path.closeSubpath()
        return path
    }

    /// Down one side of the middle line and up the other, from an outline that starts and ends on it.
    static func mirrored(_ points: [CGFloat]) -> Path {
        closed(corners(points, isLeft: false) + corners(points, isLeft: true).reversed())
    }
}

/// One side of the body, in a box of 160 by 446.
enum BodySide: CaseIterable, Sendable {
    case front, back

    static let size = CGSize(width: 160, height: 446)

    /// Every muscle's own shapes, both halves.
    func muscles(of figure: BodyFigure) -> [Muscles: Path] {
        switch (self, figure) {
        case (.front, .man): Self.frontMuscles
        case (.back, .man): Self.backMuscles
        case (.front, .woman): Self.womanFrontMuscles
        case (.back, .woman): Self.womanBackMuscles
        }
    }

    /// The body under the muscles, without its hair.
    func silhouette(of figure: BodyFigure) -> Path {
        switch (self, figure) {
        case (.front, .man): Self.frontSilhouette
        case (.back, .man): Self.backSilhouette
        case (.front, .woman): Self.womanFrontSilhouette
        case (.back, .woman): Self.womanBackSilhouette
        }
    }

    func hair(of figure: BodyFigure) -> Path {
        switch (self, figure) {
        case (.front, .man): Self.frontHair
        case (.back, .man): Self.backHair
        case (.front, .woman): Self.womanFrontHair
        case (.back, .woman): Self.womanBackHair
        }
    }

    private static let frontMuscles = joined(ManParts.front)
    private static let backMuscles = joined(ManParts.back)
    private static let womanFrontMuscles = joined(WomanParts.front)
    private static let womanBackMuscles = joined(WomanParts.back)

    private static let frontSilhouette = Path.mirrored(ManParts.frontOutline)
    private static let backSilhouette = Path.mirrored(ManParts.backOutline)
    private static let womanFrontSilhouette = Path.mirrored(WomanParts.frontOutline)
    private static let womanBackSilhouette = Path.mirrored(WomanParts.backOutline)

    private static let frontHair = Path.mirrored(ManParts.frontHair)
    private static let backHair = Path.mirrored(ManParts.backHair)
    private static let womanFrontHair = Path.mirrored(WomanParts.frontHair)
    private static let womanBackHair = Path.mirrored(WomanParts.backHair)

    private static func joined(_ parts: [BodyPart]) -> [Muscles: Path] {
        var all: [Muscles: Path] = [:]
        for part in parts {
            all[part.muscle, default: Path()].addPath(part.path(isLeft: false))
            all[part.muscle, default: Path()].addPath(part.path(isLeft: true))
        }
        return all
    }
}
