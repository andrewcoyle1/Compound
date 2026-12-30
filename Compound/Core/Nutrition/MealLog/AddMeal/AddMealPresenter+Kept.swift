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
    var isWaitingForSignal: Bool { isPhotoKept && photoItems.isEmpty && photoEstimate.state == .offline }

    /// After each try: kept if there was no signal, and let go once its foods are on the plate.
    func keepOrForgetPhoto() {
        // Foods for another meal aren't a meal of their own to come back to.
        guard !isPicking, let image = photo?.image else { return }
        if !photoItems.isEmpty {
            forgetKeptPhoto()
        } else if photoEstimate.state == .offline {
            do {
                try keptPhotos.keep(image, mealId: mealLog.mealId, date: mealLog.date)
                isPhotoKept = true
            } catch {
                interactor.trackEvent(eventName: "AddMealView_KeepPhoto_Fail", parameters: error.eventParameters, type: .severe)
            }
        }
    }

    /// Read, or its meal was logged without it.
    func forgetKeptPhoto() {
        guard isPhotoKept else { return }
        keptPhotos.remove(mealId: mealLog.mealId)
        isPhotoKept = false
    }

    /// Opened again from the day: read at once where there is a signal.
    func onKeptPhotoOpened(_ kept: KeptMealPhoto) async {
        guard let image = kept.image else {
            onPhotoUnreadable()
            return
        }
        isPhotoKept = true
        await onPhotoPicked(image)
    }

    /// Reads it by itself once there is a signal, while it is on the screen.
    func readOnceOnline(every pause: Duration = signalCheck) async {
        while isWaitingForSignal, !Task.isCancelled {
            guard interactor.isOffline else {
                // Of its own: the screen stops waiting, and with it this task, as soon as it is asked.
                Task { await onTryPhotoAgainPressed() }
                return
            }
            try? await Task.sleep(for: pause)
        }
    }
}
