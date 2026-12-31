//
//  PlateStates.swift
//  Compound
//
//  Empty, loading, offline and gone wrong: built with each screen, not after it.
//

import SwiftUI

/// Gray plates in the places the real ones will take. They wait before they show, because most screens
/// are ready sooner from the phone's own copy, and then breathe one after another. No spinner.
struct LoadingPlates: View {
    var count = 4
    var height: CGFloat = PlateMetrics.height

    @State private var isShown = false

    var body: some View {
        PlateGrid {
            ForEach(0..<count, id: \.self) { index in
                BreathingPlate(index: index).frame(height: height)
            }
        }
        .opacity(isShown ? 1 : 0)
        .reducedMotionAnimation(.standard, value: isShown)
        .task {
            try? await Task.sleep(for: PlateTiming.waitBefore)
            isShown = true
        }
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}

private struct BreathingPlate: View {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let plate = RoundedRectangle(cornerRadius: Radius.xl, style: .continuous).fill(.quietFill)
        if reduceMotion {
            plate
        } else {
            plate.phaseAnimator([1, 0.45]) { view, opacity in
                view.opacity(opacity)
            } animation: { _ in
                .easeInOut(duration: 0.9).delay(PlateTiming.delay(index) * 3)
            }
        }
    }
}

/// The shortest way to begin on a screen with nothing in it: dashed, with the button that fills it.
/// Beside it go `AddPlate`s in the shape of what is coming. Never a picture and an apology. Its button is
/// gray: the orange one is the screen's, in the foot.
struct EmptyPlate: View {
    let title: String
    let detail: String
    /// Nil where there is nothing to do about it from here.
    var actionTitle: String?
    var scene: Scene?
    var action: () -> Void = {}

    /// What waits to be filled.
    enum Scene {
        case bar, dish
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            switch scene {
            case .bar: EmptyBar().frame(maxWidth: .infinity).padding(.bottom, Spacing.m)
            case .dish: EmptyDish().frame(maxWidth: .infinity).padding(.bottom, Spacing.m)
            case nil: EmptyView()
            }
            Text(verbatim: title).plateFont(.title)
            Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(.plateQuiet)
                    .padding(.top, Spacing.s)
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface(.missing)
    }
}

/// Offline is normal: the screen works, and one line says what waits.
struct OfflineNote: View {
    /// "Saved on this iPhone. It will sync when you're back online."
    let text: String

    var body: some View {
        Label {
            Text(verbatim: text).plateFont(.note)
        } icon: {
            Image(systemName: Symbol.offline).plateFont(.note)
        }
        .foregroundStyle(.inkSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Something didn't load, what is still fine, and the button that tries again. The words shake once if it
/// fails again: give it how many tries have failed.
struct ErrorPlate: View {
    let title: String
    let detail: String
    var isRetrying = false
    var failures = 0
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Group {
                Text(verbatim: title).plateFont(.title)
                Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            .shakes(max(0, failures - 1))
            Button(action: onRetry) { Text(isRetrying ? "Trying…" : "Try Again") }
                .buttonStyle(.plateQuiet)
                .disabled(isRetrying)
                .padding(.top, Spacing.xs)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}
