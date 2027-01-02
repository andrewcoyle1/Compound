//
//  AddMealPresenter+Estimate.swift
//  Compound
//
//  A photo of the meal, or the user's words for it, and the foods an AI makes of them: looked at one at a time
//  or not at all, and on the plate only once they are added.
//

import SwiftUI

extension AddMealPresenter {

    // MARK: - Photo

    /// Kept once the user has been told where a meal's photo goes.
    static let photoDisclosedKey = "meal_photo_disclosed"

    /// Straight to the camera, but for the first time, when it says where the photo goes. Pressed again, it
    /// closes.
    func onPhotographPressed() {
        guard camera != .meal else {
            closeCamera()
            return
        }
        guard !defaults.bool(forKey: Self.photoDisclosedKey) else {
            Task { await openMealCamera() }
            return
        }
        router.showPhotoDisclosure(
            onTake: { [weak self] in
                Task { @MainActor in
                    self?.defaults.set(true, forKey: Self.photoDisclosedKey)
                    await self?.openMealCamera()
                }
            },
            onChoose: { [weak self] in
                Task { @MainActor in
                    self?.defaults.set(true, forKey: Self.photoDisclosedKey)
                    self?.isPhotoLibraryShown = true
                }
            }
        )
    }

    func onChoosePhotoPressed() {
        isPhotoLibraryShown = true
    }

    /// Shown before it is sent, so that the first estimate knows what the photo can't show. Another photo's
    /// foods take the place of the last one's, where those weren't added.
    func onPhotoPicked(_ image: UIImage) {
        closeCamera()
        photoEstimate.startOver()
        check = EstimateCheck(photo: image, after: check)
        isChecking = true
        // Before it is described, so that closing the app doesn't lose it.
        if interactor.isOffline { keepPhoto() }
    }

    // MARK: - Asking

    /// What the foods being checked are asked of.
    var checkEstimate: MealEstimates { check?.photo == nil ? wordsEstimate : photoEstimate }

    /// What was typed in the search field, as a whole meal.
    func onEstimateWordsPressed() async {
        let words = String(search.text.prefix(MealEstimates.longestDescription))
        guard let found = await wordsEstimate.items(describedAs: words), !found.isEmpty else { return }
        check = EstimateCheck(words: words, after: check)
        check?.take(asOwnFoods(found), asked: words)
        isChecking = true
        searchEnds += 1
        search.text = ""
        interactor.playHaptic(option: .success)
    }

    /// For the first time, with a note it didn't have before, or again after no answer.
    func onEstimatePressed() async {
        isWritingNote = false
        await ask()
    }

    func onNoteChanged(_ note: String) {
        check?.note = String(note.prefix(MealEstimates.longestDescription))
    }

    private func ask() async {
        // A second tap would use up another of the day's estimates.
        guard let asked = check, checkEstimate.state != .asking else { return }
        check?.ask()
        let found = if let photo = asked.photo {
            await photoEstimate.items(in: photo, note: asked.note)
        } else {
            await wordsEstimate.items(describedAs: asked.note)
        }
        guard check?.id == asked.id else { return }
        // No answer, or none of use, leaves the foods there were.
        guard let found, !found.isEmpty else {
            if asked.items.isEmpty, photoEstimate.state == .offline { keepPhoto() }
            return
        }
        check?.take(asOwnFoods(found), asked: asked.note)
        interactor.playHaptic(option: .success)
    }

    private func asOwnFoods(_ found: [MealItemModel]) -> [MealItemModel] {
        found.takingFigures(from: interactor.foods, loggedIn: interactor.userMeals)
    }

    func onPhotoUnreadable() {
        router.showSimpleAlert(
            title: String(localized: "Unable to Load Photo"),
            subtitle: String(localized: "Please try again.")
        )
    }

    // MARK: - Checking it

    var guesses: [MealItemModel] { check?.items ?? [] }

    /// How many foods wait to be added. `nil` for none.
    var pendingCount: Int? { guesses.isEmpty ? nil : guesses.count }

    /// The foods of the plate once the guesses are on it. A food that was there already has both amounts.
    var itemsWithGuesses: [MealItemModel] { Tray.onceEach(mealLog.items + guesses) }

    /// The open guess has the figures of a food in the user's library, and only its amount was judged.
    var isOpenGuessOwnFood: Bool {
        guard let item = check?.open, item.sourceType == .ingredient else { return false }
        return food(item.sourceId) != nil
    }

    func onCheckPressed() {
        isChecking = true
    }

    /// Back to the plate, without them.
    func onCheckClosed() {
        check?.close()
        isWritingNote = false
        isChecking = false
    }

    /// On the plate, to go on filling it.
    func onAddGuessesPressed() {
        interactor.playHaptic(option: .success)
        addGuesses()
    }

    func addGuesses() {
        let keys = Set(guesses.map(\.foodKey))
        estimated.formUnion(keys)
        bring(itemsWithGuesses.filter { keys.contains($0.foodKey) })
        if check?.photo != nil, !keys.isEmpty { forgetKeptPhoto() }
        check = nil
        isWritingNote = false
        isChecking = false
    }

    func onGuessPressed(_ item: MealItemModel) {
        interactor.playHaptic(option: .selection)
        guard check?.openKey != item.foodKey else {
            check?.close()
            return
        }
        check?.open(item, food: item.sourceType == .ingredient ? food(item.sourceId) : nil)
    }

    func onGuessChanged(_ change: (inout AmountEdit) -> Void) {
        check?.change(change)
    }

    func onGuessFigurePressed() {
        guard let edit = check?.edit else { return }
        check?.typing = check?.typing == nil ? KeypadEntry(edit.shown, fractionDigits: edit.isInParts ? 2 : 1) : nil
    }

    func onGuessTyped() {
        guard let typing = check?.typing else { return }
        check?.typing = nil
        onGuessChanged { $0.show(typing.value) }
    }

    func onGuessRemoved() {
        interactor.playHaptic(option: .selection)
        check?.removeOpen()
    }

    /// The food it should have been, at the weight the AI judged.
    func onGuessSwapPressed() {
        guard let guess = check?.open else { return }
        pick { [weak self] items in
            guard let self, let first = items.first else { return }
            let old = check?.open ?? guess
            check?.swap(old, for: first.atQuantity(of: old))
            check?.add(Array(items.dropFirst()))
        }
    }

    /// A food the AI missed.
    func onGuessMissingPressed() {
        pick { [weak self] items in self?.check?.add(items) }
    }

    private func pick(_ onPicked: @escaping ([MealItemModel]) -> Void) {
        router.showAddMealView(delegate: AddMealDelegate(
            mealLog: MealLogModel(authorId: mealLog.authorId, dayKey: mealLog.dayKey, date: mealLog.date, items: []),
            opensOn: .search,
            onPicked: onPicked
        ))
    }

    /// The day after all of the plate, with the guesses while they are being checked.
    var dayLeft: DayLeft {
        var plate = mealLog
        if isChecking { plate.items = itemsWithGuesses }
        // Silent: a local read; empty is the fallback.
        let meals = ((try? interactor.getMeals(for: mealLog.dayKey)) ?? []).filter { $0.mealId != mealLog.mealId }
        return DayLeft(
            moment: Calendar.current.isDateInToday(mealLog.date) ? .afterThis : .day(mealLog.date),
            before: DayLeft.Amounts(meals),
            adding: DayLeft.Amounts([plate]),
            target: dailyTarget
        )
    }
}

extension MealItemModel {
    /// This food at as much as there was of another, when both have a weight or both a volume. A swap keeps
    /// how much was on the plate.
    func atQuantity(of other: MealItemModel) -> MealItemModel {
        let pairs = [(resolvedGrams, other.resolvedGrams), (resolvedMilliliters, other.resolvedMilliliters)]
        for case (let own?, let wanted?) in pairs where own > 0 && wanted > 0 {
            return with(amount: NutritionScaling.rounded(amount * wanted / own, places: 2))
        }
        return self
    }
}
