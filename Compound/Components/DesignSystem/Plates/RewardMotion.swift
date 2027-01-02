//
//  RewardMotion.swift
//  Compound
//
//  What a little win looks like. `LittleWin` has the sounds and the taps these fall on, and
//  `docs/specs/swiftui/little-wins.md` says where each belongs. None of them plays with Reduce Motion, and nothing
//  waits for one.
//

import SwiftUI

// MARK: - Spin

/// A plate dropped on the floor: it rocks from edge to edge, faster and lower, until it lies flat. Worked out from
/// the time alone, as `MarkPose` is.
struct SpinningPlate: Equatable {
    /// When an edge touches the floor, in seconds. The sound and the vibration use the same times.
    static let touches: [Double] = [0, 0.23, 0.414, 0.561, 0.679, 0.773, 0.849, 0.909, 0.957, 0.996, 1.027, 1.081]
    static var length: Double { touches[touches.count - 1] }

    private static let steepest = 34.0
    private static let turn = 70.0
    private static let fall: CGFloat = 0.3

    /// How far it leans, in degrees, and which way.
    var lean = 0.0
    var leansAlong = 0.0
    /// How far round it still has to go for its words to be level, in degrees.
    var turnLeft = 0.0
    var scale: CGFloat = 1

    static func at(_ time: Double) -> SpinningPlate {
        guard time < length else { return SpinningPlate() }
        let time = max(time, 0)
        let place = touches.lastIndex { $0 <= time } ?? 0
        let gap = touches[place + 1] - touches[place]
        let share = (time - touches[place]) / gap
        let left = 1 - time / length
        return SpinningPlate(
            // It leans less as the touches come closer together.
            lean: steepest * (gap / touches[1]) * sin(.pi * share) * (place.isMultiple(of: 2) ? 1 : -1),
            leansAlong: Double(place) * 24,
            turnLeft: -turn * left * left,
            // The first moment is the end of its fall.
            scale: 1 + fall * CGFloat(max(0, 1 - time / 0.09))
        )
    }
}

extension View {
    /// Drops and spins to rest when it is first put up. With Reduce Motion it fades in.
    func spinsToRest(_ isOn: Bool = true) -> some View {
        modifier(SpinToRest(isOn: isOn))
    }
}

private struct SpinToRest: ViewModifier {
    let isOn: Bool

    private static let fade = 0.12

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDown = false

    func body(content: Content) -> some View {
        content
            .modifier(SpinPose(time: isDown || !isOn || reduceMotion ? SpinningPlate.length : 0))
            // Solid almost at once: on the spin's own time it would rock see-through. This fade stays with Reduce Motion.
            .animation(.easeOut(duration: Self.fade)) { $0.opacity(isDown || !isOn ? 1 : 0.01) }
            .onAppear {
                withReducedMotionAnimation(.linear(duration: SpinningPlate.length)) { isDown = true }
            }
    }
}

private struct SpinPose: ViewModifier, Animatable {
    var time: Double

    nonisolated var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    func body(content: Content) -> some View {
        let pose = SpinningPlate.at(time)
        let along = pose.leansAlong * .pi / 180
        content
            .rotationEffect(.degrees(pose.turnLeft))
            .rotation3DEffect(.degrees(pose.lean), axis: (x: cos(along), y: sin(along), z: 0), perspective: 0.5)
            .scaleEffect(pose.scale)
    }
}

// MARK: - Pop and hop

extension View {
    /// Squashes and springs back each time `isOn` turns on, as a plate does when it lands.
    func pops(when isOn: Bool) -> some View {
        modifier(PopModifier(isOn: isOn, playsOnAppear: false))
    }

    /// The same once, when it is first put up.
    func popsIn(_ isOn: Bool = true) -> some View {
        modifier(PopModifier(isOn: isOn, playsOnAppear: true))
    }

    /// Jumps once, `delay` seconds after it is put up: plates on a bar that is full.
    func hops(_ isOn: Bool, after delay: Double) -> some View {
        modifier(HopModifier(isOn: isOn, delay: delay))
    }
}

private struct PopModifier: ViewModifier {
    let isOn: Bool
    let playsOnAppear: Bool

    private struct Squash {
        var width: CGFloat = 1
        var height: CGFloat = 1
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var count = 0

    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: Squash(), trigger: count) { [reduceMotion] view, squash in
                view.scaleEffect(x: reduceMotion ? 1 : squash.width, y: reduceMotion ? 1 : squash.height)
            } keyframes: { _ in
                KeyframeTrack(\.width) {
                    CubicKeyframe(1.1, duration: 0.08)
                    CubicKeyframe(0.96, duration: 0.12)
                    SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                }
                KeyframeTrack(\.height) {
                    CubicKeyframe(0.88, duration: 0.08)
                    CubicKeyframe(1.1, duration: 0.12)
                    SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                }
            }
            .onChange(of: isOn) { _, isOn in if isOn { count += 1 } }
            .onAppear { if playsOnAppear, isOn { count += 1 } }
    }
}

private struct HopModifier: ViewModifier {
    let isOn: Bool
    let delay: Double

    private static let height: CGFloat = 18

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var count = 0

    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: CGFloat.zero, trigger: count) { [reduceMotion] view, rise in
                view.offset(y: reduceMotion ? 0 : -rise)
            } keyframes: { [delay] _ in
                KeyframeTrack {
                    LinearKeyframe(0, duration: max(delay, 0.01))
                    CubicKeyframe(Self.height, duration: 0.13)
                    SpringKeyframe(0, duration: 0.35, spring: .bouncy)
                }
            }
            .onAppear { if isOn { count += 1 } }
    }
}

// MARK: - Burst

extension View {
    /// Small plates fly out from behind it once, `delay` seconds after it is put up. For big wins only.
    func burstsPlates(_ isOn: Bool = true, after delay: Double = 0) -> some View {
        background {
            if isOn { PlateBurst(delay: delay) }
        }
    }
}

/// Plates, not confetti: what the app is made of.
private struct PlateBurst: View {
    let delay: Double

    fileprivate static let length = 1.0
    private static let size: CGFloat = 360

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasFlown = false

    var body: some View {
        if !reduceMotion {
            FlyingPlates(time: hasFlown ? Self.length : 0)
                .frame(width: Self.size, height: Self.size)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onAppear {
                    withReducedMotionAnimation(.linear(duration: Self.length).delay(delay)) { hasFlown = true }
                }
        }
    }
}

private struct FlyingPlates: View, Animatable {
    var time: Double

    nonisolated var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    private static let count = 12
    private static let speed = 210.0
    private static let gravity = 330.0

    var body: some View {
        Canvas { context, size in
            guard time > 0, time < PlateBurst.length else { return }
            context.opacity = min(1, (PlateBurst.length - time) / 0.35)
            for index in 0..<Self.count {
                // Spread evenly, and every other one slower and smaller, so that it isn't a ring.
                let angle = Double(index) / Double(Self.count) * 2 * .pi + 0.3
                let isNear = index.isMultiple(of: 2)
                let speed = Self.speed * (isNear ? 0.7 : 1)
                let plate = CGSize(width: isNear ? 5 : 7, height: isNear ? 16 : 24)
                var flying = context
                flying.translateBy(
                    x: size.width / 2 + speed * cos(angle) * time,
                    y: size.height / 2 + speed * sin(angle) * time - 70 * time + Self.gravity * time * time / 2
                )
                flying.rotate(by: .radians(angle + 5 * time * (isNear ? 1 : -1)))
                let box = CGRect(x: -plate.width / 2, y: -plate.height / 2, width: plate.width, height: plate.height)
                flying.fill(Path(roundedRect: box, cornerRadius: plate.width / 2), with: .color(color(index)))
            }
        }
    }

    private func color(_ index: Int) -> Color {
        switch index % 3 {
        case 0: .doneMark
        case 1: .inkPrimary
        default: .personalRecord
        }
    }
}

// MARK: - The mark

/// The app's own plate hops in to see the week done.
struct HoppingMark: View {
    var size: CGFloat = 64
    var delay = 0.0

    var body: some View {
        Canvas { context, canvas in
            let scale = canvas.width / MarkShape.bounds.width
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -MarkShape.bounds.minX, y: -MarkShape.bounds.minY)
            context.drawMark(MarkPose())
        }
        .frame(width: size, height: size)
        .hops(true, after: delay)
        .entersStage(from: StageMetrics.travel)
        .accessibilityHidden(true)
    }
}

// MARK: - The record

/// "Best yet, up 2.5 kg". Yellow is a record's color, and nothing else's here. `isNew` plays it in.
struct RecordPill: View {
    let text: String
    var isNew = false

    var body: some View {
        Label { Text(verbatim: text) } icon: { Image(systemName: Symbol.personalRecord) }
            .plateFont(.detailStrong)
            .foregroundStyle(.black)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(.personalRecord, in: .capsule)
            .shines(isNew, radius: Radius.l)
            .popsIn(isNew)
            .burstsPlates(isNew, after: 0.3)
            .accessibilityElement(children: .combine)
    }
}

#Preview("Spin") {
    @Previewable @State var round = 0
    VStack(spacing: Spacing.xl) {
        MilestonePlate(milestone: Milestone(kind: .workouts, count: 100, isEarned: true), size: 240)
            .spinsToRest()
            .id(round)
        Button("Again") { round += 1 }
    }
    .padding()
}

#Preview("Record") {
    @Previewable @State var round = 0
    VStack(spacing: Spacing.xxl) {
        RecordPill(text: "Best yet, up 2.5 kg", isNew: true).id(round)
        HoppingMark().id(round)
        Button("Again") { round += 1 }
    }
    .padding(Spacing.xxl)
}
