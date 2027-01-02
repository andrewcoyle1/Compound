//
//  MethodInfo+Habits.swift
//  Compound
//
//  Habits and everyday targets: the weekly session goal and its streak, the daily step goal, the
//  band a day's calories count as on target, and the waist ratios' screening bands.
//

import Foundation

// Each summary is one localized sentence group, kept on one line so it extracts as one string.
// swiftlint:disable line_length
extension MethodInfo {
    static var allHabits: [MethodInfo] {
        [habitLine, weeklySessionGoal, trainingHabit, shortWorkout, dailyStepGoal, calorieAdherenceBand, waistToHeightRatio, waistToHipRatio]
    }

    static let habitLine = MethodInfo(
        id: "habits.line",
        title: "The Line at Enough",
        summary: "The dashed line is where a week holds enough: 5 days with a weigh-in, 6 days of food logged in full, or your own workout goal. The first two come from what Compound asks for before it trusts its measure of what you burn. A day of food counts when you logged at least half of what you burned, or said it was a fast. In a study of new habits, missing one chance made no real difference to forming the habit.",
        formula: """
        weigh-ins: 14 in 21 days  → ⌈14 ÷ 21 × 7⌉ = 5 a week
        food: 80% of days         → ⌈0.8 × 7⌉ = 6 a week
        day of food = eaten ≥ 0.5 × burned, or marked as a fast,
                      and not marked as incomplete
        """,
        limitations: "Fewer days still help. The line says when the figures can be trusted, not whether you did well.",
        ownChoices: "The 5 and the 6 are Compound's own choices, and so are the 14 weigh-ins, the 80% and the half of a day they come from. No study sets them.",
        citations: [.lally2010]
    )

    static let weeklySessionGoal = MethodInfo(
        id: "habits.weeklyGoal",
        title: "Weekly Goal and Streak",
        summary: "Your streak is the number of weeks you met your weekly session goal since the last week that came up short with no spare to fill it. The week still under way never breaks it. A week with no workouts at all, such as one spent away or ill, doesn't count, doesn't break it and uses no spare. Nor does a week that came up short with a break you set in it. Every fourth week you meet earns a spare week, and you can hold two. A spare fills a week you started and didn't finish. The goal starts at 3 sessions a week and can be set from 1 to 7. The WHO and ACSM guidelines recommend muscle-strengthening work on at least 2 days a week. In habit research, missing a single opportunity did not materially set back forming the habit, and the habit kept strengthening for about two months. In a trial of a daily step goal, people who had spare days to use kept going on more days than people who had none.",
        formula: """
        week met = sessions in the week ≥ goal
        streak = met weeks since the last short week with no spare, this week included once met
        short week = 1 to goal − 1 sessions; a week with none, or a short one with a day of a break in it, is passed over
        spare weeks: +1 at every 4th met week in a row, 2 at most
        a short week, once over, uses 1 spare and keeps the streak
        default goal 3; range 1–7
        """,
        limitations: "Habit studies follow groups over weeks to months; how long a habit takes varies widely between people. The trial of spare days counted steps for four weeks, not workouts for months. A streak measures consistency, not progress.",
        ownChoices: "The default of 3 sessions a week and the 1–7 range are Compound's own choices, and so are passing over a week with no workouts or a short week with a break in it, a spare for every 4 weeks and holding 2 at most. Only the floor of 2 days a week comes from the guidelines.",
        citations: [.bull2020, .currier2026, .lally2010, .sharif2021]
    )

    static let trainingHabit = MethodInfo(
        id: "habits.trainingHabit",
        title: "Training Days and a Moment",
        summary: "You pick the days and a moment that already happens, such as after work, and Compound reminds you then. Deciding when and where you will act may help a little: in 13 pooled trials of such plans for physical activity, the effect was small, and clear only where the plan was brought up again later. Seeing yourself as someone who trains goes with being active, and programs can move it a little. Tying the action to the same moment matters because a habit is a response to a cue that repeats. Forming a health habit took about two months for the typical person in pooled studies, with a range from 4 days to most of a year. In a trial of 54 programs in 61,293 gym members, the best one paid people a little for coming back after a missed workout. Compound pays nothing, and makes the next one easy to find again.",
        formula: """
        weekly goal = the number of days you pick
        missed = a picked day that is over, with no workout on it
                 or since the picked day before
        reminder: at most 1 a day, at the moment you picked
        stop after 3 reminders with no workout
        after 2 missed in a row: ask whether the moment still fits
        """,
        limitations: "Planning with no follow-up could have had no effect at all. Nobody has shown that writing down who you are becoming makes you train more by itself. Most of these studies measured walking, gym visits or other activity over weeks, not lifting over years.",
        ownChoices: "Stopping after 3 reminders, asking after 2 missed days and the time set for each moment are Compound's own choices.",
        citations: [.silva2018, .rhodes2024, .singh2024, .milkman2021, .lally2010]
    )

    static let shortWorkout = MethodInfo(
        id: "habits.shortWorkout",
        title: "The Ten-Minute Workout",
        summary: "On a day without time for all of it, you can do the warm-ups and first working set of up to four exercises. It counts as one workout toward your week. It never lowers your next weights, and it isn't used for your usual time or your usual sets. An overview of small doses of resistance exercise found that one set of each exercise, or a few sets once a week, can raise strength in people new to it. A whole workout usually does more.",
        formula: """
        exercises = the first 4 of the day's workout
        sets = warm-ups + 1 working set each, at the planned weight
        weekly goal: counts as 1 workout
        progression, usual time and usual sets: left out
        """,
        limitations: "Those programs still used more than four sets a week, mostly in people who hadn't trained before, and weekly sets matter for muscle growth, so a week of short workouts is a week of less training.",
        ownChoices: "Ten minutes, 4 exercises, one set each, and counting it as a whole workout toward your week are Compound's own choices. The time it takes depends on your warm-ups and rests.",
        citations: [.nuzzo2024, .lally2010]
    )

    static let dailyStepGoal = MethodInfo(
        id: "habits.stepGoal",
        title: "Daily Step Goal",
        summary: "Unless you choose your own goal, it is 8,000 steps a day, or 7,000 from age 60. In pooled cohort studies, the risk of dying early stopped falling at about 8,000–10,000 steps a day under 60, and at about 6,000–8,000 from 60. A later meta-analysis found most of the benefit by about 7,000 steps compared with 2,000.",
        formula: """
        goal = your chosen goal, else
               8,000 steps/day under 60
               7,000 steps/day from 60
        """,
        limitations: "These are observational studies: people who walk more differ in other ways too, so the figures show association, not cause. Phones and watches count steps differently.",
        ownChoices: "The exact defaults of 8,000 and 7,000 are Compound's own picks within the ranges the studies found.",
        citations: [.paluch2022, .ding2025]
    )

    static let calorieAdherenceBand = MethodInfo(
        id: "habits.adherenceBand",
        title: "On-Target Band",
        summary: "A day's calories count as on target when they land within 10% either side of that day's target. Protein counts once you reach its target. US food labels may understate calories by up to 20% before a product counts as misbranded, so a tighter band would mostly measure label error rather than your eating.",
        formula: """
        calories on target: |eaten − target| ≤ 10% × target
        protein on target: eaten ≥ target
        """,
        limitations: "No study validates a particular band width. Logging errors and label errors both feed into the figure.",
        ownChoices: "The 10% band is Compound's own choice, sized to sit inside typical food-label error.",
        citations: [.cfr21]
    )

    static let waistToHeightRatio = MethodInfo(
        id: "habits.waistToHeight",
        title: "Waist-to-Height Ratio",
        summary: "Your waist divided by your height, both in centimeters, from the same day's waist measurement and your profile height. NICE uses it to screen for central fat: 0.40 to 0.49 is the healthy range (keep your waist to less than half your height), 0.50 to 0.59 is increased risk and 0.60 or more is high risk. The bands apply to all sexes and ethnicities, including people with a lot of muscle. This is screening, not a diagnosis.",
        formula: """
        ratio = waist (cm) ÷ height (cm)
        < 0.50       under half your height (0.40–0.49 healthy)
        0.50–0.59    increased risk
        ≥ 0.60       high risk
        """,
        limitations: "NICE gives these bands for people with a BMI under 35. Whether NICE sets a band below 0.40 could not be confirmed, so Compound shows none. A tape measurement can vary by a centimeter or two with where and how it is taken.",
        citations: [.niddk2025]
    )

    static let waistToHipRatio = MethodInfo(
        id: "habits.waistToHip",
        title: "Waist-to-Hip Ratio",
        summary: "Your waist divided by your hips, from measurements logged on the same day. A WHO expert consultation marks a substantially increased risk of metabolic complications from 0.90 in men and 0.85 in women. Compound uses the cut-off for the sex in your profile, and shows both when it is not set. This is screening, not a diagnosis.",
        formula: """
        ratio = waist (cm) ÷ hip (cm)
        substantially increased risk: ≥ 0.90 (men), ≥ 0.85 (women)
        """,
        limitations: "The cut-offs come from population studies and were not set for any one ethnicity or for very muscular people. Waist-to-height is the better-supported ratio for lifters.",
        citations: [.who2011, .niddk2025]
    )
}
// swiftlint:enable line_length
