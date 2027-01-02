//
//  SettingKey.swift
//  Compound
//
//  Every choice Settings offers, in one table: what it is called, what it does, where it is kept and what
//  we set it to. The settings screens, the search and the rings on the real screens all read it, so a new
//  setting is a case here and nothing else.
//
//  What isn't here is set on the screen it changes (`SettingPlace`), or decided by the app.
//

import Foundation

enum SettingGroup: String, CaseIterable, Identifiable {
    case yours, you, train, eat, people, app

    var id: String { rawValue }

    var title: String {
        switch self {
        case .yours: String(localized: "Yours")
        case .you: String(localized: "You")
        case .train: String(localized: "Train")
        case .eat: String(localized: "Eat")
        case .people: String(localized: "People")
        case .app: String(localized: "App")
        }
    }

    var symbol: String {
        switch self {
        case .yours: Symbol.favoriteOn
        case .you: Symbol.profile
        case .train: Symbol.equipment
        case .eat: Symbol.meal
        case .people: Symbol.friends
        case .app: Symbol.settings
        }
    }

    /// What the group's figure counts.
    var detail: String {
        switch self {
        case .yours: String(localized: "changed by you")
        case .you: String(localized: "units, and who you are")
        case .train: String(localized: "for training")
        case .eat: String(localized: "for food")
        case .people: String(localized: "taps you can get from friends")
        case .app where CoachAccess.isReleased: String(localized: "for sounds, reminders and the coach")
        case .app: String(localized: "for sounds and reminders")
        }
    }
}

enum SettingKey: String, CaseIterable, Identifiable {
    case weight, height, distance
    case rest, restSound, restTap, lockScreen, screenOn, goesUpFirst, changeAsIGo, setStartsWith
    case brandedFoods, openFoodFacts, weekDay, straightToTarget, missedDays, foodBreak, fasting, weighIn
    case likes, comments, mentions, followers, nudges, shares, challenges
    case sounds, vibration, streak, reminderHour, weeklyDigest, meals, coachOn, coachReads

    var id: String { rawValue }

    var group: SettingGroup {
        switch self {
        case .weight, .height, .distance: .you
        case .rest, .restSound, .restTap, .lockScreen, .screenOn, .goesUpFirst, .changeAsIGo, .setStartsWith: .train
        case .brandedFoods, .openFoodFacts, .weekDay, .straightToTarget, .missedDays, .foodBreak, .fasting, .weighIn: .eat
        case .likes, .comments, .mentions, .followers, .nudges, .shares, .challenges: .people
        case .sounds, .vibration, .streak, .reminderHour, .weeklyDigest, .meals, .coachOn, .coachReads: .app
        }
    }

    /// The page it sits on, with the settings beside it.
    var page: SettingPage {
        switch self {
        case .weight, .height, .distance: .units
        case .rest: .rest
        case .restSound, .restTap, .lockScreen, .screenOn: .restEnds
        case .goesUpFirst, .changeAsIGo, .setStartsWith: .nextWeight
        case .brandedFoods, .openFoodFacts: .foodSearch
        case .weekDay, .straightToTarget, .missedDays, .foodBreak, .fasting, .weighIn: .week
        case .likes, .comments, .mentions, .followers, .nudges, .shares, .challenges: .friends
        case .sounds, .vibration: .feedback
        case .streak, .reminderHour, .weeklyDigest, .meals: .reminders
        case .coachOn, .coachReads: .coach
        }
    }

    var title: String {
        switch self {
        case .weight: String(localized: "Weight in")
        case .height: String(localized: "Height in")
        case .distance: String(localized: "Distance in")
        case .rest: String(localized: "Rest between sets")
        case .restSound: String(localized: "Sound when rest ends")
        case .restTap: String(localized: "Tap when rest ends")
        case .lockScreen: String(localized: "On the Lock Screen")
        case .screenOn: String(localized: "Screen stays on")
        case .goesUpFirst: String(localized: "What goes up first")
        case .changeAsIGo: String(localized: "Change it as I go")
        case .setStartsWith: String(localized: "Start each set with")
        case .brandedFoods: String(localized: "Branded foods")
        case .openFoodFacts: String(localized: "Foods people added")
        case .weekDay: String(localized: "Your week starts on")
        case .straightToTarget: String(localized: "Straight to the target")
        case .missedDays: String(localized: "Ask about missed days")
        case .foodBreak: String(localized: "Ask about a break")
        case .fasting: String(localized: "Ask about fasting")
        case .weighIn: String(localized: "Ask for a weigh-in")
        case .likes: String(localized: "Cheers")
        case .comments: String(localized: "Comments")
        case .mentions: String(localized: "Mentions")
        case .followers: String(localized: "New followers")
        case .nudges: String(localized: "Nudges")
        case .shares: String(localized: "Shares")
        case .challenges: String(localized: "Challenges")
        case .sounds: String(localized: "Sounds")
        case .vibration: String(localized: "Vibration")
        case .streak: String(localized: "Streak reminder")
        case .reminderHour: String(localized: "Streak reminder, at")
        case .weeklyDigest: String(localized: "Sunday's summary")
        case .meals: String(localized: "Meal reminders")
        case .coachOn: String(localized: "The coach")
        case .coachReads: String(localized: "The coach can read your logs")
        }
    }

    /// What it does, in the words of someone it bothers.
    var detail: String {
        switch self {
        case .weight: String(localized: "bars, plates and you")
        case .height: String(localized: "and body measurements")
        case .distance: String(localized: "runs, rides and walks")
        case .rest: String(localized: "how long, by the kind of lift")
        case .restSound: String(localized: "a beep when it's time to lift")
        case .restTap: String(localized: "a buzz from the phone")
        case .lockScreen: String(localized: "your workout, without opening the app")
        case .screenOn: String(localized: "while you train")
        case .goesUpFirst: String(localized: "one more rep, or more weight")
        case .changeAsIGo: String(localized: "the next set follows the one you did")
        case .setStartsWith: String(localized: "the figures already filled in")
        case .brandedFoods: String(localized: "from shops, when you search")
        case .openFoodFacts: String(localized: "from Open Food Facts, by its users")
        case .weekDay: String(localized: "the day your week's story is ready")
        case .straightToTarget: String(localized: "skip the week's story")
        case .missedDays: String(localized: "days with little or no food logged")
        case .foodBreak: String(localized: "when you've stopped logging for a while")
        case .fasting: String(localized: "whether an empty day was on purpose")
        case .weighIn: String(localized: "once a week, for your target")
        case .likes: String(localized: "when a friend cheers a workout")
        case .comments: String(localized: "on your workouts")
        case .mentions: String(localized: "when someone writes your name")
        case .followers: String(localized: "and people asking to follow")
        case .nudges: String(localized: "a friend saying: time to train")
        case .shares: String(localized: "workouts friends send you")
        case .challenges: String(localized: "when you're asked into one or a group, or finish one")
        case .sounds: String(localized: "small bells when you log or finish something")
        case .vibration: String(localized: "every tap you feel, rest included")
        case .streak: String(localized: "only on a day this week's goal needs")
        case .reminderHour: String(localized: "the time of day it comes")
        case .weeklyDigest: String(localized: "your week, on Sunday evening")
        case .meals: String(localized: "at breakfast, lunch and dinner")
        case .coachOn: String(localized: "off means it isn't offered anywhere")
        case .coachReads: String(localized: "only when you ask it something")
        }
    }

    var symbol: String {
        switch self {
        case .weight: Symbol.scaleWeight
        case .height: Symbol.measurement
        case .distance: Symbol.cardio
        case .rest: Symbol.rest
        case .restSound: "speaker.wave.2"
        case .restTap: "iphone.radiowaves.left.and.right"
        case .lockScreen: "platter.filled.bottom.iphone"
        case .screenOn: "sun.max"
        case .goesUpFirst: Symbol.goHigher
        case .changeAsIGo: Symbol.smartProgression
        case .setStartsWith: Symbol.set
        case .brandedFoods: Symbol.barcode
        case .openFoodFacts: Symbol.food
        case .weekDay: Symbol.calendar
        case .straightToTarget: Symbol.goal
        case .missedDays: Symbol.question
        case .foodBreak: Symbol.pause
        case .fasting: Symbol.restDay
        case .weighIn: Symbol.scaleWeight
        case .likes: Symbol.cheer
        case .comments: Symbol.comment
        case .mentions: "at"
        case .followers: Symbol.addFriend
        case .nudges: Symbol.nudge
        case .shares: Symbol.sendPlan
        case .challenges: Symbol.challenge
        case .sounds: "music.note"
        case .vibration: "waveform"
        case .streak: Symbol.streak
        case .reminderHour: Symbol.duration
        case .weeklyDigest: Symbol.week
        case .meals: Symbol.meal
        case .coachOn: Symbol.coach
        case .coachReads: Symbol.shown
        }
    }

    /// Kept on this phone alone, so it can't have been changed on another one.
    var isKeptOnPhone: Bool { page == .feedback }

    /// Whether Settings shows it. One that isn't shown keeps what is stored.
    var isOffered: Bool { page != .coach || CoachAccess.isReleased }

    static var offered: [SettingKey] { allCases.filter(\.isOffered) }

    static func all(in group: SettingGroup) -> [SettingKey] { offered.filter { $0.group == group } }
}

/// A page of settings that belong together.
enum SettingPage: String, CaseIterable, Identifiable {
    case units, rest, restEnds, nextWeight, foodSearch, week, friends, feedback, reminders, coach

    var id: String { rawValue }

    var keys: [SettingKey] { SettingKey.allCases.filter { $0.page == self } }

    var title: String {
        switch self {
        case .units: String(localized: "Units")
        case .rest: String(localized: "Rest")
        case .restEnds: String(localized: "While You Train")
        case .nextWeight: String(localized: "Next Weight")
        case .foodSearch: String(localized: "Search Shows")
        case .week: String(localized: "Your Week")
        case .friends: String(localized: "From Friends")
        case .feedback: String(localized: "Sounds and Vibration")
        case .reminders: String(localized: "Reminders")
        case .coach: String(localized: "Coach")
        }
    }

    var symbol: String {
        switch self {
        case .units: Symbol.measurement
        case .rest: Symbol.rest
        case .restEnds: Symbol.workout
        case .nextWeight: Symbol.goHigher
        case .foodSearch: Symbol.search
        case .week: Symbol.week
        case .friends: Symbol.friends
        case .feedback: "speaker.wave.2"
        case .reminders: Symbol.notifications
        case .coach: Symbol.coach
        }
    }
}
