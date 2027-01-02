//
//  ProfileHero.swift
//  Compound
//
//  The top of a profile: who it is, and under that the reader's own plates or a friend's last workout.
//

import SwiftUI

struct ProfileHero: View {
    let presenter: SocialProfilePresenter
    let user: UserModel
    let hue: Int?

    private static let face: CGFloat = 72
    private static let corner: CGFloat = 40
    /// Far enough up to be behind the bar, and whatever a pull shows over it.
    private static let above: CGFloat = 1_000

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            who.padding(.horizontal, Spacing.l)
            if presenter.showsOwnThings {
                PlateBar(plates: presenter.plates)
                actions.padding(.horizontal, Spacing.l)
            } else {
                lastWorkout.padding(.horizontal, Spacing.l)
            }
        }
        .padding(.top, Spacing.s)
        .padding(.bottom, Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            UnevenRoundedRectangle(bottomLeadingRadius: Self.corner, bottomTrailingRadius: Self.corner, style: .continuous)
                .fill(Color.surface)
                .padding(.top, -Self.above)
        }
    }

    // MARK: - Who it is

    private var who: some View {
        AdaptiveStack(spacing: Spacing.l) {
            PersonFace(
                name: presenter.isNameless ? "?" : presenter.name, imageUrl: user.profileImageNameCalculated, hue: hue,
                fraction: presenter.weekFraction, size: Self.face
            )
            .overlay(alignment: .bottomTrailing) {
                if presenter.awayUntil != nil {
                    Image(systemName: Symbol.away)
                        .plateFont(.noteStrong)
                        .dynamicTypeSize(...DynamicTypeSize.large)
                        .frame(width: PlateMetrics.stepCircle, height: PlateMetrics.stepCircle)
                        .background(Color.surface, in: .circle)
                        .accessibilityHidden(true)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                if presenter.isNameless {
                    Button("Add Your Name") { presenter.onEditProfilePressed() }
                        .buttonStyle(.platePress)
                        .modifier(NameLook())
                } else {
                    Text(verbatim: presenter.name).modifier(NameLook()).accessibilityAddTraits(.isHeader)
                }
                if !presenter.underName.isEmpty {
                    Text(verbatim: presenter.underName).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
            }
        }
    }

    // MARK: - The reader's own

    private var actions: some View {
        VStack(spacing: Spacing.s) {
            if case .sharePlate(let plate) = presenter.mainAction {
                Button("Share This Plate", systemImage: Symbol.share) { presenter.onSharePlatePressed(plate) }
                    .buttonStyle(.platePrimaryWide)
            }
            PlateButtonPair {
                Button("Edit", systemImage: Symbol.edit) { presenter.onEditProfilePressed() }
                    .accessibilityLabel("Edit Profile")
                if presenter.plateEarnedToday == nil {
                    Button("Share", systemImage: Symbol.share) { Task { await presenter.onShareProfilePressed() } }
                        .accessibilityLabel("Share Profile")
                }
                if let goal = presenter.weeklyGoalText {
                    Button(goal, systemImage: Symbol.goal) { presenter.onWeeklyGoalPressed() }
                }
            }
            .buttonStyle(PickStyle(isPicked: false, isWide: true, isOnCanvas: false))
        }
    }

    // MARK: - A friend's

    @ViewBuilder
    private var lastWorkout: some View {
        if let session = presenter.lastWorkout {
            if presenter.isAsFriend {
                LastWorkout(session: session, imageName: presenter.imageName(of: session))
            } else {
                Button { presenter.onSessionPressed(session) } label: {
                    LastWorkout(session: session, imageName: presenter.imageName(of: session))
                }
                .buttonStyle(.platePress)
            }
        } else if presenter.isAsFriend || presenter.hasLoadedSessions {
            VStack(alignment: .leading, spacing: 0) {
                Text("No workouts yet").plateFont(.plateTitle)
                Text("Finished workouts show up here.").plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            .padding(.vertical, Spacing.m)
        }
    }
}

private struct NameLook: ViewModifier {
    func body(content: Content) -> some View {
        content
            .plateFont(.figureLarge)
            .multilineTextAlignment(.leading)
            .lineLimit(2)
            .minimumScaleFactor(0.6)
    }
}

/// What a friend did last, large, with its first exercise beside it.
private struct LastWorkout: View {
    let session: WorkoutSessionModel
    let imageName: String?

    private static let art: CGFloat = 150

    @Environment(\.ownExerciseMuscles) private var ownExerciseMuscles

    var body: some View {
        AdaptiveStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Last workout").plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                Text(verbatim: session.name)
                    .plateFont(.footFigure)
                    .lineLimit(3)
                    .minimumScaleFactor(0.6)
                    .padding(.bottom, Spacing.xs)
                Group {
                    Text(verbatim: when)
                    Text("\(session.exercises.count) exercises")
                    if let minutes { Text("\(minutes) minutes") }
                }
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            ExerciseArtSpace(imageName: imageName, focus: ownExerciseMuscles.first(in: session))
                .frame(width: Self.art, height: Self.art)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var minutes: Int? {
        session.activeDuration.map { Int(($0 / 60).rounded()) }.flatMap { $0 > 0 ? $0 : nil }
    }

    /// "Today, 9:12 AM", "Yesterday, 6:40 PM", "December 5"
    private var when: String {
        let time = session.dateCreated.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(session.dateCreated) { return String(localized: "Today, \(time)") }
        if Calendar.current.isDateInYesterday(session.dateCreated) { return String(localized: "Yesterday, \(time)") }
        return ProfileWords.date(session.dateCreated)
    }
}
