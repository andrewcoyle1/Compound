//
//  SharedBarCards.swift
//  Compound
//
//  What is under the faces on Social: one person's last workout, or why there isn't one.
//

import SwiftUI

/// Someone's last workout this week. It is a button that opens the workout.
struct CircleWorkoutCard: View {
    /// Which of their own week's workouts it was.
    struct Place: Equatable {
        /// "3rd"
        let number: String
        /// "of 4", until they are past it.
        let goal: String?
        /// "this week", or that it is full.
        let week: String
    }

    /// "40 min ago"
    let when: String
    let place: Place
    let name: String
    /// "48 min, 16 sets"
    let detail: String
    /// "Barbell Squat, 100 kg × 6", for a best.
    let record: String?
    let imageName: String?
    var focus: MuscleFocus?
    let cheerFaces: [FaceStack.Face]
    let cheers: String
    let action: () -> Void

    private static let art: CGFloat = 124

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.m) {
                HStack(alignment: .bottom, spacing: Spacing.s) {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(verbatim: when).plateFont(.detail).foregroundStyle(.inkSecondary)
                        Figure(place.number, unit: place.goal, font: .footFigure, unitColor: .inkPrimary)
                        Text(verbatim: place.week).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                        Text(verbatim: name).plateFont(.title).lineLimit(2).minimumScaleFactor(0.8).padding(.top, Spacing.s)
                        Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !dynamicTypeSize.isAccessibilitySize {
                        ExerciseArt(imageName: imageName, focus: focus).frame(width: Self.art, height: Self.art)
                    }
                }
                if let record {
                    Label { Text(verbatim: record) } icon: { Image(systemName: Symbol.personalRecord) }
                        .plateFont(.detailStrong)
                }
                HStack(spacing: Spacing.s) {
                    if !cheerFaces.isEmpty { FaceStack(faces: cheerFaces) }
                    Text(verbatim: cheers).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(Spacing.l)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the workout")
        .accessibilityIdentifier("Social.workoutCard")
    }
}

/// A few words on a card: a quiet week, a full bar, a new week. Something can stand under them.
struct CircleNoteCard<Extra: View>: View {
    var above: String?
    let title: String
    let detail: String
    /// Nil when there is nowhere to go.
    var action: (() -> Void)?
    @ViewBuilder var extra: Extra

    var body: some View {
        if let action {
            Button(action: action) { card }.buttonStyle(.platePress)
        } else {
            card.accessibilityElement(children: .combine)
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                if let above { Text(verbatim: above).plateFont(.detail).foregroundStyle(.inkSecondary) }
                Text(verbatim: title).plateFont(.footFigure)
            }
            extra
            Text(verbatim: detail).plateFont(.body).foregroundStyle(.inkSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.l)
        .plateSurface()
    }
}

extension CircleNoteCard where Extra == EmptyView {
    init(above: String? = nil, title: String, detail: String, action: (() -> Void)? = nil) {
        self.init(above: above, title: title, detail: detail, action: action, extra: { EmptyView() })
    }
}

/// The plates someone still has to put on, for a quiet week.
struct MissingPlates: View {
    let count: Int
    private static let size = CGSize(width: 14, height: 56)

    var body: some View {
        HStack(spacing: Spacing.s) {
            ForEach(0..<max(count, 0), id: \.self) { _ in
                DashedOutline(radius: Radius.s).frame(width: Self.size.width, height: Self.size.height)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Nobody on the bar yet: the reader's own face with an empty place on each side.
struct LoadItWithSomeone: View {
    let name: String
    let imageUrl: String?
    let fraction: Double

    var body: some View {
        VStack(spacing: Spacing.l) {
            HStack(spacing: Spacing.l) {
                empty
                PersonFace(name: name, imageUrl: imageUrl, fraction: fraction, size: 88)
                empty
            }
            .accessibilityHidden(true)
            VStack(spacing: Spacing.s) {
                Text("Load It With Someone").plateFont(.footFigure).accessibilityAddTraits(.isHeader)
                Text("Each friend adds their own workouts to the same bar. Nobody is ranked.")
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.l)
    }

    private var empty: some View {
        Circle()
            .strokeBorder(.inkTertiary, style: StrokeStyle(lineWidth: PlateMetrics.dash, dash: PlateMetrics.dashPattern))
            .frame(width: 58, height: 58)
    }
}

#Preview {
    ScrollView {
        VStack(spacing: Spacing.m) {
            CircleWorkoutCard(
                when: "40 min ago",
                place: .init(number: "3rd", goal: "of 4", week: "this week"),
                name: "Leg Day",
                detail: "48 min, 16 sets",
                record: "Barbell Squat, 100 kg × 6",
                imageName: Constants.exerciseImageName(for: "Barbell Squat"),
                cheerFaces: [.init(id: "p", name: "Priya", imageUrl: nil, hue: 1), .init(id: "t", name: "Tom", imageUrl: nil, hue: 2)],
                cheers: "Priya and Tom",
                action: { }
            )
            CircleNoteCard(above: "last trained Friday", title: "A quiet week so far", detail: "Three workouts is Tom's own goal.") {
                MissingPlates(count: 3)
            }
            LoadItWithSomeone(name: "Andrew", imageUrl: nil, fraction: 0.5)
        }
        .padding()
    }
    .background(Color.canvas)
}
