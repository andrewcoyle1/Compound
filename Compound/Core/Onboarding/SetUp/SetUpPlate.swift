//
//  SetUpPlate.swift
//  Compound
//
//  What there is to set up, as five plates on a bar. None is needed to log, and any order will do.
//

import Foundation

enum SetUpPlate: Int, CaseIterable, Identifiable {
    case you = 1, goal, gym, plan, food

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .you: return String(localized: "You")
        case .goal: return String(localized: "Goal")
        case .gym: return String(localized: "Gym")
        case .plan: return String(localized: "Plan")
        case .food: return String(localized: "Food")
        }
    }

    var question: String {
        switch self {
        case .you: return String(localized: "Five answers")
        case .goal: return String(localized: "Where to?")
        case .gym: return String(localized: "What can you load?")
        case .plan: return String(localized: "What next?")
        case .food: return String(localized: "How do you eat?")
        }
    }

    /// What it is good for.
    var reason: String {
        switch self {
        case .you: return String(localized: "Then the app knows what you burn in a day.")
        case .goal: return String(localized: "Down, up or level. It sets what to eat.")
        case .gym: return String(localized: "Then no weight is suggested that your gym lacks.")
        case .plan: return String(localized: "A plan picks the next workout for you.")
        case .food: return String(localized: "Protein stays. Carbs and fat are up to you.")
        }
    }

    var action: String {
        switch self {
        case .you: return String(localized: "Answer Five Questions")
        case .goal: return String(localized: "Set a Goal")
        case .gym: return String(localized: "Pick a Gym")
        case .plan: return String(localized: "Pick a Plan")
        case .food: return String(localized: "Pick How You Eat")
        }
    }

    /// For analytics.
    var eventName: String {
        switch self {
        case .you: return "you"
        case .goal: return "goal"
        case .gym: return "gym"
        case .plan: return "plan"
        case .food: return "food"
        }
    }

    /// What somebody who is only here to train sets up.
    static let forTraining: [SetUpPlate] = [.gym, .plan]

    /// Its height on the bar.
    var share: Double { 1 - Double(rawValue - 1) * 0.14 }
}

/// Which plates are on, read from what is saved: another phone shows the same.
struct SetUpProgress: Equatable {
    let done: Set<SetUpPlate>
    let offered: [SetUpPlate]

    init(done: Set<SetUpPlate>, offered: [SetUpPlate] = SetUpPlate.allCases) {
        self.done = done.intersection(offered)
        self.offered = offered
    }

    init(user: UserModel, hasGoal: Bool, hasPlan: Bool, hasPickedFood: Bool, isTrainingOnly: Bool = false) {
        var done = Set<SetUpPlate>()
        if user.hasBodyDetails { done.insert(.you) }
        if hasGoal { done.insert(.goal) }
        if user.submittedFavouriteGymProfileId != nil { done.insert(.gym) }
        if hasPlan { done.insert(.plan) }
        if hasPickedFood { done.insert(.food) }
        self.init(done: done, offered: isTrainingOnly ? SetUpPlate.forTraining : SetUpPlate.allCases)
    }

    var isLoaded: Bool { done.count == offered.count }
    var next: SetUpPlate? { offered.first { !done.contains($0) } }

    /// "3 of 5, set up when you like"
    var words: String {
        let left = offered.count - done.count
        if left > 0, left <= 2 { return left == 1 ? String(localized: "One plate to go") : String(localized: "Two plates to go") }
        return String(localized: "\(done.count) of \(offered.count), set up when you like")
    }

    var plates: [LoadedBar.Plate] {
        offered.enumerated().map { index, plate in
            let isDone = done.contains(plate)
            return LoadedBar.Plate(
                id: plate.id,
                share: plate.share,
                isMissed: !isDone,
                number: index + 1,
                spoken: isDone ? String(localized: "\(plate.name), done") : String(localized: "\(plate.name), not set up")
            )
        }
    }

    /// Food has nothing saved that tells a picked split from the one it started with.
    static func foodKey(_ userId: String) -> String { "set_up_food_\(userId)" }
    /// The days on which setting up was put off.
    static func laterKey(_ userId: String) -> String { "set_up_later_\(userId)" }
}
