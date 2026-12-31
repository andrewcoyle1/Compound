//
//  WorkoutSessionTimingSheets.swift
//  Compound
//
//  The two pickers behind a finished session's Start Time and Duration rows. The session detail
//  presenter owns the values and the save.
//

import SwiftUI

/// The start as picked, held until Done: closing leaves the session as it was.
struct WorkoutSessionStartTimeSheet: View {
    let date: Date
    let onSave: (Date) -> Void

    var body: some View {
        WhenSheet(
            title: String(localized: "Start Time"),
            detail: String(localized: "The workout keeps its duration; only when it started changes."),
            range: Date.distantPast...Date.now,
            date: date,
            onDone: onSave
        )
    }
}

struct WorkoutSessionDurationSheet: View {
    @Binding var hours: Int
    @Binding var minutes: Int
    let onSave: () -> Void

    var body: some View {
        WheelsSheet(title: String(localized: "Duration"), onDone: onSave) {
            Picker("Hours", selection: $hours) {
                ForEach(0..<13, id: \.self) { hour in
                    Text("\(hour) hr").tag(hour)
                }
            }
            Picker("Minutes", selection: $minutes) {
                ForEach(0..<60, id: \.self) { minute in
                    Text("\(minute) min").tag(minute)
                }
            }
        }
    }
}

extension CoreRouter {
    func showSessionStartTimeView(date: Binding<Date>, onSave: @escaping () -> Void) {
        router.showScreen(.sheet) { _ in
            WorkoutSessionStartTimeSheet(date: date.wrappedValue) { picked in
                date.wrappedValue = picked
                onSave()
            }
        }
    }

    func showSessionDurationView(hours: Binding<Int>, minutes: Binding<Int>, onSave: @escaping () -> Void) {
        router.showScreen(.sheetConfig(config: .half)) { router in
            WorkoutSessionDurationSheet(hours: hours, minutes: minutes) {
                onSave()
                router.dismissScreen()
            }
        }
    }
}

#Preview("Start time") {
    WorkoutSessionStartTimeSheet(date: .now) { _ in }
}

#Preview("Duration") {
    @Previewable @State var hours = 1
    @Previewable @State var minutes = 15
    WorkoutSessionDurationSheet(hours: $hours, minutes: $minutes) { }
}
