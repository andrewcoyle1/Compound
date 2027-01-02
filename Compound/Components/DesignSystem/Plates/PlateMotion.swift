//
//  PlateMotion.swift
//  Compound
//
//  The plates style's motions, each in one place, with what it becomes under Reduce Motion. Nothing
//  waits for a motion: every control works from the first frame. The parts in this folder already use
//  the ones they need, so a screen only adds `.settles(_:)`, `Figure` and the zoom.
//
//  | Motion | What moves | With Reduce Motion |
//  |---|---|---|
//  | Settle | Plates rise into place, one after another | They fade in together |
//  | Drop | Foods land on their plate, one after another | They fade in |
//  | Roll | A figure's digits turn over | They change |
//  | Grow | A bar fills from its end | It is full |
//  | Sweep | A ring turns to its share | It is there |
//  | Draw | A line draws itself, then a dot lands | It is there |
//  | Open | A plate grows into its screen (`plateZoom`) | The system cross-fades |
//  | Fill | A dashed plate fills when it is logged (`pours`) | It fades |
//  | Slide | The ruler runs under its mark | It stops without gliding |
//  | Press | What is pressed shrinks | It dims |
//  | Lift | The foot changes height | It cross-fades |
//  | Flicker | A symbol bounces once (`flickers`) | Nothing |
//  | Shine | A band of light crosses a record, once | Nothing |
//
//  What a little win adds is in `RewardMotion.swift`:
//
//  | Motion | What moves | With Reduce Motion |
//  |---|---|---|
//  | Pop | A plate squashes and springs back as it lands (`pops`) | Nothing |
//  | Hop | The plates on a full bar jump, one after another (`hops`) | Nothing |
//  | Spin | A dropped plate rocks until it lies flat (`spinsToRest`) | It fades in |
//  | Burst | Small plates fly out from a big win (`burstsPlates`) | Nothing |
//

import SwiftUI

extension Animation {
    /// What most things in the plates style move with.
    static let plate: Animation = .spring(duration: 0.5, bounce: 0.2)
    static let settle: Animation = .spring(duration: 0.62, bounce: 0.2)
    static let grow: Animation = .smooth(duration: 0.8)
    static let pour: Animation = .smooth(duration: 0.55)
    static let press: Animation = .easeOut(duration: 0.12)
}

enum PlateTiming {
    /// Between one plate settling and the next. Only the first twelve wait their turn.
    static let stagger = 0.042
    static let staggered = 12
    static let travel: CGFloat = 26
    static let sideTravel: CGFloat = 80
    /// How long a screen waits before it shows that it is loading.
    static let waitBefore: Duration = .milliseconds(400)
    static let pressedScale: CGFloat = 0.95
    /// The tab bar's accessory waits this long for the foot card to move clear of it.
    static let accessoryWait: Duration = .milliseconds(300)
    /// And the card waits this long for the accessory to move the safe area, once it has come.
    static let waitForAccessory: Duration = .milliseconds(200)

    static func delay(_ index: Int) -> Double {
        Double(min(max(index, 0), staggered)) * stagger
    }
}

// MARK: - Settle

extension View {
    /// Rises into place when it is first put up, `index` places after the first. Once for the life of
    /// the screen: coming back to a tab doesn't play it again. With `side` it slides in from there
    /// instead: what comes after is to the right, what came before to the left.
    func settles(_ index: Int = 0, from side: HorizontalEdge? = nil) -> some View {
        modifier(SettleModifier(delay: PlateTiming.delay(index), side: side))
    }
}

private struct SettleModifier: ViewModifier {
    let delay: Double
    let side: HorizontalEdge?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isIn = false

    func body(content: Content) -> some View {
        content
            // Not quite clear at first: a clear view isn't drawn until it starts to show.
            .opacity(isIn ? 1 : 0.01)
            .offset(isIn || reduceMotion ? .zero : start)
            .reducedMotionAnimation(.settle.delay(delay), value: isIn)
            .onAppear { isIn = true }
    }

    private var start: CGSize {
        switch side {
        case .leading: return CGSize(width: -PlateTiming.sideTravel, height: 0)
        case .trailing: return CGSize(width: PlateTiming.sideTravel, height: 0)
        case nil: return CGSize(width: 0, height: PlateTiming.travel)
        }
    }
}

// MARK: - Drop

extension View {
    /// Lands from just above when it is first put up, `index` places after the first.
    func drops(_ index: Int, when isOn: Bool = true) -> some View {
        modifier(DropModifier(index: index, isOn: isOn))
    }
}

private struct DropModifier: ViewModifier {
    /// Further apart than plates settle: each food is seen to land.
    private static let stagger = 0.09
    private static let scale: CGFloat = 1.3

    let index: Int
    let isOn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDown = false

    func body(content: Content) -> some View {
        let isLanded = isDown || !isOn
        content
            .opacity(isLanded ? 1 : 0.01)
            .scaleEffect(isLanded || reduceMotion ? 1 : Self.scale)
            .offset(y: isLanded || reduceMotion ? 0 : -PlateTiming.travel)
            .reducedMotionAnimation(.plate.delay(Double(index) * Self.stagger), value: isDown)
            .onAppear { isDown = true }
    }
}

// MARK: - Press

/// Anything pressed shrinks a little; with Reduce Motion it dims.
struct PlatePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? PlateTiming.pressedScale : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.6 : 1)
            .reducedMotionAnimation(.press, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PlatePressStyle {
    static var platePress: PlatePressStyle { PlatePressStyle() }
}

// MARK: - Grow

/// The leading part of a bar, with round ends. It animates.
struct FilledBar: Shape {
    var fraction: Double

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard fraction > 0 else { return Path() }
        let width = max(rect.height, rect.width * min(fraction, 1))
        return Path(
            roundedRect: CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height),
            cornerRadius: rect.height / 2
        )
    }
}

/// A bar on its way to a target: it grows from its leading end when it is put up, and moves when the
/// value changes. `adding` is what something not saved yet would add, drawn fainter.
struct GrowBar: View {
    let fraction: Double
    var adding: Double = 0
    var color: Color = .accentColor
    var height: CGFloat = PlateMetrics.bar

    @State private var shown = 0.0
    @State private var shownWithAdded = 0.0

    var body: some View {
        Capsule()
            .fill(.quietFill)
            .overlay { FilledBar(fraction: shownWithAdded).fill(color.opacity(0.35)) }
            .overlay { FilledBar(fraction: shown).fill(color) }
            .clipShape(.capsule)
            .frame(height: height)
            .onChange(of: [fraction, adding], initial: true) {
                withReducedMotionAnimation(.grow) {
                    shown = fraction
                    shownWithAdded = adding > 0 ? fraction + adding : 0
                }
            }
            .accessibilityHidden(true)
    }
}

/// A block that rises from the bottom of its space, in its turn.
struct RisingBar: View {
    /// How much of its space it takes, 0 to 1.
    let fraction: Double
    var index = 0
    var color: Color
    var radius: CGFloat = Radius.m

    @State private var shown = 0.0

    var body: some View {
        GeometryReader { geometry in
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(color)
                .frame(height: geometry.size.height * min(max(shown, 0), 1))
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .onChange(of: fraction, initial: true) {
            withReducedMotionAnimation(.grow.delay(PlateTiming.delay(index))) { shown = fraction }
        }
    }
}

// MARK: - Fill

/// A circle that grows from a plate's bottom corner, where its + is, until it covers the plate.
struct PourShape: Shape {
    var progress: Double

    private static let start: CGFloat = 22
    private static let inset: CGFloat = 36

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard progress < 1 else { return Path(rect) }
        let center = CGPoint(x: rect.maxX - Self.inset, y: rect.maxY - Self.inset)
        let end = hypot(center.x - rect.minX, center.y - rect.minY)
        let radius = Self.start + (end - Self.start) * max(progress, 0)
        return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }
}

// MARK: - Open

/// Where a screen's plates are, so that one can grow into the screen it opens.
extension EnvironmentValues {
    @Entry var plateZoom: Namespace.ID?
}

extension View {
    /// Marks what a screen opens out of. Pair it with `opensFromPlate(_:in:)` on the screen.
    func plateZoomSource(_ id: String?) -> some View {
        modifier(PlateZoomSource(id: id))
    }

    /// A screen that grows out of the plate with this id, and closes back into it.
    @ViewBuilder
    func opensFromPlate(_ id: String, in namespace: Namespace.ID?) -> some View {
        if let namespace {
            navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            self
        }
    }
}

private struct PlateZoomSource: ViewModifier {
    let id: String?
    @Environment(\.plateZoom) private var namespace

    func body(content: Content) -> some View {
        if let id, let namespace {
            content.matchedTransitionSource(id: id, in: namespace) {
                $0.clipShape(.rect(cornerRadius: Radius.xl, style: .continuous))
            }
        } else {
            content
        }
    }
}

// MARK: - Flicker and Shine

extension View {
    /// A symbol bounces once each time `trigger` changes.
    func flickers<V: Equatable>(_ trigger: V) -> some View {
        modifier(FlickerModifier(trigger: trigger))
    }

    /// A band of light crosses it once, for a record. Give it the shape it is clipped to.
    func shines(_ isOn: Bool, radius: CGFloat = Radius.xl) -> some View {
        modifier(ShineModifier(isOn: isOn, radius: radius))
    }

    /// Shakes once each time `count` goes up: a second try that failed as well.
    func shakes(_ count: Int) -> some View {
        modifier(ShakeModifier(count: count))
    }
}

private struct FlickerModifier<V: Equatable>: ViewModifier {
    let trigger: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.symbolEffect(.bounce, value: trigger)
        }
    }
}

private struct ShineModifier: ViewModifier {
    let isOn: Bool
    let radius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasCrossed = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if isOn, !reduceMotion {
                    GeometryReader { geometry in
                        let width = geometry.size.width
                        LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: width * 0.45)
                            .rotationEffect(.degrees(18))
                            .scaleEffect(y: 2)
                            .offset(x: hasCrossed ? width * 1.4 : -width)
                            .onAppear {
                                withReducedMotionAnimation(.easeInOut(duration: 0.9).delay(0.4)) { hasCrossed = true }
                            }
                    }
                    .clipShape(.rect(cornerRadius: radius, style: .continuous))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .vibrates(.success, trigger: isOn) { _, isOn in isOn }
    }
}

private struct ShakeModifier: ViewModifier {
    let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: 0.0, trigger: count) { [reduceMotion] view, offset in
                view.offset(x: reduceMotion ? 0 : offset)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(-8, duration: 0.07)
                    LinearKeyframe(8, duration: 0.09)
                    LinearKeyframe(-5, duration: 0.08)
                    SpringKeyframe(0, duration: 0.2)
                }
            }
            .vibrates(.error, trigger: count) { old, new in new > old }
    }
}
