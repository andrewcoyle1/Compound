//
//  ExercisePicture.swift
//  Compound
//
//  What is drawn for an exercise: its picture, or what it works when it has none.
//

import SwiftUI

struct ExercisePicture: Hashable {
    var imageName: String?
    /// Only when there is no picture, and the drawing has one of its muscles.
    var focus: MuscleFocus?

    init() { }

    init(_ exercise: ExerciseModel) {
        imageName = Constants.exerciseImageName(for: exercise)
        if imageName == nil {
            let focus = MuscleFocus(exercise)
            self.focus = focus.isDrawn ? focus : nil
        }
    }

    var isEmpty: Bool { imageName == nil && focus == nil }

    /// The one that stands for them all: the first with a picture, else the first with muscles.
    static func first(of exercises: [ExerciseModel]) -> ExercisePicture {
        let pictures = exercises.map { ExercisePicture($0) }
        return pictures.first { $0.imageName != nil } ?? pictures.first { !$0.isEmpty } ?? ExercisePicture()
    }

    /// Up to three different ones, in order.
    static func few(of exercises: [ExerciseModel]) -> [ExercisePicture] {
        var few: [ExercisePicture] = []
        for exercise in exercises where few.count < 3 {
            let picture = ExercisePicture(exercise)
            if !picture.isEmpty, !few.contains(picture) { few.append(picture) }
        }
        return few
    }
}

extension WorkoutTemplateModel {
    /// The drawing that stands for it.
    var picture: ExercisePicture { .first(of: exercises.map(\.exercise)) }
}

/// What the person's own exercises work, by exercise id. A logged workout keeps no muscles, and only
/// an exercise of their own can lack a picture.
struct OwnExerciseMuscles: Equatable {
    private let focuses: [String: MuscleFocus]

    init(_ exercises: [ExerciseModel] = []) {
        focuses = Dictionary(exercises.map { ($0.id, MuscleFocus($0)) }, uniquingKeysWith: { first, _ in first })
            .filter { $0.value.isDrawn }
    }

    subscript(exerciseId: String?) -> MuscleFocus? { exerciseId.flatMap { focuses[$0] } }

    /// For a whole workout: the first of its exercises that has any.
    func first(in session: WorkoutSessionModel) -> MuscleFocus? {
        session.exercises.lazy.compactMap { self[$0.templateId] }.first
    }
}

extension EnvironmentValues {
    /// Set once, in `AppView`, from the person's own exercises.
    @Entry var ownExerciseMuscles = OwnExerciseMuscles()
}

/// `ExerciseArt` for an exercise of a workout, by the library exercise it was made from.
struct LoggedExerciseArt: View {
    let imageName: String?
    let exerciseId: String?

    @Environment(\.ownExerciseMuscles) private var ownExerciseMuscles

    var body: some View {
        ExerciseArt(imageName: imageName, focus: ownExerciseMuscles[exerciseId])
    }
}

#Preview {
    HStack {
        LoggedExerciseArt(imageName: nil, exerciseId: "mine").frame(width: 44, height: 44)
        LoggedExerciseArt(imageName: nil, exerciseId: "mine").frame(width: 100, height: 100)
        LoggedExerciseArt(imageName: "BarbellSquat", exerciseId: nil).frame(width: 100, height: 100)
    }
    .padding()
    .background(Color.surface)
    .environment(\.ownExerciseMuscles, OwnExerciseMuscles([
        ExerciseModel(
            id: "mine", authorId: "me", name: "Landmine Row", trackableMetrics: [.weight, .reps], type: nil, laterality: nil,
            muscleGroups: [.lats: .primary, .biceps: .secondary], isBodyweight: false, rangeOfMotion: 0, stability: 0,
            bodyWeightContribution: 0, alternateNames: []
        )
    ]))
}
