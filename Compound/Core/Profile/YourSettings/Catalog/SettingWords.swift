//
//  SettingWords.swift
//  Compound
//
//  What people say when they mean a setting. Never shown: only searched. The Spanish ones are Spanish
//  people's words, not translations of these.
//

import Foundation

extension SettingKey {
    /// Separated by commas.
    var words: String {
        switch group {
        case .you, .yours: unitWords
        case .train: trainWords
        case .eat: eatWords
        case .people: peopleWords
        case .app: appWords
        }
    }

    private var unitWords: String {
        switch self {
        case .height: String(localized: "units, cm, centimetres, metres, feet, foot, ft, inch, tall, imperial, metric, waist", comment: "Search words for Height in, separated by commas.")
        case .distance: String(localized: "units, km, kilometres, mile, mi, run, running, imperial, metric, far, pace", comment: "Search words for Distance in, separated by commas.")
        default: String(localized: "units, kg, kilos, kgs, lb, lbs, pound, imperial, metric, american, convert, wrong number, stone, bodyweight", comment: "Search words for Weight in, separated by commas.")
        }
    }

    private var trainWords: String {
        switch self {
        case .restSound: String(localized: "beep, noise, loud, noisy, quiet, silent, mute, music, ring, volume, hear, headphones, alarm, timer", comment: "Search words for Sound when rest ends, separated by commas.")
        case .restTap: String(localized: "vibrate, vibration, buzz, buzzing, haptic, shake, pocket, timer", comment: "Search words for Tap when rest ends, separated by commas.")
        case .lockScreen: String(localized: "locked, live activity, dynamic island, widget, top of the screen, pocket", comment: "Search words for On the Lock Screen, separated by commas.")
        case .screenOn: String(localized: "sleep, sleeping, awake, turns off, goes black, dim, dark, battery, keeps locking, auto-lock", comment: "Search words for Screen stays on, separated by commas.")
        case .goesUpFirst: String(localized: "progress, progression, overload, heavier, increase, add weight, add reps, harder, suggestion, next time", comment: "Search words for What goes up first, separated by commas.")
        case .changeAsIGo: String(localized: "adjust, adapt, during, automatic, keeps changing, changes my weight, next set, autoregulate", comment: "Search words for Change it as I go, separated by commas.")
        case .setStartsWith: String(localized: "prefill, filled in, already there, last workout, previous, blank, default, target, aim, numbers", comment: "Search words for Start each set with, separated by commas.")
        default: String(localized: "timer, countdown, pause, wait, longer, shorter, minutes, seconds, break, recover, too long, too short", comment: "Search words for Rest between sets, separated by commas.")
        }
    }

    private var eatWords: String {
        switch self {
        case .brandedFoods: String(localized: "brand, brands, supermarket, shop, products, packaged, search results, too many", comment: "Search words for Branded foods, separated by commas.")
        case .openFoodFacts: String(localized: "database, wrong calories, user, community, crowd, search results, barcode, duplicates", comment: "Search words for Foods people added, separated by commas.")
        case .straightToTarget: String(localized: "skip, faster, quick, short, check-in, story, slides", comment: "Search words for Straight to the target, separated by commas.")
        case .missedDays: String(localized: "forgot, incomplete, partial, half, unlogged, check-in, questions, asking", comment: "Search words for Ask about missed days, separated by commas.")
        case .foodBreak: String(localized: "holiday, vacation, pause, away, ill, sick, check-in, questions, asking", comment: "Search words for Ask about a break, separated by commas.")
        case .fasting: String(localized: "fast, empty, nothing, zero, ramadan, intermittent, check-in, questions, asking", comment: "Search words for Ask about fasting, separated by commas.")
        case .weighIn: String(localized: "weigh, scale, scales, weight question, check-in, asking", comment: "Search words for Ask for a weigh-in, separated by commas.")
        default: String(localized: "weekly, check-in, monday, sunday, review, new target, calories change, day of the week, first day", comment: "Search words for Your week starts on, separated by commas.")
        }
    }

    private var peopleWords: String {
        switch self {
        case .comments: String(localized: "reply, replies, talk, message, notification, alert", comment: "Search words for Comments, separated by commas.")
        case .mentions: String(localized: "tag, tagged, name, notification, alert", comment: "Search words for Mentions, separated by commas.")
        case .followers: String(localized: "follow, request, stranger, people, notification, alert", comment: "Search words for New followers, separated by commas.")
        case .nudges: String(localized: "poke, wave, nag, pestering, friends, notification, alert", comment: "Search words for Nudges, separated by commas.")
        case .shares: String(localized: "send, sent, plan, workout, friends, notification, alert", comment: "Search words for Shares, separated by commas.")
        case .challenges: String(localized: "compete, competition, win, race, notification, alert", comment: "Search words for Challenges, separated by commas.")
        default: String(localized: "like, likes, heart, kudos, thumbs up, friends, notification, alert", comment: "Search words for Cheers, separated by commas.")
        }
    }

    private var appWords: String {
        switch self {
        case .sounds: String(localized: "bell, bells, chime, ding, jingle, sound effects, celebration, annoying, mute, quiet, loud", comment: "Search words for Sounds, separated by commas.")
        case .vibration: String(localized: "vibrate, haptic, haptics, buzz, buzzing, shake, tap, taps, feel", comment: "Search words for Vibration, separated by commas.")
        case .streak: String(localized: "remind, reminder, nag, notification, alert, week in a row, evening, texting, bothering", comment: "Search words for Streak reminder, separated by commas.")
        case .reminderHour: String(localized: "time, hour, late, early, evening, morning, notification", comment: "Search words for Streak reminder at, separated by commas.")
        case .weeklyDigest: String(localized: "summary, weekly, report, digest, recap, notification, alert", comment: "Search words for Sunday's summary, separated by commas.")
        case .meals: String(localized: "breakfast, lunch, dinner, eat, forget, remind, reminder, notification, alert", comment: "Search words for Meal reminders, separated by commas.")
        case .coachReads: String(localized: "ai, privacy, data, permission, consent, allow, access, spying", comment: "Search words for The coach can read your logs, separated by commas.")
        default: String(localized: "ai, robot, chat, assistant, bot, sparkles, hide, remove", comment: "Search words for The coach, separated by commas.")
        }
    }
}

extension SettingPlace {
    /// Separated by commas.
    var words: String {
        switch group {
        case .you, .yours, .people: accountWords
        case .train, .eat: screenWords
        case .app: appWords
        }
    }

    private var accountWords: String {
        switch self {
        case .username: String(localized: "handle, nickname, rename, find me", comment: "Search words for Username, separated by commas.")
        case .whoSees: String(localized: "private, privacy, public, hide, hidden, strangers, sees me, see me, profile, secret, block, blocked", comment: "Search words for Who sees what, separated by commas.")
        case .invite: String(localized: "share, link, add, buddy, partner, code", comment: "Search words for Invite a friend, separated by commas.")
        case .subscription: String(localized: "pay, cancel, billing, premium, price, refund", comment: "Search words for Subscription, separated by commas.")
        case .keepAccount: String(localized: "save, sign in, sign up, account, backup, new phone, lose", comment: "Search words for Keep what you logged, separated by commas.")
        case .permission: String(localized: "consent, agree, privacy, analytics, statistics, tracking, gdpr, withdraw, health data", comment: "Search words for Your permission, separated by commas.")
        case .takeOut: String(localized: "export, download, csv, excel, spreadsheet, numbers, backup, copy, my data, gdpr", comment: "Search words for Take my data out, separated by commas.")
        case .signOut: String(localized: "log out, logout, leave, switch account", comment: "Search words for Sign out, separated by commas.")
        case .delete: String(localized: "remove, erase, close, cancel, gdpr, my data, wipe", comment: "Search words for Delete account, separated by commas.")
        default: String(localized: "picture, avatar, age, birthday, sex, gender, tall, bio, about me, details", comment: "Search words for Name and photo, separated by commas.")
        }
    }

    private var screenWords: String {
        switch self {
        case .gyms: String(localized: "equipment, home, bar, barbell, plate, dumbbell, machine, kit, cable, bench, rack", comment: "Search words for Gyms, separated by commas.")
        case .restMore: String(localized: "timer, warm-up, left, right, sides, scaling, mini-sets, no rest, off", comment: "Search words for More on rest, separated by commas.")
        case .foodLook: String(localized: "photo, clock, colors, tiles, banner, diary, show, hide, size", comment: "Search words for How your food looks, separated by commas.")
        case .plan: String(localized: "macros, target, diet, keto, budget, limit", comment: "Search words for Your plan, separated by commas.")
        case .goal: String(localized: "cut, bulk, maintain, diet, slim, muscle, target", comment: "Search words for Weight goal, separated by commas.")
        case .foodOff: String(localized: "only training, only train, just training, hide food, hide weight, turn off, no calories, no weigh-in", comment: "Search words for Food and weight, separated by commas.")
        case .burn: String(localized: "tdee, bmr, metabolism, expenditure, steps, activity, calories out, formula", comment: "Search words for What you burn, separated by commas.")
        default: String(localized: "rpe, effort, previous, reference, warm-up, superset, scroll, clock, drop set, failure, bodyweight, tracker", comment: "Search words for The workout screen, separated by commas.")
        }
    }

    private var appWords: String {
        switch self {
        case .whatsNew: String(localized: "changes, news, update, updates, version, release, features", comment: "Search words for What's New, separated by commas.")
        case .connections: String(localized: "health, healthkit, strava, watch, apple watch, sync, integration, steps, sleep, night, garmin, import, link", comment: "Search words for Connections, separated by commas.")
        case .siri: String(localized: "voice, hey, shortcut, shortcuts, speak, talk", comment: "Search words for Siri, separated by commas.")
        case .coach: String(localized: "ai, history, conversation, questions", comment: "Search words for Your chats, separated by commas.")
        case .science: String(localized: "study, studies, research, formula, proof, how, calculated, evidence", comment: "Search words for Methods and sources, separated by commas.")
        case .help: String(localized: "support, contact, email, bug, broken, crash, problem, wrong, feedback, idea, complain", comment: "Search words for Write to us, separated by commas.")
        case .rate: String(localized: "stars, review, app store", comment: "Search words for Rate Compound, separated by commas.")
        case .legal: String(localized: "policy, gdpr, conditions, rights, data", comment: "Search words for Terms and privacy, separated by commas.")
        case .about: String(localized: "version, build, update, licence, license, credits", comment: "Search words for About, separated by commas.")
        case .startOver: String(localized: "reset, default, defaults, undo, original, restore, start over", comment: "Search words for Put it all back, separated by commas.")
        default: String(localized: "charts, graphs, dashboard, sections, reorder, hide, analytics, metrics, weight, scale", comment: "Search words for What Progress shows, separated by commas.")
        }
    }
}
