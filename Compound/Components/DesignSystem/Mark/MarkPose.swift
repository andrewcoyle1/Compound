//
//  MarkPose.swift
//  Compound
//
//  The mark at one moment of a motion. Every figure here is worked out from the time alone, so a motion can be
//  tested, and drawn at any point, without running it.
//

import SwiftUI

struct MarkPose: Equatable {
    /// How far each bite still has to travel, in the mark's units; 0 is taken, and nil has not begun. The first is the
    /// icon's own, and each one after it is a fifth of the way round.
    var bites: [CGFloat?] = [0]
    /// How hard the mark is shaking from a bite, about -1 to 1.
    var jolt: CGFloat = 0
    var plateTurn: Angle = .zero
    var middleTurn: Angle = .zero
    var scale: CGFloat = 1
    /// Seconds since crumbs fell.
    var crumbAge: Double?

    /// How far out a bite starts.
    static let biteTravel: CGFloat = 360
    static let biteTime = 0.09
    static let biteSpacing = Angle.degrees(72)

    /// A bite that begins at `start`, at `time`.
    static func bite(at time: Double, start: Double) -> CGFloat? {
        guard time > start else { return nil }
        let left = 1 - min((time - start) / biteTime, 1)
        return biteTravel * left * left
    }

    static func jolt(at time: Double, start: Double) -> CGFloat {
        let age = time - start
        return age > 0 ? exp(-9 * age) * sin(22 * age) : 0
    }

    // MARK: - Loading

    static let turnTime = 1.6
    /// One turn, and the beat of rest after it.
    static let turnLength = 2.1
    static let eatenLength = 2.45

    /// The plate and its middle go once round in opposite directions, then rest lined up before they go again.
    static func turning(at time: Double) -> MarkPose {
        let share = min(time.truncatingRemainder(dividingBy: turnLength) / turnTime, 1)
        let eased = share < 0.5 ? 4 * share * share * share : 1 - pow(2 - 2 * share, 3) / 2
        return MarkPose(plateTurn: .degrees(-360 * eased), middleTurn: .degrees(360 * eased))
    }

    /// Five bites take the whole plate, and then there is a fresh one.
    static func eaten(at time: Double) -> MarkPose {
        let time = time.truncatingRemainder(dividingBy: eatenLength)
        return MarkPose(
            bites: (0..<5).map { bite(at: time, start: 0.55 + Double($0) * 0.42) },
            scale: max(0, Spring(duration: 0.4, bounce: 0.25).value(target: 1, time: time))
        )
    }
}

// MARK: - Drawing

private struct Crumb {
    let start: CGPoint
    let speed: CGVector
    let radius: CGFloat

    static let fall: CGFloat = 1500
    static let life = 0.7
    static let all = [
        Crumb(start: CGPoint(x: 720, y: 300), speed: CGVector(dx: 330, dy: -520), radius: 30),
        Crumb(start: CGPoint(x: 660, y: 400), speed: CGVector(dx: 520, dy: -700), radius: 22),
        Crumb(start: CGPoint(x: 640, y: 500), speed: CGVector(dx: 300, dy: -420), radius: 26),
        Crumb(start: CGPoint(x: 700, y: 600), speed: CGVector(dx: 560, dy: -560), radius: 18),
        Crumb(start: CGPoint(x: 780, y: 640), speed: CGVector(dx: 420, dy: -300), radius: 24)
    ]
}

extension GraphicsContext {
    /// Draws the mark in its own units: move and scale the context first.
    func drawMark(_ pose: MarkPose) {
        guard pose.scale > 0 else { return }
        var mark = self
        mark.translateBy(x: MarkShape.center.x - 46 * pose.jolt, y: MarkShape.center.y)
        mark.rotate(by: .degrees(-5 * pose.jolt))
        mark.scaleBy(x: pose.scale, y: pose.scale)
        mark.translateBy(x: -MarkShape.center.x, y: -MarkShape.center.y)

        if pose.bites == [0] {
            var plate = mark
            plate.concatenate(MarkShape.turned(pose.plateTurn))
            plate.fill(MarkShape.plate, with: .color(.inkPrimary))
            var middle = mark
            middle.concatenate(MarkShape.turned(pose.middleTurn))
            middle.fill(MarkShape.middle, with: .color(.markMiddle))
        } else {
            for (index, travel) in pose.bites.enumerated() {
                guard let travel else { continue }
                let place = MarkShape.turned(MarkPose.biteSpacing * Double(index))
                mark.clip(to: MarkShape.bite.offsetBy(dx: travel, dy: 0).applying(place), options: .inverse)
            }
            mark.fill(MarkShape.wholePlate, with: .color(.inkPrimary))
            mark.fill(MarkShape.wholeMiddle, with: .color(.markMiddle))
        }
        drawCrumbs(age: pose.crumbAge)
    }

    private func drawCrumbs(age: Double?) {
        guard let age, age > 0, age < Crumb.life else { return }
        var falling = self
        falling.opacity *= min(1, (Crumb.life - age) / 0.3)
        for (index, crumb) in Crumb.all.enumerated() {
            let center = CGPoint(
                x: crumb.start.x + crumb.speed.dx * age,
                y: crumb.start.y + crumb.speed.dy * age + Crumb.fall * age * age
            )
            let box = CGRect(x: center.x, y: center.y, width: 0, height: 0).insetBy(dx: -crumb.radius, dy: -crumb.radius)
            falling.fill(Path(ellipseIn: box), with: .color(index == 2 ? .markMiddle : .inkPrimary))
        }
    }
}
