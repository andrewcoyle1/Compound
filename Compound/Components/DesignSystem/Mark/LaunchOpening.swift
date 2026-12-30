//
//  LaunchOpening.swift
//  Compound
//
//  The opening on each cold launch (the owner's choice, 30 Dec 2026): the plate appears, is bitten, and its hole opens
//  onto the first screen. It starts on the launch screen's own plain color, so nothing jumps. The app loads underneath
//  the whole time, and a tap goes straight to the opening.
//

import SwiftUI

extension EnvironmentValues {
    /// False only while the opening is over the app. A screen that asks something by itself waits for it.
    @Entry var isOpeningDone = true
}

extension View {
    /// Plays the opening over the whole app, once in the life of the process: coming back to the app, or opening a
    /// second window on iPad, doesn't play it again.
    func playsLaunchOpening() -> some View {
        modifier(LaunchOpeningModifier())
    }
}

private struct LaunchOpeningModifier: ViewModifier {
    @State private var isDone = LaunchOpening.hasPlayed

    func body(content: Content) -> some View {
        content
            .environment(\.isOpeningDone, isDone)
            .overlay { LaunchOpening(isDone: $isDone) }
    }
}

private struct LaunchOpening: View {
    static var hasPlayed = false

    @Binding var isDone: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var start: Date?
    @State private var isLettingTouchesThrough = false

    var body: some View {
        if !isDone {
            TimelineView(.animation) { timeline in
                let time = start.map { timeline.date.timeIntervalSince($0) } ?? 0
                Canvas { context, size in
                    if reduceMotion {
                        context.opacity = 1 - min(max(time / OpeningTimeline.fade, 0), 1)
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.surface))
                    } else {
                        draw(OpeningTimeline(time: time, size: size), in: context, size: size)
                    }
                }
            }
            .ignoresSafeArea()
            .contentShape(.rect)
            .onTapGesture(perform: skip)
            .allowsHitTesting(!isLettingTouchesThrough)
            .accessibilityHidden(true)
            // The process can be started in the background, for a Live Activity's button, long before anyone looks.
            .onChange(of: scenePhase, initial: true) {
                guard scenePhase == .active, start == nil else { return }
                Self.hasPlayed = true
                start = .now
            }
            .task(id: start) { await finish() }
        }
    }

    private func draw(_ moment: OpeningTimeline, in context: GraphicsContext, size: CGSize) {
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        var ground = Path(CGRect(origin: .zero, size: size))
        if let radius = moment.holeRadius {
            ground.addEllipse(in: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius))
        }
        context.fill(ground, with: .color(.surface), style: FillStyle(eoFill: true))

        var mark = context
        mark.opacity = moment.markOpacity
        mark.translateBy(x: middle.x, y: middle.y)
        mark.scaleBy(x: moment.scale, y: moment.scale)
        mark.translateBy(x: -MarkShape.center.x, y: -MarkShape.center.y)
        mark.drawMark(moment.pose)
    }

    private func skip() {
        guard let start, Date.now.timeIntervalSince(start) < OpeningTimeline.opens else { return }
        self.start = .now.addingTimeInterval(-OpeningTimeline.opens)
    }

    private func finish() async {
        guard let start else { return }
        do {
            if !reduceMotion {
                try await sleep(until: start.addingTimeInterval(OpeningTimeline.opens))
            }
            isLettingTouchesThrough = true
            try await sleep(until: start.addingTimeInterval(reduceMotion ? OpeningTimeline.fade : OpeningTimeline.ends))
            isDone = true
        } catch {
            // A tap moved the start, and a new task has taken over.
        }
    }

    private func sleep(until date: Date) async throws {
        try await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow)))
    }
}

/// Where the opening has got to, from the time since it began.
struct OpeningTimeline {
    static let bites = 0.36
    static let opens = 0.78
    static let ends = 1.2
    /// With Reduce Motion the plain color only fades.
    static let fade = 0.25

    /// Points for each of the mark's units.
    let scale: CGFloat
    let markOpacity: Double
    let pose: MarkPose
    /// The hole onto the app, once it has begun to open.
    let holeRadius: CGFloat?

    init(time: Double, size: CGSize) {
        // The plate is a little over a third of the screen's narrow side, then grows until its hole clears the corners.
        let first = min(size.width, size.height) * 0.37 / (2 * MarkShape.plateRadius)
        let last = hypot(size.width, size.height) / 2 * 1.05 / MarkShape.holeRadius
        let share = min(max((time - Self.opens) / (Self.ends - Self.opens), 0), 1)
        let eased = share * share * (3 - 2 * share)
        scale = first > 0 ? first * pow(last / first, eased) : 0
        holeRadius = share > 0 ? MarkShape.holeRadius * scale : nil
        // Gone before it fills the screen: a white plate that size would flash in the dark.
        markOpacity = time > 0 ? 1 - min(max((share - 0.35) / 0.5, 0), 1) : 0
        pose = MarkPose(
            bites: [MarkPose.bite(at: time, start: Self.bites)],
            jolt: MarkPose.jolt(at: time, start: Self.bites),
            scale: max(0, Spring(duration: 0.35, bounce: 0.25).value(target: 1, time: max(time, 0))),
            crumbAge: time - Self.bites
        )
    }
}

#Preview("Light") {
    Text(verbatim: "Today").frame(maxWidth: .infinity, maxHeight: .infinity).background(.canvas).playsLaunchOpening()
}
