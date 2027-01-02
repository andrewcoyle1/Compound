//
//  AddMealPresenter+Kept.swift
//  Compound
//
//  A photo that can't be read for want of a signal waits on this phone, and is read when there is one.
//

import SwiftUI

extension AddMealPresenter {
    /// How often a photo on the screen looks for a signal.
    static let signalCheck: Duration = .seconds(2)

    /// "Photo Kept" is what the photo's screen says.
    var isWaitingForSignal: Bool {
        isPhotoKept && check?.photo != nil && guesses.isEmpty && photoEstimate.state == .offline
    }

    /// When there was no signal to read it. It is let go once its foods are on the plate.
    func keepPhoto() {
        // Foods for another meal aren't a meal of their own to come back to.
        guard !isPicking, let image = check?.photo else { return }
        do {
            try keptPhotos.keep(image, note: check?.note ?? "", mealId: mealLog.mealId, date: mealLog.date)
            isPhotoKept = true
        } catch {
            interactor.trackEvent(eventName: "AddMealView_KeepPhoto_Fail", parameters: error.eventParameters, type: .severe)
        }
    }

    /// Its foods were added, or its meal was logged without it.
    func forgetKeptPhoto() {
        guard isPhotoKept else { return }
        keptPhotos.remove(mealId: mealLog.mealId)
        isPhotoKept = false
    }

    /// What was said about it since it was kept.
    func keepNote() {
        if isPhotoKept, guesses.isEmpty { keepPhoto() }
    }

    /// Opened again from the day: read at once where there is a signal, with what was said about it then.
    func onKeptPhotoOpened(_ kept: KeptMealPhoto) async {
        guard let image = kept.image else {
            onPhotoUnreadable()
            return
        }
        // Read first: with no signal still, picking the photo keeps it again without one.
        let note = kept.note
        isPhotoKept = true
        onPhotoPicked(image)
        onNoteChanged(note)
        await onEstimatePressed()
    }

    /// Reads it by itself once there is a signal, while it is on the screen.
    func readOnceOnline(every pause: Duration = signalCheck) async {
        while isWaitingForSignal, !Task.isCancelled {
            guard interactor.isOffline else {
                // Of its own: the screen stops waiting, and with it this task, as soon as it is asked.
                Task { await onEstimatePressed() }
                return
            }
            try? await Task.sleep(for: pause)
        }
    }
}
