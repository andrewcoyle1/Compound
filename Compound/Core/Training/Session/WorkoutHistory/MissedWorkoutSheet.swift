//
//  MissedWorkoutSheet.swift
//  Compound
//

import SwiftUI

/// "What did you do?" A workout that was done and never logged, on the day it was done.
struct MissedWorkoutSheet: View {
    /// The last time of each usual workout, the latest first.
    let workouts: [WorkoutSessionModel]
    let onAdd: (WorkoutSessionModel, Date, _ isFilled: Bool) -> Void

    @State private var pickedId: String?
    @State private var start: Date
    @State private var isFilled = true

    /// - Parameter start: when it was, where that is known.
    init(workouts: [WorkoutSessionModel], start: Date? = nil, onAdd: @escaping (WorkoutSessionModel, Date, Bool) -> Void) {
        self.workouts = workouts
        self.onAdd = onAdd
        let last = workouts.first?.dateCreated ?? Date()
        // Yesterday, at the time of the last one.
        _start = State(initialValue: start ?? WorkoutDayline.moved(last, to: Date().addingTimeInterval(-86_400)))
    }

    private var picked: WorkoutSessionModel? { workouts.first { $0.id == pickedId } ?? workouts.first }

    var body: some View {
        SheetFrame(detents: [.large]) {
            Text("What Did You Do?").plateFont(.title).accessibilityAddTraits(.isHeader)
            PlateGrid {
                ForEach(workouts) { workout in
                    ChoicePlate(
                        title: workout.name,
                        detail: String(localized: "\(workout.exercises.count) exercises"),
                        isPicked: workout.id == picked?.id
                    ) { pickedId = workout.id }
                }
            }
            DatePicker(selection: $start, in: ...Date(), displayedComponents: [.date, .hourAndMinute]) {
                Text("Started at").plateFont(.plateTitle)
            }
                .padding(Spacing.l)
                .plateSurface()
            PlateGrid {
                ChoicePlate(
                    title: String(localized: "Fill In Last Time’s Sets"),
                    detail: String(localized: "then fix what was different"),
                    isPicked: isFilled
                ) { isFilled = true }
                ChoicePlate(
                    title: String(localized: "Start With Nothing"),
                    detail: String(localized: "add each exercise"),
                    isPicked: !isFilled
                ) { isFilled = false }
            }
            ProgressNote(
                symbol: Symbol.selected,
                title: String(localized: "It counts"),
                detail: String(localized: "For your records and your week, on the day you did it.")
            )
        }
        .footAction(String(localized: "Add \(picked?.name ?? "")"), symbol: Symbol.add, isEnabled: picked != nil) {
            if let picked { onAdd(picked, start, isFilled) }
        }
    }
}

#Preview {
    MissedWorkoutSheet(workouts: WorkoutSessionModel.mocks) { _, _, _ in }
}
