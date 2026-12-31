//
//  ExerciseMoveTests.swift
//  CompoundUnitTests
//

import Testing
import UIKit
@testable import Compound

@MainActor
struct ExerciseMoveTests {

    @Test func aRepGoesThereAndBackAndStopsWhereItStarted() {
        let last = ExerciseReps.frames - 1
        #expect(ExerciseReps(at: 0).frame == 0)
        #expect(ExerciseReps(at: ExerciseReps.rep / 2).frame == last)
        #expect(ExerciseReps(at: ExerciseReps.rep / 4).frame == last / 2)
        #expect(ExerciseReps(at: ExerciseReps.rep * 3 / 4).frame == last / 2)
        #expect(ExerciseReps(at: ExerciseReps.length) == ExerciseReps(at: 0))
        #expect(ExerciseReps(at: ExerciseReps.length + 60) == ExerciseReps(at: 0))
    }

    @Test func noFrameIsOutsideTheStrip() {
        for step in 0...1_000 {
            let reps = ExerciseReps(at: ExerciseReps.length * Double(step) / 1_000)
            #expect((0..<ExerciseReps.frames).contains(reps.frame))
            #expect((0..<ExerciseReps.frames).contains(reps.next))
            #expect((0.0...1.0).contains(reps.blend))
        }
    }

    @Test("Every library exercise has both figures' picture and rep, in light and dark", arguments: ExerciseModel.mocks)
    func everyLibraryExerciseHasItsPictures(exercise: ExerciseModel) throws {
        let name = try #require(Constants.exerciseImageName(for: exercise))
        #expect(BodyFigure.woman.picture(name) != name)
        for figure in BodyFigure.allCases {
            let picture = figure.picture(name)
            #expect(UIImage(named: picture) != nil)
            #expect(ExerciseMove.url(of: ExerciseMove.strip(picture, isDark: false)) != nil)
            #expect(ExerciseMove.url(of: ExerciseMove.strip(picture, isDark: true)) != nil)
        }
    }

    @Test func aStripDecodesToAllItsFrames() async {
        for picture in ["BarbellSquat", "BarbellSquat-woman"] {
            #expect(await ExerciseMove.load(ExerciseMove.strip(picture, isDark: false)).count == ExerciseReps.frames)
        }
        #expect(await ExerciseMove.load("NoSuchStrip").isEmpty)
    }

    @Test func aSessionStoresNoPictureTheOtherAppsLack() throws {
        for (name, picture) in ["Dumbbell Curl": "DumbbellCurl", "Hack Squat": "HackSquat"] {
            var exercise = WorkoutExerciseModel.mock
            exercise.name = name
            exercise.imageName = picture
            let data = try JSONEncoder().encode(exercise)
            let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(json["image_name"] as? String == (name == "Hack Squat" ? picture : nil))
            #expect(try JSONDecoder().decode(WorkoutExerciseModel.self, from: data).imageName == picture)
        }
    }

    @Test func theLibraryHasAllItsExercises() {
        #expect(ExerciseModel.mocks.count == 136)
    }
}
