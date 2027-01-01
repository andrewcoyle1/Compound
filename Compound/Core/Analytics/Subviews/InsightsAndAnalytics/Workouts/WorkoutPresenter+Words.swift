//
//  WorkoutPresenter+Words.swift
//  Compound
//

import Foundation

extension LoadMeasure {
    @MainActor
    func name(isPounds: Bool) -> String {
        switch self {
        case .hardSets: String(localized: "Hard Sets")
        case .kilos where isPounds: String(localized: "Pounds")
        case .kilos: String(localized: "Kilos")
        case .minutes: String(localized: "Minutes")
        }
    }
}

extension WorkoutPresenter {

    // MARK: - The figure

    /// "65", "28.4" or "214"
    func figure(_ amount: Double) -> String {
        switch measure {
        case .hardSets: Self.sets(amount)
        case .kilos: Self.thousands(amount, isPounds: isPounds)
        case .minutes: amount.formatted(.number.precision(.fractionLength(0)))
        }
    }

    var unit: String {
        switch measure {
        case .hardSets: String(localized: "hard sets")
        case .kilos where isPounds: String(localized: "pounds lifted")
        case .kilos: String(localized: "tonnes lifted")
        case .minutes: String(localized: "minutes")
        }
    }

    /// Half sets are kept.
    static func sets(_ amount: Double) -> String {
        amount.formatted(.number.precision(.fractionLength(0...1)))
    }

    /// "6.4", or thousands of pounds, "14.1k"
    static func thousands(_ kilograms: Double, isPounds: Bool) -> String {
        let value = (isPounds ? UnitConversion.kgToLbs(kilograms) : kilograms) / 1_000
        let figure = value.formatted(.number.precision(.fractionLength(1)))
        return isPounds ? "\(figure)k" : figure
    }

    /// "2.5 sets", "1.2 t", "12 min": a difference, or a figure in a sentence.
    func text(_ amount: Double) -> String {
        switch measure {
        case .hardSets:
            return Format.sets(amount)
        case .kilos:
            // Under a tenth of a tonne it would read as nothing.
            if abs(amount) >= 100, let short = LiftedWeight.short(amount, isPounds: isPounds) { return short }
            return Format.weight(kg: amount, unit: isPounds ? WeightUnitPreference.pounds : .kilograms, maximumFractionDigits: 0)
        case .minutes:
            return String(localized: "\(Int(amount.rounded())) min")
        }
    }

    // MARK: - Beside the usual

    private func beside(_ amount: Double, usual: Double) -> String {
        let gap = text(abs(amount - usual))
        return switch UsualLoad.beside(amount, usual: usual) {
        case .about: String(localized: "About your usual")
        case .less where measure == .hardSets: String(localized: "\(gap) fewer than usual")
        case .less: String(localized: "\(gap) less than usual")
        case .more: String(localized: "\(gap) more than usual")
        }
    }

    /// The line under the figure.
    func caption(_ page: Page) -> String {
        let done = page.done
        guard !done.isEmpty else { return page.hasPlan ? String(localized: "Nothing done yet this round") : String(localized: "Nothing yet this week") }
        if !page.hasPlan { return weekCaption(page) }
        if page.isEasy { return String(localized: "Fewer on purpose") }
        if let days = page.daysOff { return String(localized: "Back after \(days / 7) weeks") }
        let compared = done.filter { $0.amount != nil && $0.usual != nil }
        guard !compared.isEmpty else { return String(localized: "This is where your usual starts") }
        let words = beside(compared.compactMap(\.amount).reduce(0, +), usual: compared.compactMap(\.usual).reduce(0, +))
        return String(localized: "\(words), \(compared.count) workouts in")
    }

    /// A week isn't over until it is, so fewer is only what most weeks come to.
    private func weekCaption(_ page: Page) -> String {
        guard let usual = page.usualWeek else { return String(localized: "This is where your usual starts") }
        switch UsualLoad.beside(page.total, usual: usual) {
        case .about: return String(localized: "About what most weeks come to")
        case .more: return String(localized: "\(text(page.total - usual)) more than most weeks")
        case .less: return String(localized: "Most weeks come to \(text(usual))")
        }
    }

    /// What the page needs to say about how it compares.
    func note(_ page: Page) -> Note? {
        guard !page.done.isEmpty else { return nil }
        if page.isEasy {
            return Note(title: String(localized: "Compared to an easy round"), detail: String(localized: "Not to a normal one, so nothing looks like a drop."))
        }
        if page.daysOff != nil {
            return Note(title: String(localized: "Fewer, and that's the idea"), detail: String(localized: "We don't compare your first round back."))
        }
        if !page.hasPlan {
            return Note(title: String(localized: "No plan, so we use weeks"), detail: String(localized: "Your usual is the middle of your last \(UsualLoad.times)."))
        }
        guard page.done.allSatisfy({ $0.usual == nil }) else { return nil }
        return Note(title: String(localized: "Your usual comes later"), detail: String(localized: "After you've done each workout twice."))
    }

    // MARK: - One workout

    /// What the picked workout has to say, the most useful first.
    func notes(of row: Row, log: WorkoutLog) -> [Note] {
        guard let session = log.sessions.first(where: { $0.id == row.sessionId }) else { return [] }
        if let doubt = doubt(about: session, log: log) { return [doubt] }
        if session.isShort == true {
            return [Note(title: String(localized: "A ten-minute one"), detail: String(localized: "It counts toward your week, and not against your usual."))]
        }
        var notes: [Note] = []
        if let amount = row.amount, let usual = row.usual {
            notes.append(Note(title: beside(amount, usual: usual), detail: String(localized: "Usually \(text(usual))")))
        } else if !row.isBack {
            notes.append(Note(title: String(localized: "No usual yet"), detail: String(localized: "It takes two earlier times.")))
        }
        let last = log.past(of: session.workoutTemplateId, isEasy: session.isDeload ?? false, before: session.dateCreated).last
        return notes + (last.map { changes(from: $0, to: session) } ?? [])
    }

    private func changes(from last: WorkoutSessionModel, to session: WorkoutSessionModel) -> [Note] {
        let change = WorkoutChange(from: last, to: session)
        var notes: [Note] = []
        if let name = change.leftOut { notes.append(Note(title: String(localized: "You left out \(name)"))) }
        if let name = change.added { notes.append(Note(title: String(localized: "\(name) is new"))) }
        if let heavier = change.heavier {
            let weight = Format.weight(kg: heavier.byKg, unit: isPounds ? WeightUnitPreference.pounds : .kilograms)
            let hasFewer = SetTally(session).hard < SetTally(last).hard
            notes.append(Note(
                title: String(localized: "\(heavier.exercise) went up \(weight)"),
                detail: hasFewer ? String(localized: "Fewer sets isn't worse.") : nil
            ))
        }
        return notes
    }

    /// A figure left out until it is fixed, in the measure it spoils.
    private func doubt(about session: WorkoutSessionModel, log: WorkoutLog) -> Note? {
        switch measure {
        case .hardSets:
            return nil
        case .kilos:
            return log.slips[session.id].map { slip in
                let weight = Format.weight(kg: slip.weightKg, unit: isPounds ? WeightUnitPreference.pounds : .kilograms)
                return Note(title: String(localized: "\(weight) on \(slip.exercise)?"), detail: String(localized: "Left out for now. Fix it in the workout."))
            }
        case .minutes:
            guard WorkoutLog.ranOn(session), let duration = session.activeDuration else { return nil }
            let hours = Duration.seconds(duration).formatted(.units(allowed: [.hours, .minutes], width: .wide))
            return Note(
                title: String(localized: "\(hours)?"),
                detail: String(localized: "Your last set was long before that, so it's left out. Fix the time in the workout.")
            )
        }
    }

    // MARK: - The foot and what is spoken

    func footTitle(_ page: Page) -> String {
        guard let next = page.next else { return page.hasPlan ? String(localized: "Past Workouts") : String(localized: "Start Workout") }
        return plan.isUnderWay(next) ? String(localized: "Resume \(next.workoutTemplate.name)") : String(localized: "Start \(next.workoutTemplate.name)")
    }

    func spoken(_ row: Row) -> String {
        var words = [row.name, row.day]
        if row.isDone { words.append(row.amount.map(text) ?? String(localized: "left out")) }
        if let usual = row.usual { words.append(String(localized: "Usually \(text(usual))")) }
        return words.joined(separator: ", ")
    }
}
