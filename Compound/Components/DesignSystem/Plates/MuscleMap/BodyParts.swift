//
//  BodyParts.swift
//  Compound
//
//  The muscle map's drawing: Claude's own, half a body in points from its middle line, mirrored when drawn.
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

    private static let frontMuscles = joined(frontParts)
    private static let backMuscles = joined(backParts)
    private static let womanFrontMuscles = joined(WomanParts.front)
    private static let womanBackMuscles = joined(WomanParts.back)

    private static let head = CGRect(x: 65.5, y: 11.5, width: 29, height: 41)
    private static let womanHead = CGRect(x: 66.8, y: 12.5, width: 26.4, height: 39)
    private static let frontSilhouette = outline(joints + frontParts, head: head)
    private static let backSilhouette = outline(joints + backParts, head: head)
    private static let womanFrontSilhouette = outline(WomanParts.joints + WomanParts.front, head: womanHead, hair: WomanParts.hair.path(isLeft: false))
    private static let womanBackSilhouette = outline(WomanParts.joints + WomanParts.back, head: womanHead, hair: WomanParts.hair.path(isLeft: true))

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

extension BodySide {
    fileprivate static let joints = [
        BodyPart(muscle: nil, points: [-2, 50, 9, 50, 10, 64, 20, 74, 36, 80, 48, 88, 48, 110, 44, 128, 38, 150, 33, 172, 33, 190, 40, 206, 42, 226, 30, 236, 12, 238, -2, 232]),
        BodyPart(muscle: nil, points: [8, 232, 26, 226, 42, 224, 45, 256, 42, 290, 35, 314, 35, 330, 38, 350, 33, 376, 27, 398, 27, 414, 18, 414, 18, 398, 13, 376, 11, 350, 14, 330, 14, 314, 8, 286, 5, 256]),
        BodyPart(muscle: nil, points: [44, 140, 56, 142, 61, 158, 65, 176, 66, 200, 66, 216, 59, 216, 54, 196, 48, 166])
    ]

    fileprivate static let frontParts = [
        BodyPart(muscle: .neck, points: [0, 56, 10, 54, 11, 66, 18, 76, 8, 82, 0, 84]),
        BodyPart(muscle: .upperTraps, points: [12, 66, 19, 74, 33, 80, 20, 84, 10, 82]),
        BodyPart(muscle: .frontDelts, points: [26, 85, 38, 81, 47, 87, 49, 99, 44, 111, 38, 110, 35, 98]),
        BodyPart(muscle: .sideDelts, points: [43, 82, 54, 88, 61, 100, 61, 114, 55, 121, 50, 112, 52, 98]),
        BodyPart(muscle: .chest, points: [1.5, 92, 12, 86, 24, 87, 33, 98, 37, 112, 30, 122, 17, 127, 6, 125, 1.5, 120]),
        BodyPart(muscle: .biceps, points: [43, 115, 50, 116, 57, 125, 60, 140, 56, 154, 50, 158, 45, 148, 42, 130]),
        BodyPart(muscle: .forearms, points: [50, 162, 58, 155, 65, 168, 68, 186, 65, 207, 58, 208, 52, 188]),
        BodyPart(muscle: nil, points: [58, 212, 66, 211, 70, 222, 68, 236, 63, 240, 58, 230]),
        BodyPart(muscle: .abs, points: [1.5, 129, 10, 130, 16, 134, 16, 145, 8, 147, 1.5, 146]),
        BodyPart(muscle: .abs, points: [1.5, 150, 9, 150, 16, 149, 16, 162, 9, 164, 1.5, 164]),
        BodyPart(muscle: .abs, points: [1.5, 168, 9, 168, 16, 166, 16, 180, 9, 182, 1.5, 182]),
        BodyPart(muscle: .abs, points: [1.5, 186, 9, 186, 16, 184, 16, 200, 10, 216, 4, 226, 1.5, 226]),
        BodyPart(muscle: .obliques, points: [20, 130, 32, 125, 37, 128, 35, 146, 31, 166, 32, 184, 35, 196, 26, 206, 20, 200, 20, 170]),
        BodyPart(muscle: .quads, points: [38, 216, 44, 232, 47, 258, 45, 284, 38, 306, 31, 310, 29, 290, 26, 262, 28, 236]),
        BodyPart(muscle: .quads, points: [25, 236, 26, 256, 26, 280, 27, 300, 24, 314, 15, 314, 9, 298, 9, 280, 14, 258, 20, 240]),
        BodyPart(muscle: .adductors, points: [4, 238, 13, 228, 23, 214, 23, 228, 16, 244, 10, 262, 6, 272, 4, 256]),
        BodyPart(muscle: nil, points: [16, 319, 26, 315, 36, 314, 37, 325, 31, 334, 20, 334, 14, 328]),
        BodyPart(muscle: .calves, points: [33, 337, 39, 344, 41, 360, 37, 380, 31, 398, 28, 384, 30, 358]),
        BodyPart(muscle: .calves, points: [13, 336, 17, 346, 17, 366, 18, 390, 13, 378, 8, 360, 9, 344]),
        BodyPart(muscle: .tibialis, points: [20, 338, 29, 338, 27, 360, 25, 384, 27, 408, 17, 408, 21, 388, 20, 362]),
        BodyPart(muscle: nil, points: [17, 412, 27, 411, 33, 422, 39, 432, 30, 437, 18, 436, 14, 424])
    ]

    fileprivate static let backParts = [
        BodyPart(muscle: .upperTraps, points: [0, 58, 8, 58, 11, 68, 20, 76, 34, 81, 24, 88, 15, 102, 8, 122, 0, 142]),
        BodyPart(muscle: .rearDelts, points: [30, 87, 40, 83, 50, 89, 52, 101, 46, 112, 38, 104]),
        BodyPart(muscle: .sideDelts, points: [46, 83, 55, 88, 62, 100, 62, 113, 56, 119, 54, 104, 53, 92]),
        BodyPart(muscle: .upperBack, points: [27, 91, 35, 103, 44, 114, 44, 124, 32, 127, 20, 124, 11, 121, 17, 104]),
        BodyPart(muscle: .lats, points: [9, 125, 20, 128, 33, 131, 43, 128, 41, 146, 34, 166, 26, 184, 15, 180, 8, 164, 3, 146]),
        BodyPart(muscle: .triceps, points: [48, 117, 56, 122, 61, 134, 60, 150, 55, 157, 49, 156, 45, 144, 44, 128]),
        BodyPart(muscle: .forearms, points: [49, 161, 58, 159, 65, 170, 68, 188, 65, 208, 58, 208, 52, 188]),
        BodyPart(muscle: nil, points: [58, 212, 66, 211, 70, 222, 68, 236, 63, 240, 58, 230]),
        BodyPart(muscle: .lowerBack, points: [1.5, 150, 6, 168, 14, 187, 24, 190, 22, 200, 10, 206, 1.5, 209]),
        BodyPart(muscle: .abductors, points: [28, 198, 35, 194, 41, 205, 44, 222, 40, 216, 35, 206]),
        BodyPart(muscle: .glutes, points: [1.5, 215, 12, 211, 24, 205, 33, 208, 40, 221, 43, 236, 35, 250, 20, 255, 7, 252, 1.5, 244]),
        BodyPart(muscle: .hamstrings, points: [27, 257, 37, 253, 44, 244, 47, 264, 44, 290, 38, 312, 31, 314, 29, 296, 26, 276]),
        BodyPart(muscle: .hamstrings, points: [5, 257, 15, 259, 23, 259, 24, 280, 26, 300, 23, 316, 14, 316, 9, 298, 6, 278]),
        BodyPart(muscle: nil, points: [14, 320, 25, 319, 37, 317, 36, 326, 25, 328, 14, 328]),
        BodyPart(muscle: .calves, points: [27, 331, 35, 329, 40, 342, 41, 358, 36, 376, 28, 380, 26, 356]),
        BodyPart(muscle: .calves, points: [13, 331, 23, 331, 23, 356, 24, 382, 16, 378, 9, 360, 9, 344]),
        BodyPart(muscle: nil, points: [17, 384, 26, 386, 34, 381, 29, 400, 28, 414, 18, 414, 19, 400]),
        BodyPart(muscle: nil, points: [17, 418, 28, 418, 33, 430, 26, 437, 16, 436, 13, 428])
    ]
}
