//
//  Symbols.swift
//  Compound
//

import SwiftUI

/// SF Symbol names. **One concept, one symbol. One symbol, one concept.** Write
/// `Image(systemName: Symbol.workout)` / `Label("…", systemImage: Symbol.workout)`, never a literal.
/// A fill variant (`Symbol.x + ".fill"`) is the same concept in a selected or emphasised state.
///
/// UI chrome the system owns stays out: `role: .close`, the disclosure chevron, the search tab.
///
/// Chosen from a sweep of every `systemImage:`/`systemName:` literal (2026-09-27). The audit's
/// collisions, and how each was resolved:
///
/// | Symbol | Meant | Now |
/// |---|---|---|
/// | `scalemass` | scale weight, volume, equipment, weight unit | `scaleWeight` only. Volume is `square.stack.3d.up`, equipment `dumbbell`, lifted weight `gauge.with.dots.needle.67percent` |
/// | `dumbbell` / `.fill` | workout, exercise, equipment, workout settings, training tab | `equipment` only. Workout is `figure.strengthtraining.traditional`, exercise `figure.strengthtraining.functional` |
/// | `figure.strengthtraining.traditional` | workout, exercise, assessment | `workout` only |
/// | `figure.run` | cardio, "no activity", add-action | `cardio` only |
/// | `map` | nutrition strategy, roadmap | `roadmap`. Strategy is `arrow.triangle.branch` |
/// | `book` / `book.closed` | legal, tutorials, knowledge base, recipes, food library | `recipe` (`book.closed`) only. Library is `books.vertical`, legal `doc.text`, tutorials `graduationcap`, knowledge base `lightbulb` |
/// | `list.bullet` | workout history, exercises, new exercise, nutrition overview | retired. History is `clock.arrow.circlepath`, nutrition `leaf` |
/// | `flame` / `.fill` | calories, expenditure, streak | `calories` only. Expenditure is `bolt.heart`, streak `calendar.badge.checkmark` |
/// | `target` | goal, warmup | `goal` only. Warmup is `thermometer.sun` |
/// | `calendar` | mesocycle schedule, date picker, weekly count | `calendar` (a date or schedule). Mesocycle is `list.bullet.clipboard` |
/// | `clock` / `timer` | duration, rest timer, meal times | `duration` and `rest` respectively |
enum Symbol {
    // Training
    static let workout = "figure.strengthtraining.traditional"
    static let exercise = "figure.strengthtraining.functional"
    static let set = "list.number"
    static let reps = "number"
    static let weight = "gauge.with.dots.needle.67percent"
    static let volume = "square.stack.3d.up"
    static let equipment = "dumbbell"
    static let gym = "building.2"
    static let duration = "clock"
    static let rest = "timer"
    static let restDay = "bed.double"
    static let warmup = "thermometer.sun"
    static let superset = "link"
    /// A drop or mini-set: a row that is part of the set above it.
    static let subSet = "arrow.turn.down.right"
    /// Logging each side of a one-limb exercise as its own row.
    static let splitSides = "rectangle.split.2x1"
    static let personalRecord = "trophy.fill"
    static let mesocycle = "list.bullet.clipboard"
    /// A macrocycle: mesocycles run one after another.
    static let macrocycle = "square.3.layers.3d"
    static let importFile = "square.and.arrow.down"
    static let history = "clock.arrow.circlepath"
    static let library = "books.vertical"
    static let template = "rectangle.stack"
    static let cardio = "figure.run"
    static let swim = "figure.pool.swim"
    static let ride = "figure.outdoor.cycle"
    /// A training plan for a race, and the race in it.
    static let racePlan = "point.topleft.down.to.point.bottomright.curvepath"
    static let race = "flag.pattern.checkered"
    /// The biggest week of a plan.
    static let peak = "mountain.2"
    /// Something a physiotherapist or a doctor should look at.
    static let getChecked = "stethoscope"
    static let muscleGroup = "figure.arms.open"
    static let note = "note.text"
    static let addNote = "note.text.badge.plus"
    /// The user's own note on an exercise, kept from session to session.
    static let pinnedNote = "pin.fill"
    /// Putting an exercise off until the end of the workout, or bringing it up next.
    static let doLater = "arrow.down.to.line"
    static let doNext = "arrow.up.to.line"
    /// A step along the strip, layout-direction aware.
    static let moveEarlier = "arrow.backward"
    static let moveLater = "arrow.forward"
    /// Less of the same workout, as in an easy round.
    static let lighter = "leaf"
    static let swap = "arrow.left.arrow.right"
    static let smartProgression = "wand.and.stars"

    // Nutrition
    static let nutrition = "leaf"
    static let meal = "fork.knife"
    static let food = "basket"
    static let recipe = "book.closed"
    /// The pot a recipe was cooked in.
    static let pot = "frying.pan"
    static let calories = "flame"
    static let protein = "bolt"
    static let carbs = "carrot"
    static let fat = "drop"
    static let expenditure = "bolt.heart"
    static let strategy = "arrow.triangle.branch"
    static let barcode = "barcode.viewfinder"
    static let camera = "camera"
    static let photo = "photo"

    // Body and progress
    static let steps = "figure.walk"
    static let scaleWeight = "scalemass"
    static let bodyFat = "percent"
    static let measurement = "ruler"
    static let goal = "target"
    static let hold = "equal"
    static let goLower = "arrow.down.right"
    static let goHigher = "arrow.up.right"
    /// A change bigger than its give or take.
    static let rose = "arrow.up"
    static let fell = "arrow.down"
    /// A figure that is on the Progress tab.
    static let onTab = "pin.fill"
    static let streak = "calendar.badge.checkmark"
    static let habits = "repeat"
    /// A spare week, held or used.
    static let spareWeek = "shield"
    /// The moments a workout can follow.
    static let morning = "sunrise"
    static let work = "briefcase"
    static let school = "backpack"
    static let analytics = "chart.xyaxis.line"
    static let calendar = "calendar"
    /// The week's story, on Today.
    static let week = "rectangle.stack.fill"
    static let health = "heart"

    // App and profile
    static let settings = "gearshape"
    static let whatsNew = "gift"
    /// The Home Screen widget.
    static let widget = "square.grid.2x2"
    static let notifications = "bell"
    static let profile = "person.crop.circle"
    static let friends = "person.2"
    static let addFriend = "person.badge.plus"
    static let unfollow = "person.badge.minus"
    static let cheer = "heart"
    static let cheerOn = "heart.fill"
    static let reply = "arrowshape.turn.up.left"
    static let sendUp = "arrow.up"
    static let nudge = "hand.wave"
    /// On a break, and back from it.
    static let away = "moon"
    static let backFromBreak = "sun.max"
    static let quiet = "bell.slash"
    static let comment = "bubble"
    static let copy = "square.on.square"
    static let locked = "lock"
    static let report = "exclamationmark.bubble"
    static let block = "hand.raised"
    static let unblock = "hand.raised.slash"
    static let sendPlan = "paperplane"
    static let inviteCode = "ticket"
    static let challenge = "flag.checkered"
    /// Somebody asked who hasn't answered.
    static let waiting = "hourglass"
    static let roadmap = "map"
    static let knowledgeBase = "lightbulb"
    static let tutorials = "graduationcap"
    /// The AI coach, and every "Ask Coach" way into it.
    static let coach = "sparkles"
    static let send = "arrow.up"
    /// Stops the coach's answer. It takes Send's place.
    static let stop = "stop.fill"
    /// A question for the coach, waiting.
    static let question = "bubble"
    /// Put away until tomorrow, or later.
    static let keep = "moon"
    static let sleep = "moon"
    static let call = "phone"
    static let regenerate = "arrow.clockwise"
    static let helpful = "hand.thumbsup"
    static let notHelpful = "hand.thumbsdown"
    static let jumpToLatest = "arrow.down"
    static let legal = "doc.text"

    // Actions
    static let add = "plus"
    /// Starting a workout now, as opposed to building one.
    static let start = "play"
    /// Starting an empty workout, with nothing planned.
    static let quickStart = "bolt.fill"
    static let edit = "pencil"
    static let color = "paintpalette"
    static let delete = "trash"
    static let duplicate = "plus.square.on.square"
    static let close = "xmark"
    static let share = "square.and.arrow.up"
    /// Opening something in another app or the browser, such as a workout's Strava activity.
    static let openExternally = "arrow.up.forward.app"
    /// Watching a demonstration video, such as the one a plan links for an exercise.
    static let video = "play.rectangle"
    static let search = "magnifyingglass"
    static let filter = "line.3.horizontal.decrease"
    static let more = "ellipsis"
    static let favorite = "star"
    static let favoriteOn = "star.fill"
    /// Skipping a planned workout so the next one moves up.
    static let skip = "forward.end"
    /// A menu that picks one of several, such as which microcycle of a mesocycle to show.
    static let choose = "chevron.up.chevron.down"
    static let repeatMacrocycle = "arrow.counterclockwise"
    /// Some of it was eaten.
    static let part = "chart.pie"
    /// Out of one meal and into another.
    static let move = "arrow.turn.up.right"
    static let logAgain = "arrow.counterclockwise"
    /// The set keypad's key to the row's next field.
    static let nextField = "arrow.right"
    /// Puts the set keypad away without logging.
    static let hideKeyboard = "keyboard.chevron.compact.down"
    static let decrease = "minus"
    /// Going back from the keypad to the ruler.
    static let ruler = "lines.measurement.horizontal"
    /// The set keypad's delete key.
    static let deleteBackward = "delete.left"
    /// The tracker's way out: the workout carries on in the Live Activity.
    static let minimize = "chevron.down"
    static let pause = "pause"
    /// Ending a workout.
    static let finish = "flag"
    static let undo = "arrow.uturn.backward"
    /// Typing a figure rather than turning or timing it.
    static let keypad = "keyboard"
    /// A set to failure.
    static let toFailure = "infinity"
    /// A drop set: the weight comes down.
    static let dropSet = "arrow.down.right"
    /// Mini-sets, with a few breaths between.
    static let miniSets = "repeat"
    static let back = "chevron.left"
    static let forward = "chevron.right"
    /// A figure put out of sight, and back in it.
    static let hidden = "eye.slash"
    static let shown = "eye"
    /// A machine with only numbers on it.
    static let levels = "textformat.123"
    /// Hearing less from someone.
    static let mute = "speaker.slash"
    /// A file a spreadsheet can open.
    static let spreadsheet = "tablecells"

    // Status
    static let info = "info.circle"
    static let success = "checkmark.circle.fill"
    /// The plain tick: a menu's chosen item, and Finish in a menu.
    static let selected = "checkmark"
    static let warning = "exclamationmark.triangle"
    /// The plate calculator: the bar and plates for a weight.
    static let plateCalculator = "slider.horizontal.3"
    static let error = "exclamationmark.circle"
    /// Not done, or left out: an empty circle where a check would go.
    static let notDone = "circle"
    /// Saved on this iPhone, and waiting for a connection.
    static let offline = "wifi.slash"
}
