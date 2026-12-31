//
//  SetRestSheet.swift
//  Compound
//
//  The rest picker: minutes and seconds wheels in a compact sheet. Opened by a set row's Rest
//  Timer swipe and by Exercise Settings' rest override.
//

import SwiftUI

extension CoreRouter {
    /// The sheet closes itself once the time is set. Pulled down, nothing changes.
    func showRestModal(
        primaryButtonAction: @escaping () -> Void,
        minutesSelection: Binding<Int>,
        secondsSelection: Binding<Int>
    ) {
        router.showScreen(.sheetConfig(config: .half)) { router in
            SetRestSheet(minutes: minutesSelection, seconds: secondsSelection) {
                primaryButtonAction()
                router.dismissScreen()
            }
        }
    }
}

/// The rest picker behind a set's Rest Timer and Exercise Settings' rest override.
struct SetRestSheet: View {
    @Binding var minutes: Int
    @Binding var seconds: Int
    let onSave: () -> Void

    var body: some View {
        WheelsSheet(title: String(localized: "Set Rest"), onDone: onSave) {
            Picker("Minutes", selection: $minutes) {
                ForEach(0..<60, id: \.self) { minute in
                    Text("\(minute) min").tag(minute)
                }
            }
            Picker("Seconds", selection: $seconds) {
                ForEach(0..<60, id: \.self) { second in
                    Text("\(second) s").tag(second)
                }
            }
        }
    }
}
