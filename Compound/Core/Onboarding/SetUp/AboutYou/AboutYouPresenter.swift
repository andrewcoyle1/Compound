//
//  AboutYouPresenter.swift
//  Compound
//

import SwiftUI

/// Five answers, one at a time, and what they come to: what this person burns in a day.
@Observable
@MainActor
final class AboutYouPresenter {
    private let interactor: AboutYouInteractor
    private let router: AboutYouRouter
    private let calendar: Calendar
    private let now: Date

    enum Question: Int, CaseIterable, Identifiable {
        case sex, born, height, weight, day
        var id: Self { self }
    }

    enum Stage: Equatable {
        case asking(Question)
        /// Everything is answered, and the notice comes before the number.
        case notice
        case number
    }

    /// Whether Apple Health had an answer to the question on the screen.
    enum Fill: Equatable {
        case idle, loading, notFound
    }

    private(set) var stage: Stage = .asking(.sex)
    private(set) var answered: Set<Question> = []
    private(set) var isSaving = false
    private(set) var fill: Fill = .idle

    private(set) var sex: Gender?
    private(set) var day: ActivityLevel?
    /// The rulers' values, in the person's own units.
    var year: Double { didSet { if year != oldValue { bornOn = nil }; given.insert(.born) } }
    var height: Double { didSet { given.insert(.height) } }
    var weight: Double { didSet { given.insert(.weight) } }
    /// The rulers moved, typed or filled in here. Where one starts is nobody's answer.
    private var given: Set<Question> = []
    /// The number on the keypad, while it has the ruler's place.
    private(set) var typing: KeypadEntry?
    private(set) var lengthUnit: LengthUnitPreference
    private(set) var weightUnit: WeightUnitPreference
    /// The whole date, where it is known: from Apple Health, or saved before.
    private var bornOn: Date?

    let notice: HealthNoticePresenter
    /// What comes after, where that isn't going back.
    private let onDone: (() -> Void)?

    init(
        interactor: AboutYouInteractor,
        router: AboutYouRouter,
        notice: HealthNoticePresenter,
        isImperial: Bool = Locale.current.measurementSystem == .us,
        calendar: Calendar = .current,
        now: Date = .now,
        onDone: (() -> Void)? = nil
    ) {
        self.interactor = interactor
        self.router = router
        self.notice = notice
        self.calendar = calendar
        self.now = now
        self.onDone = onDone
        let user = interactor.currentUser
        let length = user?.submittedLengthUnitPreference ?? (isImperial ? .inches : .centimeters)
        let mass = user?.submittedWeightUnitPreference ?? (isImperial ? .pounds : .kilograms)
        lengthUnit = length
        weightUnit = mass
        sex = user?.submittedGender
        day = user?.submittedDailyActivityLevel
        let saved = user?.submittedDateOfBirth
        bornOn = saved
        // Where the rulers start, for somebody who hasn't answered. Compound's own choice.
        year = Double(calendar.component(.year, from: saved ?? now) - (saved == nil ? 30 : 0))
        height = Self.length(user?.submittedHeightCentimeters ?? 172, in: length)
        let kilograms = interactor.currentWeightKilograms ?? user?.submittedWeightKilograms
        weight = Self.mass(kilograms ?? 75, in: mass)
        if sex != nil { answered.insert(.sex) }
        if saved != nil { answered.insert(.born) }
        if user?.submittedHeightCentimeters != nil { answered.insert(.height) }
        if kilograms != nil { answered.insert(.weight) }
        if day != nil { answered.insert(.day) }
        if let first = Question.allCases.first(where: { !answered.contains($0) }) { stage = .asking(first) }
    }

    // MARK: - Units

    static let centimetersPerInch = 2.54

    private static func length(_ centimeters: Double, in unit: LengthUnitPreference) -> Double {
        unit == .inches ? (centimeters / centimetersPerInch).rounded() : centimeters.rounded()
    }

    private static func mass(_ kilograms: Double, in unit: WeightUnitPreference) -> Double {
        ((unit == .pounds ? UnitConversion.kgToLbs(kilograms) : kilograms) * 10).rounded() / 10
    }

    var heightCentimeters: Double { lengthUnit == .inches ? height * Self.centimetersPerInch : height }
    var weightKilograms: Double { UnitConversion.convertWeightToKg(weight, from: weightUnit) }

    func onLengthUnitPicked(_ unit: LengthUnitPreference) {
        guard unit != lengthUnit else { return }
        let centimeters = heightCentimeters
        let before = given
        typing = nil
        lengthUnit = unit
        height = Self.length(centimeters, in: unit)
        // The same height in other words.
        given = before
    }

    func onWeightUnitPicked(_ unit: WeightUnitPreference) {
        guard unit != weightUnit else { return }
        let kilograms = weightKilograms
        let before = given
        typing = nil
        weightUnit = unit
        weight = Self.mass(kilograms, in: unit)
        given = before
    }

    var heightScale: RulerScale {
        lengthUnit == .inches
            ? RulerScale(range: 40...96, step: 1, marksPerNumber: 6)
            : RulerScale(range: 100...245, step: 1, marksPerNumber: 5)
    }

    var weightScale: RulerScale { weightUnit == .pounds ? .bodyWeightPounds : .bodyWeight }

    /// Nobody was born tomorrow, and nobody reading this is over 120.
    var yearScale: RulerScale {
        let year = Double(calendar.component(.year, from: now))
        return RulerScale(range: (year - 120)...(year - Self.youngest), step: 1, marksPerNumber: 5)
    }

    /// The youngest the formula is read for (`MethodInfo.restingMetabolicRate`).
    static let youngest: Double = 14

    // MARK: - Words

    /// "5'11"" or "180 cm"
    func words(height value: Double) -> String {
        guard lengthUnit == .inches else { return "\(value.formatted(.number.precision(.fractionLength(0)))) cm" }
        return "\(Int(value) / 12)′\(Int(value) % 12)″"
    }

    func words(weight value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(1)))) \(weightUnit.abbreviation)"
    }

    /// What a plate shows once it is answered.
    func answer(_ question: Question) -> String? {
        guard answered.contains(question) else { return nil }
        switch question {
        case .sex: return sex.map { $0 == .preferNotToSay ? String(localized: "Rather not") : $0.description }
        case .born: return Int(year).formatted(.number.grouping(.never))
        case .height: return words(height: height)
        case .weight: return words(weight: weight)
        case .day: return day?.shortName
        }
    }

    // MARK: - Answering

    var question: Question? {
        if case .asking(let question) = stage { return question }
        return nil
    }

    var isLast: Bool { question.map { answered.union([$0]).count == Question.allCases.count } ?? false }

    /// Whether the question on the screen has an answer that somebody gave.
    var isGiven: Bool {
        switch question {
        case .sex: return sex != nil
        case .day: return day != nil
        case .born, .height, .weight: return question.map { given.contains($0) || answered.contains($0) } ?? false
        case nil: return false
        }
    }

    /// A choice of a few is answered by the tap; a ruler by the button. A number half typed isn't an answer yet.
    var canGoOn: Bool {
        guard let typing, !typing.isFresh else { return isGiven }
        return typedScale?.range.contains(typing.value) ?? false
    }

    // MARK: - Typing

    /// The ruler that can be typed instead. Feet and inches are two numbers, so those stay on theirs.
    private var typedScale: RulerScale? {
        switch question {
        case .born: return yearScale
        case .height: return lengthUnit == .inches ? nil : heightScale
        case .weight: return weightScale
        case .sex, .day, nil: return nil
        }
    }

    var canType: Bool { typedScale != nil }

    func onTypePressed() {
        guard typing == nil else {
            typing = nil
            return
        }
        switch question {
        case .born: typing = KeypadEntry(year, fractionDigits: 0)
        case .height: typing = KeypadEntry(height, fractionDigits: 0, wholeDigits: 3)
        case .weight: typing = KeypadEntry(weight, fractionDigits: 1, wholeDigits: 3)
        case .sex, .day, nil: break
        }
    }

    func onTyped(_ entry: KeypadEntry) {
        guard typing != nil else { return }
        typing = entry
        guard let typedScale, typedScale.range.contains(entry.value) else { return }
        switch question {
        case .born: year = entry.value
        case .height: height = entry.value
        case .weight: weight = entry.value
        case .sex, .day, nil: break
        }
    }

    /// The figure over the ruler: what is typed so far, else the value once it is somebody's.
    func figure(_ value: String) -> String {
        if let typing, !typing.isFresh { return typing.display() }
        return isGiven ? value : "?"
    }

    func onQuestionPressed(_ question: Question) {
        fill = .idle
        typing = nil
        stage = .asking(question)
    }

    func onSexPicked(_ sex: Gender) { self.sex = sex }
    func onDayPicked(_ day: ActivityLevel) { self.day = day }

    func onNextPressed() async {
        guard let question, canGoOn else { return }
        answered.insert(question)
        fill = .idle
        typing = nil
        if let next = Question.allCases.first(where: { !answered.contains($0) }) {
            interactor.playHaptic(option: .selection)
            stage = .asking(next)
        } else {
            await save()
        }
    }

    func onFillFromHealthPressed() async {
        guard let question, fill != .loading else { return }
        fill = .loading
        let isFound = await readFromHealth(question)
        interactor.trackEvent(eventName: "AboutYou_FillFromHealth", parameters: ["found": isFound], type: .analytic)
        // Another question may have been opened meanwhile.
        if self.question == question {
            fill = isFound ? .idle : .notFound
            if isFound { typing = nil }
        }
    }

    /// Whether there was a value the ruler can show.
    private func readFromHealth(_ question: Question) async -> Bool {
        switch question {
        case .sex:
            guard let found = await interactor.readSexFromAppleHealth() else { return false }
            sex = found
        case .born:
            guard let found = await interactor.readDateOfBirthFromAppleHealth() else { return false }
            let foundYear = Double(calendar.component(.year, from: found))
            guard yearScale.range.contains(foundYear) else { return false }
            year = foundYear
            bornOn = found
        case .height:
            guard let found = await interactor.readHeightCentimetersFromAppleHealth(), (100...245).contains(found) else { return false }
            height = Self.length(found, in: lengthUnit)
        case .weight:
            guard let found = await interactor.readWeightKilogramsFromAppleHealth(), (20...400).contains(found) else { return false }
            weight = Self.mass(found, in: weightUnit)
        case .day: return false
        }
        return true
    }

    // MARK: - The number

    /// The middle of the year, where only the year is known: at most half a year out.
    var dateOfBirth: Date? {
        bornOn ?? calendar.date(from: DateComponents(year: Int(year), month: 7, day: 1))
    }

    var burnKcal: Int? {
        guard let sex, let day, let dateOfBirth else { return nil }
        let age = calendar.dateComponents([.year], from: dateOfBirth, to: now).year ?? 30
        return Int(FormulaExpenditure.estimate(
            equation: .mifflinStJeor,
            body: FormulaExpenditure.Body(
                gender: sex,
                weightKg: weightKilograms,
                heightCm: heightCentimeters,
                ageYears: Double(min(120, max(Int(Self.youngest), age))),
                bodyFatPercentage: nil
            ),
            activity: day
        ).totalKcal.rounded())
    }

    private func save() async {
        guard !isSaving, let sex, let day, let dateOfBirth else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await interactor.saveUserCompleteAccountSetup(input: [
                UserModel.CodingKeys.submittedGender.rawValue: sex.rawValue,
                UserModel.CodingKeys.submittedDateOfBirth.rawValue: dateOfBirth,
                UserModel.CodingKeys.submittedHeightCentimeters.rawValue: heightCentimeters,
                UserModel.CodingKeys.submittedLengthUnitPreference.rawValue: lengthUnit.rawValue,
                UserModel.CodingKeys.submittedWeightKilograms.rawValue: weightKilograms,
                UserModel.CodingKeys.submittedWeightUnitPreference.rawValue: weightUnit.rawValue,
                UserModel.CodingKeys.submittedDailyActivityLevel.rawValue: day.rawValue
            ])
        } catch {
            interactor.trackEvent(eventName: "AboutYou_Save_Fail", parameters: error.eventParameters, type: .severe)
            router.showAlert(title: String(localized: "Unable to Save Profile"), error: error)
            return
        }
        interactor.trackEvent(eventName: "AboutYou_Save_Success", parameters: nil, type: .analytic)
        interactor.playHaptic(option: .success)
        stage = notice.isAccepted ? .number : .notice
    }

    func onNoticeAccepted() {
        if stage == .notice { stage = .number }
    }

    // MARK: - Coming and going

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "AboutYouView_Appear"))
    }

    func onDonePressed() {
        if let onDone { onDone() } else { router.dismissScreen() }
    }
}

extension ActivityLevel {
    /// One word, for a button.
    var shortName: String {
        switch self {
        case .sedentary: return String(localized: "Sitting")
        case .light: return String(localized: "Light")
        case .moderate: return String(localized: "Moving")
        case .active: return String(localized: "Busy")
        case .veryActive: return String(localized: "Heavy")
        }
    }
}
