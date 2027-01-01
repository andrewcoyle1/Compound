//
//  TrainingAccessoryView.swift
//  Compound
//
//  Created by Andrew Coyle on 17/10/2025.
//

import SwiftUI

struct TrainingAccessoryDelegate {
    var active: WorkoutSessionModel
}

/// The workout, over the tabs, while the rest of the app is used: the exercise, what comes next, and
/// the rest draining out of the bar. A tap goes back to it.
struct TrainingAccessoryView: View {

    @State var presenter: TrainingAccessoryPresenter
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let delegate: TrainingAccessoryDelegate

    var body: some View {
        Button {
            presenter.reopenActiveSession()
        } label: {
            HStack(spacing: Spacing.m) {
                if placement != .inline { art }
                words
                Spacer(minLength: Spacing.s)
                clock
            }
            .foregroundStyle(.inkPrimary)
            .padding(.leading, placement == .inline ? Spacing.l : Spacing.xs)
            .padding(.trailing, Spacing.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { if let rest = presenter.rest { DrainingBar(rest: rest) } }
            .tappableBackground()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(Text(verbatim: presenter.detail.map { "\(presenter.title), \($0)" } ?? ""))
        .accessibilityAddTraits(.isButton)
        // The accessory is a fixed-height capsule: past AX1 even one line no longer fits in it.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// Inline beside the minimised tab bar, or text too large for two lines in the fixed-height
    /// capsule (two lines overflowed it from XXL up).
    private var isInline: Bool {
        placement == .inline || dynamicTypeSize > .xLarge
    }

    /// "Resume workout, Push Day, 12 minutes" — one label for the whole button.
    private var accessibilityLabel: String {
        let elapsedMinutes = max(0, Int(Date().timeIntervalSince(delegate.active.dateCreated) / 60))
        return String(localized: "Resume workout, \(delegate.active.name), \(elapsedMinutes) minutes")
    }

    @ViewBuilder
    private var art: some View {
        if let exercise = presenter.next?.exercise {
            LoggedExerciseArt(imageName: exercise.imageName, exerciseId: exercise.templateId)
                .padding(Spacing.xxs)
                .frame(width: 40, height: 40)
                // The drawing is black and gray, so it keeps a light plate.
                .background(Color.surface, in: .circle)
        } else {
            Image(systemName: Symbol.finish).plateFont(.action).frame(width: 40, height: 40)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: presenter.title).plateFont(.plateTitle)
            if !isInline, let detail = presenter.detail {
                Text(verbatim: detail).plateFont(.detail)
            }
        }
        .lineLimit(1)
    }

    /// The rest left, or how long the workout has run. `restEndTime` clears when the rest ends, which
    /// redraws this.
    @ViewBuilder
    private var clock: some View {
        Group {
            if let rest = presenter.rest {
                Text(timerInterval: rest, countsDown: true)
            } else {
                Text(delegate.active.dateCreated, style: .timer).foregroundStyle(.inkSecondary)
            }
        }
        .plateFont(.plateTitle)
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .fixedSize()
    }
}

/// Soft orange that shortens as the rest goes.
private struct DrainingBar: View {
    let rest: ClosedRange<Date>

    var body: some View {
        TimelineView(.periodic(from: rest.lowerBound, by: 1)) { context in
            let total = max(1, rest.upperBound.timeIntervalSince(rest.lowerBound))
            let left = min(max(rest.upperBound.timeIntervalSince(context.date) / total, 0), 1)
            Color.doneArea
                .scaleEffect(x: left, anchor: .leading)
                .reducedMotionAnimation(.linear(duration: 1), value: left)
        }
        .accessibilityHidden(true)
    }
}

extension CoreBuilder {
    func trainingAccessoryView(router: AnyRouter, delegate: TrainingAccessoryDelegate) -> some View {
        return TrainingAccessoryView(
            presenter: TrainingAccessoryPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView(addNavigationStack: false) { router in
        TabView {
            Tab {
                Text("Tab")
            } label: {
                Text("Tab")
            }
        }
        .tabViewBottomAccessory {
            builder.trainingAccessoryView(
                router: router, 
                delegate: TrainingAccessoryDelegate(active: .mock)
            )
        }
    }
}
