//
//  ExerciseMove.swift
//  Compound
//

import ImageIO
import SwiftUI

/// Where a rep is, for a picture that does a few and then stands still.
///
/// A strip holds one way of a rep, evenly spaced in time and slower at its ends. The other way is the
/// same frames in reverse.
struct ExerciseReps: Equatable {
    static let frames = 13
    static let count = 3
    /// One rep, there and back, in seconds.
    static let rep: TimeInterval = 2.8
    static var length: TimeInterval { rep * Double(count) }

    /// The frame to draw, the one after it, and how much of that one shows.
    let frame: Int
    let next: Int
    let blend: Double

    init(at elapsed: TimeInterval) {
        guard elapsed > 0, elapsed < Self.length else {
            (frame, next, blend) = (0, 0, 0)
            return
        }
        let last = Double(Self.frames - 1)
        let phase = (elapsed / Self.rep).truncatingRemainder(dividingBy: 1) * 2
        let place = (phase <= 1 ? phase : 2 - phase) * last
        frame = min(Int(place), Self.frames - 1)
        next = min(frame + 1, Self.frames - 1)
        blend = place - Double(frame)
    }
}

/// An exercise's picture that does three reps and stands still. A tap does them again. With Reduce
/// Motion it stands still. One the app has no strip for is drawn as `ExerciseArt`.
struct ExerciseMove: View {
    let imageName: String

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.bodyFigure) private var bodyFigure
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frames: [Image] = []
    @State private var start: Date?

    var body: some View {
        ZStack {
            if frames.isEmpty || start == nil {
                ExerciseArt(imageName: imageName)
            } else {
                TimelineView(.animation) { context in
                    let reps = ExerciseReps(at: context.date.timeIntervalSince(start ?? context.date))
                    ZStack {
                        frames[reps.frame].resizable().scaledToFit()
                        if reps.blend > 0 {
                            frames[reps.next].resizable().scaledToFit().opacity(reps.blend)
                        }
                    }
                }
                .allowsHitTesting(false)
            }
        }
        .contentShape(.rect)
        .onTapGesture { play() }
        .accessibilityHidden(true)
        .task(id: strip) {
            frames = await Self.load(strip)
            play()
        }
        .task(id: start) {
            guard start != nil else { return }
            try? await Task.sleep(for: .seconds(ExerciseReps.length))
            if !Task.isCancelled { start = nil }
        }
    }

    private var strip: String {
        Self.strip(bodyFigure.picture(imageName), isDark: colorScheme == .dark)
    }

    private func play() {
        guard !reduceMotion, !frames.isEmpty else { return }
        start = .now
    }

    static func strip(_ imageName: String, isDark: Bool) -> String {
        "\(imageName)-\(isDark ? "dark" : "light")"
    }

    nonisolated static func url(of strip: String) -> URL? {
        Bundle.main.url(forResource: strip, withExtension: "avif")
    }

    /// The strip's frames, decoded away from the main actor. Empty when one doesn't decode.
    @concurrent
    nonisolated static func load(_ strip: String) async -> [Image] {
        guard let file = url(of: strip), let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              CGImageSourceGetCount(source) == ExerciseReps.frames else { return [] }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        var images: [Image] = []
        for index in 0..<ExerciseReps.frames {
            guard !Task.isCancelled, let frame = CGImageSourceCreateImageAtIndex(source, index, options) else { return [] }
            images.append(Image(decorative: frame, scale: 1))
        }
        return images
    }
}

#Preview {
    VStack(spacing: Spacing.l) {
        ExerciseMove(imageName: "BarbellSquat").frame(width: 262, height: 300)
        ExerciseMove(imageName: "PullUp").frame(width: 120, height: 120)
    }
    .padding()
    .background(Color.canvas)
}
