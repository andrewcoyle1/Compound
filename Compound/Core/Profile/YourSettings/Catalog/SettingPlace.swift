//
//  SettingPlace.swift
//  Compound
//
//  What Settings opens that isn't one of our settings: your account, and the screens with their own choices.
//

import Foundation

enum SettingPlace: String, CaseIterable, Identifiable {
    case profile, username, whoSees, invite
    case gyms, workoutLook, restMore
    case foodLook, plan, goal, burn, foodOff
    case whatsNew, progress, connections, siri, coach
    case science, help, rate, legal, about, subscription
    case startOver, keepAccount, permission, takeOut, signOut, delete

    var id: String { rawValue }

    /// Whether the app has it at all, for anyone.
    var isInApp: Bool { self != .coach || CoachAccess.isReleased }

    var group: SettingGroup {
        switch self {
        case .profile, .username, .keepAccount, .permission, .takeOut, .signOut, .delete, .subscription: .you
        case .gyms, .workoutLook, .restMore: .train
        case .foodLook, .plan, .goal, .burn, .foodOff: .eat
        case .whoSees, .invite: .people
        case .whatsNew, .progress, .connections, .siri, .coach, .science, .help, .rate, .legal, .about, .startOver: .app
        }
    }

    var title: String {
        switch self {
        case .profile: String(localized: "Name and photo")
        case .username: String(localized: "Username")
        case .whoSees: String(localized: "Who sees what")
        case .invite: String(localized: "Invite a friend")
        case .gyms: String(localized: "Gyms")
        case .workoutLook: String(localized: "The workout screen")
        case .restMore: String(localized: "More on rest")
        case .foodLook: String(localized: "How your food looks")
        case .plan: String(localized: "Your plan")
        case .goal: String(localized: "Weight goal")
        case .burn: String(localized: "What you burn")
        case .foodOff: String(localized: "Food and weight")
        case .whatsNew: String(localized: "What's New")
        case .progress: String(localized: "What Progress shows")
        case .connections: String(localized: "Connections")
        case .siri: String(localized: "Siri")
        case .coach: String(localized: "Your chats")
        case .science: String(localized: "Methods and sources")
        case .help: String(localized: "Write to us")
        case .rate: String(localized: "Rate Compound")
        case .legal: String(localized: "Terms and privacy")
        case .about: String(localized: "About")
        case .subscription: String(localized: "Subscription")
        case .startOver: String(localized: "Put it all back")
        case .keepAccount: String(localized: "Keep what you logged")
        case .permission: String(localized: "Your permission")
        case .takeOut: String(localized: "Take my data out")
        case .signOut: String(localized: "Sign out")
        case .delete: String(localized: "Delete account")
        }
    }

    var detail: String {
        switch self {
        case .profile: String(localized: "and your birthday, height and more")
        case .username: String(localized: "how friends find you")
        case .whoSees: String(localized: "anyone, or only people you accept")
        case .invite: String(localized: "send a link")
        case .gyms: String(localized: "bars, plates and machines")
        case .workoutLook: String(localized: "last time, warm-ups, supersets, effort")
        case .restMore: String(localized: "warm-ups, sides, between exercises")
        case .foodLook: String(localized: "pictures, times, calories by each food")
        case .plan: String(localized: "calories, protein, carbs and fat")
        case .goal: String(localized: "lose, hold or gain")
        case .burn: String(localized: "how we work it out")
        case .foodOff: String(localized: "on or off, if you only train")
        case .whatsNew: String(localized: "in this version, and before it")
        case .progress: String(localized: "which sections, in what order")
        case .connections: String(localized: "Apple Health and Strava")
        case .siri: String(localized: "what you can say")
        case .coach: String(localized: "with the coach")
        case .science: String(localized: "behind every figure")
        case .help: String(localized: "a person reads it")
        case .rate: String(localized: "in the App Store")
        case .legal: String(localized: "what we agree to")
        case .about: String(localized: "version and thanks")
        case .subscription: String(localized: "your plan and renewal")
        case .startOver: String(localized: "only settings, nothing you logged")
        case .keepAccount: String(localized: "only this device can open it")
        case .permission: String(localized: "your health data, and statistics")
        case .takeOut: String(localized: "files a spreadsheet can open")
        case .signOut: String(localized: "your account is kept")
        case .delete: String(localized: "and everything in it")
        }
    }

    var symbol: String {
        switch self {
        case .profile: Symbol.profile
        case .username: "at"
        case .whoSees: Symbol.shown
        case .invite: Symbol.addFriend
        case .gyms: Symbol.gym
        case .workoutLook: Symbol.workout
        case .restMore: Symbol.rest
        case .foodLook: Symbol.food
        case .plan: Symbol.meal
        case .goal: Symbol.goal
        case .burn: Symbol.expenditure
        case .foodOff: Symbol.scaleWeight
        case .whatsNew: Symbol.whatsNew
        case .progress: Symbol.analytics
        case .connections: "app.connected.to.app.below.fill"
        case .siri: "siri"
        case .coach: Symbol.history
        case .science: Symbol.knowledgeBase
        case .help: "envelope"
        case .rate: Symbol.favorite
        case .legal: Symbol.legal
        case .about: Symbol.info
        case .subscription: "tag"
        case .startOver: Symbol.undo
        case .keepAccount: Symbol.locked
        case .permission: "hand.raised"
        case .takeOut: Symbol.spreadsheet
        case .signOut: "rectangle.portrait.and.arrow.right"
        case .delete: Symbol.delete
        }
    }
}
