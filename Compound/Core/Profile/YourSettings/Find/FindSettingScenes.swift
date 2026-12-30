//
//  FindSettingScenes.swift
//  Compound
//
//  Small copies of the screens people know, with a ring around each thing that can be changed. Somebody
//  who can't name a setting can still point at it.
//

import SwiftUI

enum FindScene: String, CaseIterable, Identifiable {
    case workout, food, alerts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .workout: String(localized: "Workout")
        case .food: String(localized: "Food")
        case .alerts: String(localized: "Alerts")
        }
    }
}

/// When it bothers somebody, for a person with no word for it at all.
enum FindMoment: String, CaseIterable, Identifiable {
    case training, food, pocket, number, people, anything

    var id: String { rawValue }

    var title: String {
        switch self {
        case .training: String(localized: "While I train")
        case .food: String(localized: "When I log food")
        case .pocket: String(localized: "Phone in my pocket")
        case .number: String(localized: "When I see a number")
        case .people: String(localized: "When other people are around")
        case .anything: String(localized: "I can't say")
        }
    }

    var detail: String {
        switch self {
        case .training: String(localized: "beeps, rest, weights")
        case .food: String(localized: "search, questions, how it looks")
        case .pocket: String(localized: "buzzes and alerts")
        case .number: String(localized: "units and targets")
        case .people: String(localized: "who sees what, cheers, sound")
        case .anything: String(localized: "see all of them")
        }
    }

    var symbol: String {
        switch self {
        case .training: Symbol.workout
        case .food: Symbol.food
        case .pocket: "iphone"
        case .number: Symbol.reps
        case .people: Symbol.friends
        case .anything: "questionmark.circle"
        }
    }

    var finds: [SettingFind] {
        switch self {
        case .training:
            [SettingKey.rest, .restSound, .restTap, .screenOn, .goesUpFirst, .changeAsIGo, .setStartsWith].map(SettingFind.setting) + [.place(.workoutLook)]
        case .food:
            [.place(.foodLook)] + SettingKey.all(in: .eat).map(SettingFind.setting)
        case .pocket:
            [SettingKey.restTap, .restSound, .lockScreen, .streak, .reminderHour, .meals, .daysAway, .weeklyDigest].map(SettingFind.setting)
        case .number:
            [SettingKey.weight, .height, .distance, .setStartsWith, .goesUpFirst].map(SettingFind.setting) + [.place(.plan), .place(.goal), .place(.burn)]
        case .people:
            [.place(.whoSees)] + ([.restSound] + SettingKey.all(in: .people)).map(SettingFind.setting)
        case .anything:
            SettingKey.allCases.map(SettingFind.setting)
        }
    }
}

/// A thing on a small screen that opens its setting.
private struct Spot<Content: View>: View {
    let find: SettingFind
    @Binding var picked: SettingFind?
    @ViewBuilder let content: Content

    private var isPicked: Bool { picked == find }

    var body: some View {
        Button { picked = find } label: {
            content
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.leading)
                .foregroundStyle(isPicked ? Color.onAccent : .inkPrimary)
                .padding(Spacing.m)
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.action)
                .background(isPicked ? Color.accentColor : .clear, in: shape)
                .overlay { shape.stroke(isPicked ? Color.accentColor : .doneMark, lineWidth: PlateMetrics.ring) }
                .contentShape(shape)
        }
        .buttonStyle(.platePress)
        .accessibilityHint(Text(verbatim: find.title))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Radius.l, style: .continuous) }
}

struct FindSceneView: View {
    let scene: FindScene
    let unit: String
    @Binding var picked: SettingFind?

    /// What the small screens show. Samples, not anybody's logs.
    private enum Sample {
        static let weight = 60
        static let reps = 10
        static let restSeconds = 106
        static let foodGrams = 80.0
    }

    var body: some View {
        VStack(spacing: Spacing.s) {
            switch scene {
            case .workout: workout
            case .food: food
            case .alerts: alerts
            }
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
    }

    @ViewBuilder private var workout: some View {
        HStack(spacing: Spacing.s) {
            Spot(find: .setting(.weight), picked: $picked) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(Sample.weight, format: .number).plateFont(.figureLarge)
                    Text(verbatim: unit).plateFont(.plateTitle)
                }
            }
            Spot(find: .setting(.goesUpFirst), picked: $picked) {
                Text(verbatim: "× \(Sample.reps)").plateFont(.figureLarge)
            }
        }
        HStack(spacing: Spacing.s) {
            Spot(find: .setting(.rest), picked: $picked) {
                Label { Text(verbatim: SettingKey.restText(Sample.restSeconds)) } icon: { Image(systemName: Symbol.rest) }.plateFont(.title)
            }
            Spot(find: .setting(.restSound), picked: $picked) {
                Label("beep", systemImage: SettingKey.restSound.symbol).plateFont(.plateTitle)
            }
        }
        HStack(spacing: Spacing.s) {
            Spot(find: .setting(.setStartsWith), picked: $picked) {
                Label("Last time", systemImage: Symbol.history).plateFont(.detailStrong)
            }
            Spot(find: .setting(.screenOn), picked: $picked) {
                Label("Screen", systemImage: SettingKey.screenOn.symbol).plateFont(.detailStrong)
            }
        }
    }

    @ViewBuilder private var food: some View {
        Spot(find: .place(.foodLook), picked: $picked) {
            HStack {
                Label("Oats", systemImage: Symbol.food).plateFont(.plateTitle)
                Spacer()
                Text(verbatim: Format.grams(Sample.foodGrams)).plateFont(.detail)
            }
        }
        HStack(spacing: Spacing.s) {
            Spot(find: .setting(.brandedFoods), picked: $picked) {
                Label("From a shop", systemImage: Symbol.barcode).plateFont(.detailStrong)
            }
            Spot(find: .setting(.openFoodFacts), picked: $picked) {
                Label("Added by someone", systemImage: Symbol.friends).plateFont(.detailStrong)
            }
        }
        Spot(find: .setting(.weekDay), picked: $picked) {
            Label("Your week is ready", systemImage: Symbol.week).plateFont(.detailStrong)
        }
        Spot(find: .setting(.missedDays), picked: $picked) {
            Label("Did you log everything on Tuesday?", systemImage: Symbol.question).plateFont(.detailStrong)
        }
    }

    @ViewBuilder private var alerts: some View {
        alert(.streak, String(localized: "Your streak ends tonight"))
        alert(.lockScreen, String(localized: "Rest is over"))
        alert(.likes, String(localized: "Mia cheered your squat"))
        alert(.meals, String(localized: "Time to log lunch"))
        alert(.daysAway, String(localized: "It's been three days"))
    }

    private func alert(_ key: SettingKey, _ title: String) -> some View {
        Spot(find: .setting(key), picked: $picked) {
            HStack(spacing: Spacing.m) {
                Image(systemName: key.symbol).plateFont(.plateTitle).frame(width: ControlSize.icon)
                Text(verbatim: title).plateFont(.detailStrong)
                Spacer(minLength: 0)
            }
        }
    }
}
