//
//  MarkShape.swift
//  Compound
//
//  The app's mark, a weight plate with a bite out of it, in the icon's own 1024-point square. The numbers are
//  those of scripts/app-icon.py, which draws the icon: change them there first, then here. `MarkShapeTests` holds the
//  two together.
//

import SwiftUI

enum MarkShape {
    static let center = CGPoint(x: 506, y: 512)
    static let plateRadius: CGFloat = 344
    static let holeRadius: CGFloat = 110
    /// The square the mark sits in when it stands alone, without the icon's margin.
    static let bounds = CGRect(x: 152, y: 158, width: 708, height: 708)

    // Unbitten. The bite takes the whole of the third hand hole, so the icon has two.
    static let wholePlate = disc(plateRadius).subtracting(disc(172))
        .subtracting(grip(74, 122)).subtracting(grip(210, 258)).subtracting(grip(322, 370))
    static let wholeMiddle = disc(176).subtracting(disc(holeRadius))
    // As the icon has them
    static let plate = wholePlate.subtracting(bite)
    static let middle = wholeMiddle.subtracting(bite)

    /// What the bite takes away, and on past the plate's edge.
    static let bite: Path = {
        var points = [CGPoint(x: 727.4, y: 218.6)]
        for tooth in teeth {
            points += arc(from: points[points.count - 1], to: tooth.end, radius: tooth.radius)
        }
        points += [CGPoint(x: 1246.9, y: 590.3), CGPoint(x: 1123.5, y: 95)]
        return polygon(points)
    }()

    private static let teeth: [(radius: CGFloat, end: CGPoint)] = [
        (54.1, CGPoint(x: 644.6, y: 268.4)),
        (65, CGPoint(x: 582.3, y: 366.2)),
        (71.7, CGPoint(x: 577.8, y: 494.1)),
        (71.7, CGPoint(x: 641.8, y: 604.9)),
        (65, CGPoint(x: 742.8, y: 662)),
        (54.1, CGPoint(x: 839.2, y: 667.1))
    ]

    static func disc(_ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }

    /// A hand hole between two angles, in degrees clockwise from three o'clock. Its outline is drawn point by point.
    /// With `strokedPath`, iOS 26.5 paints the same three holes, but SwiftUI's `Path.contains` calls the middle of the one
    /// at 234 degrees filled. It can be wrong along a whole row of points there, where `cgPath.contains` is right.
    private static func grip(_ start: CGFloat, _ end: CGFloat) -> Path {
        let line: CGFloat = 260
        let half: CGFloat = 32
        func round(_ middle: CGPoint, _ radius: CGFloat, from first: CGFloat, to last: CGFloat) -> [CGPoint] {
            (0...60).map { step in
                let angle = (first + (last - first) * CGFloat(step) / 60) * .pi / 180
                return CGPoint(x: middle.x + radius * cos(angle), y: middle.y + radius * sin(angle))
            }
        }
        func along(_ degrees: CGFloat) -> CGPoint {
            round(center, line, from: degrees, to: degrees)[0]
        }
        return polygon(
            round(center, line + half, from: start, to: end)
                + round(along(end), half, from: end, to: end + 180).dropFirst()
                + round(center, line - half, from: end, to: start).dropFirst()
                + round(along(start), half, from: start + 180, to: start + 360).dropFirst().dropLast()
        )
    }

    /// The short way round from one tooth to the next, counterclockwise on screen.
    private static func arc(from start: CGPoint, to end: CGPoint, radius: CGFloat) -> [CGPoint] {
        let chord = hypot(end.x - start.x, end.y - start.y)
        let radius = max(radius, chord / 2)
        let rise = (radius * radius - chord * chord / 4).squareRoot()
        let middle = CGPoint(
            x: (start.x + end.x) / 2 + rise * (end.y - start.y) / chord,
            y: (start.y + end.y) / 2 - rise * (end.x - start.x) / chord
        )
        let first = atan2(start.y - middle.y, start.x - middle.x)
        var turn = (atan2(end.y - middle.y, end.x - middle.x) - first).truncatingRemainder(dividingBy: 2 * .pi)
        if turn > 0 { turn -= 2 * .pi }
        return (1...40).map { step in
            let angle = first + turn * CGFloat(step) / 40
            return CGPoint(x: middle.x + radius * cos(angle), y: middle.y + radius * sin(angle))
        }
    }

    private static func polygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    /// Turned about the plate's center.
    static func turned(_ angle: Angle) -> CGAffineTransform {
        CGAffineTransform(translationX: center.x, y: center.y).rotated(by: angle.radians).translatedBy(x: -center.x, y: -center.y)
    }
}
