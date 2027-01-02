//
//  SavedPlan+Maths.swift
//  Compound
//
//  Between what is saved of a plan and what its weeks are worked out from.
//

extension TrainingPlanRecord {

    /// The answers the weeks are written from, or nil when a newer version of Compound wrote something this one can't read.
    var input: TrainingSeasonInput? {
        guard isReadable, PlanDay.isDay(from), races.allSatisfy({ PlanDay.isDay($0.day) }), let goal = answers.goal.known else { return nil }
        return TrainingSeasonInput(
            from: from,
            races: races.compactMap { race in
                guard let distance = race.distance.known, let priority = race.priority.known else { return nil }
                return SeasonRace(day: race.day, distance: distance, priority: priority)
            },
            usualMinutes: answers.usualMinutes,
            mostMinutes: answers.mostMinutes,
            usualBySport: answers.usualBySport,
            longest: answers.longest,
            longRideDay: answers.longRideDay,
            longRunDay: answers.longRunDay,
            poolDays: answers.poolDays,
            liftDays: answers.liftDays,
            restDays: answers.restDays,
            goal: goal,
            racedBefore: answers.racedBefore,
            careful: answers.careful.compactMap(\.known),
            afterBreak: answers.afterBreak,
            weakSport: answers.weakSport?.known,
            fixed: answers.fixed?.compactMap { session in
                guard let kind = session.kind.known, let effort = session.effort.known else { return nil }
                return FixedSession(day: session.day, kind: kind, minutes: session.minutes, effort: effort)
            },
            crossTrain: answers.crossTrain,
            sports: answers.sports?.compactMap(\.known)
        )
    }

    var planSettings: PlanSettings {
        PlanSettings.profile(profile.known ?? .standard).changed(by: settings ?? [:])
    }

    /// The plan's weeks, worked out from its answers.
    var season: TrainingSeason? {
        input.map { TrainingSeason($0, settings: planSettings) }
    }
}

extension PlanAnswers {
    init(_ input: TrainingSeasonInput) {
        self.init(
            usualMinutes: input.usualMinutes,
            mostMinutes: input.mostMinutes,
            usualBySport: input.usualBySport,
            longest: input.longest,
            longRideDay: input.longRideDay,
            longRunDay: input.longRunDay,
            poolDays: input.poolDays,
            liftDays: input.liftDays,
            restDays: input.restDays,
            goal: .known(input.goal),
            racedBefore: input.racedBefore,
            careful: input.careful.map { .known($0) },
            afterBreak: input.afterBreak,
            weakSport: input.weakSport.map { .known($0) },
            fixed: input.fixed?.map { PlanFixedSession(day: $0.day, kind: .known($0.kind), minutes: $0.minutes, effort: .known($0.effort)) },
            crossTrain: input.crossTrain,
            sports: input.sports.map { $0.map { .known($0) } }
        )
    }
}

extension PlanRace {
    init(_ race: SeasonRace) {
        self.init(day: race.day, distance: .known(race.distance), priority: .known(race.priority))
    }
}

extension PlanThresholdsRecord {
    var planThresholds: PlanThresholds {
        var heartRate: PlanThresholds.HeartRates?
        if let restingHeartRate, let highestHeartRate {
            heartRate = PlanThresholds.HeartRates(rest: restingHeartRate, max: highestHeartRate)
        }
        return PlanThresholds(runPace: runPaceSeconds, ftp: ftpWatts, swimPace: swimPaceSeconds, heartRate: heartRate)
    }
}

extension CardioSession {
    /// Nil for a sport only a newer version knows.
    var done: DoneSession? {
        kind.known.map { DoneSession(day: day, kind: $0, minutes: minutes) }
    }
}

extension PlanWeekRecord {
    var state: PlanWeekState {
        PlanWeekState(
            monday: monday,
            declinedOn: declinedOn,
            sore: sore?.compactMap { spot in
                spot.area.known.map { SoreSpot(area: $0, pain: spot.pain, isWorse: spot.isWorse) }
            },
            // An illness only a newer version knows is rested for.
            illness: illness.map { $0.known ?? .feverOrChest },
            daysOff: daysOff
        )
    }
}
