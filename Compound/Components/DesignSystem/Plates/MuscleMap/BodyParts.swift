//
//  BodyParts.swift
//  Compound
//
//  How the muscle map's drawing goes together. Its shapes are Claude's own, in BodyParts+Shapes.swift.
//

import SwiftUI

/// One shape of the drawing: x from the middle line, then y, over and over. A muscle can have several.
struct BodyPart: Sendable {
    /// Nil for a hand, a knee or a foot.
    let muscle: Muscles?
    let points: [CGFloat]

    /// A closed smooth curve through the points, on one side of a middle line at 80.
    func path(isLeft: Bool) -> Path {
        let corners = stride(from: 0, to: points.count - 1, by: 2).map { index in
            CGPoint(x: 80 + (isLeft ? -points[index] : points[index]), y: points[index + 1])
        }
        let count = corners.count
        var path = Path()
        guard let first = corners.first else { return path }
        path.move(to: first)
        for index in corners.indices {
            let before = corners[(index + count - 1) % count]
            let from = corners[index]
            let end = corners[(index + 1) % count]
            let after = corners[(index + 2) % count]
            let control1 = CGPoint(x: from.x + (end.x - before.x) / 6, y: from.y + (end.y - before.y) / 6)
            let control2 = CGPoint(x: end.x - (after.x - from.x) / 6, y: end.y - (after.y - from.y) / 6)
            path.addCurve(to: end, control1: control1, control2: control2)
        }
        path.closeSubpath()
        return path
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

    /// What joins the muscles up: the head, the torso, the limbs, and the parts that are no muscle.
    func silhouette(of figure: BodyFigure) -> Path {
        switch (self, figure) {
        case (.front, .man): Self.frontSilhouette
        case (.back, .man): Self.backSilhouette
        case (.front, .woman): Self.womanFrontSilhouette
        case (.back, .woman): Self.womanBackSilhouette
        }
    }

    private static let frontMuscles = joined(ManParts.front)
    private static let backMuscles = joined(ManParts.back)
    private static let womanFrontMuscles = joined(WomanParts.front)
    private static let womanBackMuscles = joined(WomanParts.back)

    private static let frontSilhouette = outline(ManParts.joints + ManParts.front, head: ManParts.head)
    private static let backSilhouette = outline(ManParts.joints + ManParts.back, head: ManParts.head)
    private static let womanFrontSilhouette = outline(
        WomanParts.joints + WomanParts.front, head: WomanParts.head, hair: WomanParts.hair.path(isLeft: false)
    )
    private static let womanBackSilhouette = outline(
        WomanParts.joints + WomanParts.back, head: WomanParts.head, hair: WomanParts.hair.path(isLeft: true)
    )

    private static func joined(_ parts: [BodyPart]) -> [Muscles: Path] {
        var all: [Muscles: Path] = [:]
        for part in parts {
            guard let muscle = part.muscle else { continue }
            all[muscle, default: Path()].addPath(part.path(isLeft: false))
            all[muscle, default: Path()].addPath(part.path(isLeft: true))
        }
        return all
    }

    private static func outline(_ parts: [BodyPart], head: CGRect, hair: Path? = nil) -> Path {
        var path = Path(ellipseIn: head)
        if let hair { path.addPath(hair) }
        for part in parts {
            path.addPath(part.path(isLeft: false))
            path.addPath(part.path(isLeft: true))
        }
        return path
    }
}
