//
//  EstimateCheck.swift
//  Compound
//

import SwiftUI

/// The foods an AI made of a photo or of the user's words, while they are looked at. None of them is on the
/// plate until they are added.
struct EstimateCheck: Identifiable {
    enum Source {
        case photo(UIImage)
        case words
    }

    let id = UUID()
    let source: Source
    private(set) var items: [MealItemModel]
    /// Opened, changed or swapped. The others are still only guesses.
    private(set) var checked: Set<String> = []
    /// What the photo can't show, or the words the foods came from.
    var note = ""
    /// The note that the foods there are now came from.
    private(set) var askedNote = ""
    /// Asked once at least. Until then a photo waits for what the user has to say about it.
    private(set) var isAsked = false

    private(set) var openKey: String?
    /// The amount of the one that is open.
    private(set) var edit: AmountEdit?
    var typing: KeypadEntry?

    /// Foods that another estimate leaves as they are: changed or picked by the user, or from another check.
    private var settled: Set<String>
    /// The names of those taken off or swapped, which another estimate would only bring back.
    private var dropped: Set<String> = []
    /// From a check before this one that weren't added yet.
    let carried: [MealItemModel]

    init(photo: UIImage, after last: EstimateCheck?) {
        // Another photo replaces the last one. What came from words stays.
        let carried = last.map { $0.photo == nil ? $0.items : $0.carried } ?? []
        self.init(source: .photo(photo), carried: carried)
        // Taken again, it is most often the same meal.
        if let last, last.photo != nil { note = last.note }
    }

    init(words: String, after last: EstimateCheck?) {
        self.init(source: .words, carried: last?.items ?? [])
        note = words
        isAsked = true
    }

    private init(source: Source, carried: [MealItemModel]) {
        self.source = source
        self.carried = carried
        items = carried
        settled = Set(carried.map(\.foodKey))
    }

    var photo: UIImage? {
        guard case .photo(let image) = source else { return nil }
        return image
    }

    /// A photo that hasn't been sent yet.
    var isBeforeEstimate: Bool { !isAsked }

    /// Said since the last answer, so there is something new to ask.
    var hasNewNote: Bool {
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return note != askedNote.trimmingCharacters(in: .whitespacesAndNewlines) && (photo != nil || !note.isEmpty)
    }

    var guessCount: Int { items.filter { !checked.contains($0.foodKey) }.count }
    var open: MealItemModel? { openKey.flatMap { Tray.onPlate(items, $0) } }

    mutating func ask() {
        isAsked = true
    }

    /// An answer takes the place of the last one, but for what the user has put right since. A food they took
    /// off comes back only if their note names it.
    mutating func take(_ found: [MealItemModel], asked note: String) {
        askedNote = note
        let kept = items.filter { settled.contains($0.foodKey) }
        let keptNames = Set(kept.map(\.displayName.foodNameKey))
        let keptKeys = Set(kept.map(\.foodKey))
        let said = note.foodNameKey
        let new = found.filter { item in
            let name = item.displayName.foodNameKey
            guard !keptKeys.contains(item.foodKey), !keptNames.contains(name) else { return false }
            return !dropped.contains(name) || said.contains(name)
        }
        items = Tray.onceEach(kept + new)
        checked.formIntersection(kept.map(\.foodKey))
        if open == nil { close() }
    }

    mutating func open(_ item: MealItemModel, food: FoodModel?) {
        openKey = item.foodKey
        checked.insert(item.foodKey)
        edit = AmountEdit(item: item, food: food, usual: nil)
        typing = nil
    }

    mutating func close() {
        openKey = nil
        edit = nil
        typing = nil
    }

    /// At nothing it keeps the last amount: the bin takes a food off.
    mutating func change(_ change: (inout AmountEdit) -> Void) {
        guard var edit else { return }
        change(&edit)
        self.edit = edit
        guard edit.value > 0 else { return }
        items = Tray.put(edit.item, on: items)
        settled.insert(edit.key)
    }

    mutating func removeOpen() {
        guard let item = open else { return }
        drop(item)
        items = Tray.without(items, item.foodKey)
        close()
    }

    /// Foods it missed, which someone picked themselves.
    mutating func add(_ new: [MealItemModel]) {
        items = Tray.onceEach(items + new)
        settle(new)
    }

    /// Another food in its place.
    mutating func swap(_ old: MealItemModel, for new: MealItemModel) {
        if old.foodKey != new.foodKey { drop(old) }
        items = Tray.onceEach(items.map { $0.foodKey == old.foodKey ? new : $0 })
        settle([new])
        close()
    }

    private mutating func settle(_ items: [MealItemModel]) {
        let keys = items.map(\.foodKey)
        settled.formUnion(keys)
        checked.formUnion(keys)
    }

    private mutating func drop(_ item: MealItemModel) {
        dropped.insert(item.displayName.foodNameKey)
        settled.remove(item.foodKey)
        checked.remove(item.foodKey)
    }
}
