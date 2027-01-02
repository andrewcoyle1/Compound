//
//  MethodInfo+Plan.swift
//  Compound
//
//  The training plan: how its weeks are written, its zones, the tests that set them, and what a sore
//  spot, an illness or days off change. The rules and their sources are in `docs/specs/training-plan.md`.
//

import Foundation

// Each summary is one localized sentence group, kept on one line so it extracts as one string.
// swiftlint:disable line_length
extension MethodInfo {
    static var allPlan: [MethodInfo] {
        [racePlan, planWithoutRace, planZones, planThreshold, planHealth]
    }

    static let racePlan = MethodInfo(
        id: "plan.weeks",
        title: "Training Plan",
        summary: "Your plan is written by fixed rules from your answers, so the same answers always give the same plan. It starts from the hours you train now and grows toward the most you can give, with an easier week every fourth week. Each long run is less than 10% longer than your longest in the last four weeks. Most of the time is easy: at least 88% in the first part, 84% in the second and 78% in the last weeks. Two lifting days stay in, with leg day away from the long run. Before the race the training is cut back over two or three weeks, and the hard sessions stay. The plan is never changed without asking you. A new one is offered when two full weeks in a row had under 70% of their time done, when you have not trained for 28 days, or when a sore spot stopped the same sport two weeks running.",
        formula: """
        long run ≤ 1.10 × longest run of the last 4 weeks
        easier week = every 4th week, 65% of the hours
        easy time ≥ 88%, then 84%, then 78%
        new plan offered: 2 full weeks < 70% done, or 28 days off
        """,
        limitations: "No plan can promise a result or prevent an injury. The long-run limit comes from runners who were watched, not from a trial, and it measured distance where the plan uses minutes. The easy share comes from a small trial of 13 men. Studies do not show that one way of sharing out the hard work is best for race times.",
        ownChoices: "How fast the hours grow, the easier week every fourth week and its 65%, how the time is split between sports, how long the taper is for each race, the longest sessions, and the 70%, two weeks and 28 days for a new plan are Compound's own choices. No study sets them.",
        citations: [.frandsen2025, .sellesPerez2019, .silvaOliveira2024, .luckinBaldwin2021, .schumann2022, .doma2019, .wang2023taper]
    )

    static let planWithoutRace = MethodInfo(
        id: "plan.ongoing",
        title: "Training Without a Race",
        summary: "A plan without a race is written by the same fixed rules, for the sports you pick, and it runs for a year. It starts from the hours you train now and grows by about 5% of them in each week that grows, until it reaches the most you can give. Then it stays there. If you would rather stay where you are, it keeps your usual hours from the start. Every fourth week is easier. Each long run is less than 10% longer than your longest in the last four weeks. At least 88% of the time is easy in the first eight weeks, and 84% after that. The hard sessions stay in, because how hard you train is what keeps fitness when the hours don't grow.",
        formula: """
        hours = usual week + about 5% a week, up to the most you can give
        long run ≤ 1.10 × longest run of the last 4 weeks
        easier week = every 4th week, 65% of the hours
        easy time ≥ 88% in weeks 1–8, then 84%
        """,
        limitations: "No plan can promise a result or prevent an injury. Fitness was held on less training for up to 15 weeks when the sessions stayed as hard, and nobody has shown the same for a year. In 532 new runners, a program built on a 10% limit brought no fewer injuries than a faster one, so a slow rise is caution and not protection.",
        ownChoices: "The 5%, the eight weeks before the harder repeats, the easier week every fourth week and its 65%, how the time is split between sports, the longest sessions, and the year itself are Compound's own choices. No study sets them.",
        citations: [.spiering2021, .hickson1985, .buist2008, .frandsen2025, .sellesPerez2019]
    )

    static let planZones = MethodInfo(
        id: "plan.zones",
        title: "Plan Zones",
        summary: "Zones 1 and 2 are easy, zone 3 is steady, zone 4 is at your threshold and zone 5 is above it. A threshold is about the hardest effort you could hold for close to an hour. When yours is known, each zone is a share of it: of your power on the bike, and of your speed when you run or swim. With only your resting and highest heart rate, it is a share of the way between the two. With neither, go by effort from 1 to 10. Threshold repeats last 8 minutes.",
        formula: """
        Ride, of threshold power:  1: 45–55%  2: 56–75%  3: 76–90%  4: 91–105%  5: 106–120%
        Run, of threshold speed:   1: 65–78%  2: 78–88%  3: 88–95%  4: 95–102%  5: 102–112%
        Swim, of threshold speed:  1: 80–88%  2: 88–94%  3: 94–98%  4: 98–102%  5: 102–108%
        Heart rate = resting + share × (highest − resting)
          1: 50–60%  2: 60–70%  3: 70–80%  4: 80–90%  5: 90–100%
        """,
        limitations: "Zones are only as good as the threshold behind them, and heat, hills, wind and tiredness all move them. If a target feels much harder than its effort, go by the effort. The 8-minute repeats come from one study of 35 recreational cyclists.",
        ownChoices: "Every zone's edges are Compound's own choices, close to the tables coaches use. No trial sets them. How many repeats a session holds, and which zone each part of the plan works in, are choices too.",
        citations: [.seiler2013]
    )

    static let planThreshold = MethodInfo(
        id: "plan.threshold",
        title: "Threshold Tests",
        summary: "A test gives the threshold your zones are worked out from. On the bike you ride 20 minutes as hard as you can hold, and 95% of the average power is your threshold. Running and swimming take two efforts, a long one and a short one, with a rest between them. Your threshold speed is the extra distance of the long one divided by its extra time.",
        formula: """
        Ride: threshold = 0.95 × average power over 20 min
        Run:  speed = (metres in 12 min − metres in 3 min) ÷ 9 min
        Swim: speed = (metres in 8 min − metres in 4 min) ÷ 4 min
        """,
        limitations: "This is an estimate. In 17 trained riders the 20-minute test came out 7 watts under a longer laboratory method on average, and for one rider it could be 19 under or 33 over. Most of the runners studied were experienced men, and three efforts are more exact than two. A tired day, a hill or a slow start gives a lower result. Skip a test if you are ill or hurt.",
        ownChoices: "The swim's 8 and 4 minutes are Compound's own choice, because the studies used set distances. So is when the tests come: the second week, and then after an easier week once six weeks have passed.",
        citations: [.karsten2021, .lipkova2025, .wakayoshi1992]
    )

    static let planHealth = MethodInfo(
        id: "plan.health",
        title: "When Something Is Wrong",
        summary: "When you say something hurts, you are ill or you had days off, this week gets easier. It never gets harder, and missed sessions are never made up. Pain of 0 to 2 changes nothing. Pain of 3 to 5 that is not getting worse makes hard sessions easy and the long one shorter. Pain of 6 or more, or pain that is getting worse, stops the sports that load that place. Pain of 3 or more in a shin or foot stops running at once, because a few of these are a bone injury and the app cannot tell which. A head cold leaves easy sessions of 40 minutes at most. With a fever, a chest or stomach illness, or aches, there is no training.",
        formula: """
        pain 0–2: no change
        pain 3–5, not worse: easy only, long session × 0.75
        pain ≥ 6 or worse: those sports stop
        shin or foot ≥ 3: running stops
        days off: 3–6 → × 0.85, 7–13 → × 0.70, 14–27 → × 0.50, all easy
        """,
        limitations: "This is not a diagnosis or treatment. Have pain that is strong, getting worse or not going away looked at by a doctor or a physiotherapist. Going on with some pain was studied in 38 people with one tendon injury, in supervised rehabilitation. Easy training with a cold was studied in 50 young adults with one virus. If you have chest pain, feel faint or are short of breath at rest, stop and get help.",
        ownChoices: "The pain bands, which sports load which place, the quarter off a long session, what replaces a stopped session, and how much days off take away are Compound's own choices. So is using the tendon study for a knee, a hip or a back. None of them is a finding.",
        citations: [.silbernagel2007, .warden2014, .kahanov2015, .weidner1998, .schwellnus2016, .coyle1984]
    )
}
// swiftlint:enable line_length
