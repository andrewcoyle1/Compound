//
//  CheerFoot.swift
//  Compound
//

import SwiftUI

/// Under a friend's workout, on Social and on the workout's own page: cheer it, talk about it, or take a copy.
struct CheerFoot: View {
    let workout: WorkoutSessionRowPresenter
    let firstName: String

    var body: some View {
        HStack(spacing: Spacing.s) {
            Group {
                if workout.isLiked {
                    Button("Cheered", systemImage: Symbol.selected) { workout.onLikeButtonPressed() }
                        .buttonStyle(.plateDoneWide)
                        .accessibilityHint("Takes your cheer back")
                } else {
                    Button(firstName.isEmpty ? String(localized: "Cheer") : String(localized: "Cheer \(firstName)"), systemImage: Symbol.cheer) { workout.onLikeButtonPressed() }
                        .buttonStyle(.platePrimaryWide)
                }
            }
            .sensoryFeedback(.success, trigger: workout.isLiked) { _, isLiked in isLiked }
            .accessibilityIdentifier("Social.cheer")
            Button("Comments", systemImage: Symbol.comment) { workout.onCommentButtonPressed() }
                .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide))
                .leftOutWhenFolded()
            Button("Copy to My Workouts", systemImage: Symbol.copy) { workout.onSaveAsTemplatePressed() }
                .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide))
                .leftOutWhenFolded()
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    return RouterView { router in
        CheerFoot(
            workout: WorkoutSessionRowPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: builder),
                delegate: .mock
            ),
            firstName: "Maya"
        )
        .padding()
    }
}
