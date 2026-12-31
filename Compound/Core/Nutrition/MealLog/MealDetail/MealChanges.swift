//
//  MealChanges.swift
//  Compound
//
//  What has been changed about a logged meal and not saved yet. It is kept apart from the meal, so that
//  nothing changes until Save, each change can be put back, and one saved meanwhile on another device stays.
//

import Foundation

struct MealChanges: Equatable {
    /// Foods whose amount is another one now, by the item's id.
    private var amounts: [String: MealItemModel] = [:]
    private var removed: Set<String> = []
    private var added: [MealItemModel] = []
    var date: Date?
    var notes: String?

    /// A food of the meal as it would be.
    struct Food: Identifiable, Equatable {
        let item: MealItemModel
        /// As it is logged, unless it has just been added.
        let logged: MealItemModel?
        let isRemoved: Bool

        var id: String { item.itemId }
        var isAdded: Bool { logged == nil }
        var isChanged: Bool { logged.map { $0 != item } ?? false }
    }

    func foods(of meal: MealLogModel) -> [Food] {
        meal.items.map { Food(item: amounts[$0.itemId] ?? $0, logged: $0, isRemoved: removed.contains($0.itemId)) }
            + added.map { Food(item: $0, logged: nil, isRemoved: false) }
    }

    /// How many there are, for the Save button. One to a food that is gone from the meal isn't one.
    func count(in meal: MealLogModel) -> Int {
        let foods = foods(of: meal).count { $0.isRemoved || $0.isAdded || $0.isChanged }
        let isMoved = date.map { $0 != meal.date } ?? false
        let isNoted = notes.map { $0 != meal.notes ?? "" } ?? false
        return foods + (isMoved ? 1 : 0) + (isNoted ? 1 : 0)
    }

    /// The meal with them made.
    func applied(to meal: MealLogModel) -> MealLogModel {
        let date = date ?? meal.date
        return MealLogModel(
            mealId: meal.mealId,
            authorId: meal.authorId,
            dayKey: self.date?.dayKey ?? meal.dayKey,
            date: date,
            items: foods(of: meal).filter { !$0.isRemoved }.map(\.item),
            // An empty note, not none: a save leaves out a field with nothing in it, and the old one would stay.
            notes: notes ?? meal.notes
        )
    }

    // MARK: - Making them

    mutating func change(_ item: MealItemModel) {
        if let index = added.firstIndex(where: { $0.itemId == item.itemId }) {
            added[index] = item
        } else {
            amounts[item.itemId] = item
        }
    }

    /// As it is logged again.
    mutating func undoChange(of id: String) {
        amounts[id] = nil
    }

    /// Its figures put right: an amount that is waiting for Save has them too.
    mutating func fix(_ id: String, with fixed: (MealItemModel) -> MealItemModel) {
        if let item = amounts[id] { amounts[id] = fixed(item) }
        if let index = added.firstIndex(where: { $0.itemId == id }) { added[index] = fixed(added[index]) }
    }

    /// Gone from the meal, so there is nothing left to change.
    mutating func forget(_ id: String) {
        amounts[id] = nil
        removed.remove(id)
    }

    mutating func add(_ items: [MealItemModel]) {
        added += items.map { $0.asNewItem() }
    }

    /// One just added goes; one that is logged stays in sight until Save, to be put back.
    mutating func takeOff(_ id: String) {
        if added.contains(where: { $0.itemId == id }) {
            added.removeAll { $0.itemId == id }
        } else {
            removed.insert(id)
        }
    }

    mutating func putBack(_ id: String) {
        removed.remove(id)
    }

    /// Another food in one's place.
    mutating func swap(_ id: String, for item: MealItemModel) {
        takeOff(id)
        add([item])
    }
}
