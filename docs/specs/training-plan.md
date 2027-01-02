# The training plan

**Status, 1 Jan 2027:** the generator is `maths/src/trainingPlan.ts`, asked for by the owner. Its screens are built and
switched off (`training-plan-saved.md`). It is
stage 1 of six: the stages, and how it compares with other apps, are in the owner's roadmap of 1 Jan 2027.

`trainingPlan(input, settings)` works out every week to one race from someone's answers. `trainingSeason(input, settings)`
does the same for several races in a row. Both are fixed rules, not AI: the same answers and settings always give the same
plan, and it works offline. When something changes, run it again from that day with the new answers.

## Distances

| Distance | Sports | Longest ride | Longest run | Least weeks | Taper | Easy weeks after |
|---|---|---|---|---|---|---|
| Sprint | Swim, ride, run | 1:30 | 1:00 | 6 | 2 weeks | 1 |
| Olympic | Swim, ride, run | 2:30 | 1:30 | 8 | 2 weeks | 1 |
| 70.3 | Swim, ride, run | 3:30 | 2:00 | 8 | 3 weeks | 2 |
| Full distance | Swim, ride, run | 5:00 | 2:30 | 12 | 3 weeks | 4 |
| 10K | Run | none | 1:15 | 6 | 2 weeks | 1 |
| Half marathon | Run | none | 2:00 | 8 | 2 weeks | 1 |
| Marathon | Run | none | 3:00 | 10 | 3 weeks | 3 |

Every figure in this table is Compound's own choice. A taper counts race week. A running plan can keep some riding and
swimming (`crossTrain`): 65% running, 25% riding and 10% swimming. A season with a triathlon in it does that by itself.

## Settings and profiles

Every rule's number is a setting in `PlanSettings`, and `TRAINING_PLAN` holds the standard ones. `planSettings(changes)`
changes them, and holds each to the range in `PLAN_LIMITS`. A setting with no range there cannot be changed. **The ranges
keep a changed plan inside the sources:** the long run may grow by less than 10% but never more, and the hard share may be
lower than 22% but never higher.

`PLAN_PROFILES` has three to start from:

- `standard`.
- `gentle`, for a first race or after an injury: an easier week every third week, 8, 12 and 16% hard where the standard has
  12, 16 and 22%, a long run that grows by 8%, and weekly running that grows by 7%.
- `littleTime`: one session fewer of each sport a week, each a little longer.

## A season

`trainingSeason` takes races marked A, B or C.

- **An A race** gets its own plan. After it come the easy weeks in the table, at 40%, 60%, 75% and 90% of the next plan's
  first week. The next plan then starts at 75% of the biggest week of the one before, sport by sport, and of its longest
  sessions. With no A race, the last race is planned for.
- **A B race** takes its day. The two days before are halved, the day after is off, and nothing that week is hard.
- **A C race** takes its day, and a hard session the day before becomes easy.
- An A race too soon after another for its least weeks gets no plan, and the season says so (`raceTooSoon`). A B or C race
  outside every plan's weeks is reported too (`raceOutsidePlan`).

All of this is Compound's own choice. I found no trial of how to join two builds, so the 75% is a cautious guess, and the
race itself is counted as the long run that the 4-week rule looks back to.

## Without a race

With no races and a list of `sports`, `trainingSeason` writes a year of training for those sports. The owner asked for it
on 2 Jan 2027. A race in the answers always comes first: `sports` is then ignored.

- **It builds, then stays.** It starts at the usual week and grows by about 5% of it in each week that grows, over at least
  eight of them, to the most the person gives. Then it stays there. The first two full weeks are the same.
- **Or it only stays.** Someone who gives no more than a usual week keeps those hours and those long sessions from the start.
- Every fourth week is easier, at 65% of the hours. There is no taper, no race effort and no run off the bike.
- The first eight weeks are the `base` phase (steady repeats, 88% easy). After that it is `build` for good (threshold and
  short repeats in turn, 84% easy), so a year that only stays still has hard work in it.
- **The split** is an Olympic triathlon's, with the time of a sport that isn't picked shared among the others. Its longest
  ride is 2:30 and its longest run 1:30. Running alone goes to 2:00 and riding alone to 3:30, and one sport alone has a
  long session of up to 40% of the week.
- Every other rule is the same: the long-run limit, the days, the leg day, the limit on hours, tests, `adjustWeek` and
  `planCheck`. A proposal keeps the sports and starts another year.
- The warnings about a race are left out. It can still say that the hours grow fast, that some are left over, that there
  are few pool days, or that days clash.

| Rule | What it rests on | Limits |
|---|---|---|
| The hard sessions stay when the hours don't grow. | [Spiering 2021](https://doi.org/10.1519/JSC.0000000000003964) (abstract only), a review: endurance held for up to 15 weeks on two sessions a week, or with a third to two thirds less volume, as long as the intensity was kept. [Hickson 1985](https://doi.org/10.1152/jappl.1985.58.2.492) (abstract only): 12 people who cut only the intensity, by a third or two thirds, lost oxygen uptake over 15 weeks. | 15 weeks, not a year, and small groups. |
| No claim that a slow rise prevents injury. | [Buist 2008](https://doi.org/10.1177/0363546507307505) (abstract only): 532 new runners, 20.8% injured on a program with a 10% limit and 20.3% on a faster one. | New runners only. |

**Compound's own choices:** the 5%, the eight weeks that grow, the eight base weeks, the year, the split, the longest
sessions and the 40%. `PlanSettings.ongoing` holds the numbers.

## Workouts and zones

`maths/src/planWorkout.ts` turns each planned session into a workout, and a zone into a target for one person.

**Five zones.** 1 and 2 are easy, 3 is steady, 4 is at the threshold and 5 is above it. `zoneTarget` gives an effort
from 1 to 10 always, and a pace, a power or a heart rate where the person's threshold is known:

| Zone | Effort | Ride, share of threshold power | Run, share of threshold speed | Swim, share of threshold speed | Heart rate, share of the way from resting to highest |
|---|---|---|---|---|---|
| 1 | 2 to 3 | 45 to 55% | 65 to 78% | 80 to 88% | 50 to 60% |
| 2 | 3 to 4 | 56 to 75% | 78 to 88% | 88 to 94% | 60 to 70% |
| 3 | 5 to 6 | 76 to 90% | 88 to 95% | 94 to 98% | 70 to 80% |
| 4 | 7 to 8 | 91 to 105% | 95 to 102% | 98 to 102% | 80 to 90% |
| 5 | 9 | 106 to 120% | 102 to 112% | 102 to 108% | 90 to 100% |

**Every share in this table is Compound's own choice.** They are close to the tables coaches use (the riding column is
Coggan's well-known one), and no trial sets them. The heart-rate method is Karvonen's of 1957, for which I found no DOI.

**Workouts** (`weekWorkouts`). Every workout is exactly as long as its session.

- An easy or long session: up to 10 minutes in zone 1, then zone 2.
- A hard session: a warm-up, repeats, a cool-down. The repeats add up to at most 40% of the session, which is what the
  plan already counts as hard, so a workout is never harder than the week's hard share allows.
- The kind of repeat follows the phase: steady (zone 3) in the first part; at the threshold (zone 4, 8 minutes) and
  short (zone 5, 3 minutes with 3 easy) in turn in the second; at the race's own effort in the last weeks and the taper
  (zone 4 for a sprint, an Olympic race and a 10K, zone 3 for the longer ones).
- **Every sport gets hard work.** The ride or the run goes first and the other second, as before. A triathlon's first
  swim of the week then takes a hard set if the week's hard share has room left. It comes last because it is the least
  likely to injure, which is Compound's own reasoning, not a finding.
- **The long sessions carry the race.** In every other week of the last phase before a 70.3, a full distance, a half
  marathon or a marathon, the race-effort block moves out of the midweek ride and run and into the end of the long ride
  and the long run, and the midweek ones are easy. The week's hard minutes stay the same. The block is only as long as
  the midweek one was (about 15 to 25 minutes), which is short beside what many coaches set. Every other week, and the
  long session being at least three times the block, are Compound's own choices.
- The work grows because the sessions grow. Nothing else progresses yet.

| Rule | What it rests on | Limits |
|---|---|---|
| Threshold repeats are 8 minutes. | [Seiler 2013](https://doi.org/10.1111/j.1600-0838.2011.01351.x) (abstract only, not read in full): 35 recreational cyclists, 7 weeks, two interval sessions a week. 4 x 8 minutes at about 90% of peak heart rate improved more than 4 x 4, 4 x 16 or easy riding alone. | One study, cyclists, each repeat as hard as could be held for all four. The abstract doesn't give the recovery. |
| A ride test is 20 minutes all out, and 95% of its power is the threshold. | [Karsten 2021](https://doi.org/10.3389/fphys.2020.613151): in 17 trained riders it was 7 W under critical power on average, with limits of agreement from 19 W under to 33 W over. | The authors say the two should not be swapped for each other. It is an estimate. It needs a power meter. |
| A run test is 12 minutes and 3 minutes all out, half an hour apart. The critical speed is the extra distance over the extra time. | [Lipková 2025](https://doi.org/10.3389/fspor.2025.1520914): a review of 19 studies recommends time trials of about 3 to 12 minutes, at least two, 30 to 60 minutes apart. | Mostly experienced male runners. Two trials are the least, and three are more exact. |
| A swim test is a long and a short effort, used the same way. | [Wakayoshi 1992](https://doi.org/10.1007/bf00717953) (not read in full). | [Dekerle 2005](https://doi.org/10.1055/s-2004-821227) (title only, not read) reports that critical swimming speed is not the speed at the maximal lactate steady state, so it may sit a little above what can be held. The plan's efforts are 8 and 4 minutes, which is Compound's own choice: the studies used set distances. |

**Tests in the plan** (`testWeeks`): the second week of each plan, then the week after an easier week once six weeks
have passed, and never in a taper or a race week. The hard ride becomes the ride test if it is 50 minutes or longer, and
a hard run the run test if it is an hour or longer, and a hard swim the swim test if it is half an hour or longer.
`ftpFromTwentyMinutes` and `thresholdPace` turn a test's result into a threshold. The spacing is
Compound's own choice.

## When something is wrong

`adjustWeek` in `maths/src/planHealth.ts` changes one week for a sore spot, an illness or days off. **It only takes
training away:** a changed week never has more minutes or more hard work than the planned one, and the tests check that
for every week of every plan under random answers. It is not a diagnosis, and it says when to have something looked at.

**A sore spot** has a place, a pain from 0 to 10 at its worst in or after training, and whether it is worse the next
morning or than a week ago.

| Pain | What happens to the sports that load that place |
|---|---|
| 0 to 2 | Nothing. |
| 3 to 5, and not getting worse | Hard sessions become easy, the long session loses a quarter, the run off the bike goes, and lifts are light. |
| 6 or more, or getting worse | They stop for the week. A run becomes an easy ride, or a swim if riding is stopped too, of 90 and 60 minutes at most. Nothing replaces a swim. The week says to have it looked at. |
| 3 or more in the shin or foot | Running stops at once, and the week says to have it looked at before running again. |

Foot, ankle, shin and calf load running. Knee, thigh, hip and back load running and riding. A shoulder loads swimming.

**An illness.** A head cold (nose and throat only): everything easy, nothing longer than 40 minutes. A fever, a chest or
stomach illness, or aches: no training. **Days off** before the week: up to 2 change nothing, and missed sessions are
never made up. 3 to 6 keep 85% of each session, 7 to 13 keep 70% and 14 to 27 keep 50%, all easy. After 28 the plan is
written again from today.

| Rule | What it rests on | Limits |
|---|---|---|
| Training goes on with pain up to 5 of 10 that is no worse the next morning or week to week. | [Silbernagel 2007](https://doi.org/10.1177/0363546506298279) (not read in full; from a database summary of its abstract): 38 people with Achilles tendinopathy, randomized. Those who kept running and jumping under a pain-monitoring model improved as much over 12 months as those who rested from them for 6 weeks. | One small trial, one tendon, and everyone was in supervised rehabilitation. The limit of 5 is how the model is usually described: I could not confirm it in the paper's own text. Using it for a knee, a hip or a back is Compound's own choice. |
| Shin and foot pain stops running. | [Warden 2014](https://doi.org/10.2519/jospt.2014.5334) (not read): a clinical commentary on bone stress injuries in distance runners. A review I could open, [Kahanov 2015](https://doi.org/10.2147/OAJSM.S39512), says running is avoided, cycling, swimming and pool running keep fitness, and running returns once weight-bearing is pain-free. | Most sore shins are not a bone injury. The app cannot tell, so it stops the running and says to have it checked. Stopping at 3 is Compound's own choice. |
| A head cold allows easy training. | [Weidner 1998](https://doi.org/10.1097/00005768-199811000-00004) (abstract only, not read in full): 50 young adults given a cold virus. 40 minutes at 70% of heart rate reserve every other day made the cold no worse and no longer than resting. | One virus, moderately fit people, nothing about hard or long training. The above-or-below-the-neck rule itself is a long-standing clinical rule of thumb and no trial tests it. |
| A fever means no training. | [Schwellnus 2016](https://doi.org/10.1136/bjsports-2016-096572), the Olympic committee's consensus on load and illness (read through an automatic summary of most of its text): fever lowers the body's control of its temperature, and performance can stay down for 2 to 4 days after a cold has cleared. | A consensus statement. The summary I read gave no return-to-training schedule. |
| Fitness falls slowly at first. | [Coyle 1984](https://doi.org/10.1152/jappl.1984.57.6.1857) (abstract only, not read in full): in 7 trained people the highest oxygen uptake fell 7% in the first 21 days without training and 16% by 56 days. [Mujika 2000](https://doi.org/10.2165/00007256-200030020-00002) (not read) reviews the same. | Seven people. It says how much is lost, not how fast to come back. |

**Compound's own choices here:** the three pain bands, which sports load which place, the quarter off a long session,
what stands in for what and its 90 and 60 minutes, light lifts with any sore spot, the 40-minute limit (taken from the
one trial's session), every days-off band and share, and the 28 days. None of them is a finding. **A physiotherapist or
a sports doctor should read this table before a screen uses it.**

## When the plan is written again

`planCheck` in `maths/src/planProgress.ts` looks at the weeks that are over and returns at most one proposal: a reason,
and the answers to write the plan again with. **It only proposes.** The person accepts the new plan or keeps theirs, and
a proposal that was turned down stays away for 14 days.

| What it sees | What it proposes |
|---|---|
| The last two full weeks each had under 70% of their minutes done, with no illness or sore spot in either. | `behind`: a plan that starts from the average of those two weeks, and from the longest swim, ride and run of the last four weeks. |
| No session for 28 days, or two weeks in a row with an illness and no training. | `break`: a plan that starts from half of what was done before, with an easier first week. |
| A sore spot that stopped the same sport two weeks in a row. | `break`: the same answers with that sport in `careful`, so that it is held where it is and kept easy. Its longest session is the longest really done in four weeks, if that is shorter. |
| More done than planned, or a missed session. | Nothing. A plan never grows by itself, and a missed session is never made up. |

- **Weeks that don't count** toward `behind`: an easier week, a week with any race, and the weeks before the last main
  race. The two weeks it looks at can have an easier one between them.
- **A week is judged as it was shown.** Days off already made it smaller (`adjustWeek`), and the 70% is of that.
- **The start is never lower than half** of the last two weeks with training before the low ones, whatever the reason.
  Two weeks off would otherwise start someone fit from an hour a week. Half is what `adjustWeek` keeps after 14 to 27
  days off. With nothing at all done in four weeks, the longest sessions are halved too.
- **The start is never higher than the old plan's start**, so a new plan can only ask for the same or less at first.
- The new plan starts on the next Monday (today, on a Monday), and never in the easy weeks after a race. In a season it
  keeps the races still to come, and what an earlier triathlon gave them: some cross-training, and having raced before.
- In the last week of a plan there is nothing left to propose.

**Every number here is Compound's own choice, and none has a study behind it:** 70%, two weeks, 28 days, 14 days, the
half, and not growing a plan for extra work. `PLAN_PROGRESS` holds them. The one sourced rule they lean on is the long
run's: it grows from what was really done in the last four weeks. Halving the longest run after four weeks off is less
strict than that rule, which would have nothing to grow from.

**`PLAN_GENERATOR`** is the number of the rules that wrote a plan. A saved plan keeps its answers and this number, not
its weeks (`training-plan-saved.md`), so a change here that alters an existing plan's weeks must raise it.

## What it asks, and what each answer does

| Answer | What it changes |
|---|---|
| A race, or none | With none, the sports to train, and whether to build up or stay (the biggest week is then the usual one). |
| Race day and distance | The number of weeks and the table above. Under 12 weeks the taper is two weeks, not three. |
| A usual week, and the biggest that fits | Where the hours start and where they peak. The usual week can be given sport by sport (`usualBySport`), which is better: a sport already past its share stays there. |
| Longest swim, ride and run in the last 4 weeks | Where each starts. The run also sets how fast the long run may grow. |
| Long ride day, long run day, pool days, lifting days, rest days | Where sessions go. Race week ignores them, because it counts back from the race. |
| Finish or a time | A time adds a second hard session a week once the first part is over: a run in a triathlon plan. |
| Raced a triathlon before | The runs straight after a ride start later, in the last weeks before the race. |
| A sport that hurts | It stays at what is done now, and easy. The plan doesn't move those hours to another sport. |
| A week or more off | The first week is an easier one. |
| A weak sport (`weakSport`) | 5% of the week moves to it, taken from the others in proportion. |
| Sessions done every week anyway (`fixed`) | A run club, group ride or swim squad keeps its day and comes out of that sport's time. It is as long as the week has room for, easy in an easier week, and left out of a week with no room and of race week. A hard one uses up the week's hard share first. |

**In short:** the plan starts from what the person does now, grows a little each week, has an easier week every fourth week, keeps most training easy, keeps two lifting days, and cuts back over the last three weeks. Research backs the taper, the long-run limit, the easy share and the lifting. It does not settle how fast weekly hours should grow or how to split them, so those are Compound's own choices and the app must say so.

## Rules with a source

| Rule | What it rests on | Limits |
|---|---|---|
| A long run is at most 10% longer than the longest in the last 4 weeks. | [Frandsen 2025](https://doi.org/10.1136/bjsports-2024-109380): runs more than 10% past the longest of the prior 30 days had more overuse injuries (hazard ratio 1.64 for 10 to 30%). The week-to-week ratio showed no such link. | Observational, runners only. It measured distance; the plan uses minutes. |
| At least 88% of the time is easy in the first part, 84% in the second, and 78% in the last weeks and the taper. | [Sellés-Pérez 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6873141): 13 recreational men, 20 weeks to a half-Ironman at about 11.9 h a week. 88/10/2 in general training, then 84/4/11 or 78/19/3. Both groups improved and finished 2 seconds apart. | Small, men only, no group that trained mostly hard. |
| No claim that one way of sharing out hard work is best. | [Silva Oliveira 2024](https://doi.org/10.1007/s40279-024-02034-z): 17 studies, no difference in time trials. [Rosenblat 2025](https://doi.org/10.1007/s40279-024-02149-3) (not read in full): 348 athletes, none in time trials; recreational athletes may gain more VO2max from the pyramidal kind. | The plan uses the pyramidal kind. |
| Two lifting days a week through the plan. | The half-Ironman trial above lifted twice a week in both groups. [Luckin-Baldwin 2021](https://doi.org/10.1123/ijspp.2020-0170) (not read in full): 26 weeks of added strength work improved economy in long-distance triathletes. [Schumann 2021](https://doi.org/10.1007/s40279-021-01587-7): 43 studies, no loss of muscle or maximum strength from combining. | Explosive strength suffers a little, mainly when both are done in one session. |
| The best lifting day for legs is the one furthest from the long run, and at least two days before it. A hard run avoids that day and the one after where the week allows. | [Doma 2019](https://doi.org/10.1186/s40798-019-0195-y): running cost more for 24 to 48 hours after leg training. [de Carvalho e Silva 2022](https://doi.org/10.1186/s40798-022-00497-w): 19 studies, deficits seen from 30 minutes to 48 hours. | Doma tested ten men new to lifting; trained lifters may recover sooner. |
| Three weeks of taper, with 41 to 60% less training and the same sessions, hard ones included. | [Wang 2023](https://doi.org/10.1371/journal.pone.0282838): tapers up to 21 days, volume down 41 to 60%, intensity and frequency kept. | Mostly single sports, not long triathlon. |
| Lifting goes light two weeks out and stops in race week. | [Berryman 2020](https://doi.org/10.3390/sports9010001) (read about, not read in full): eight runners kept their running economy through four weeks without strength work. | Eight people and no control group. Weak. |
| Carbs: 3 to 5 g/kg on a rest or light day, 5 to 7 around an hour, 6 to 10 for one to three hours, 8 to 12 beyond four. | [Vitale 2019](https://doi.org/10.3390/nu11061289); the rest-day band is the ACSM's, as given in [Murray 2018](https://doi.org/10.1093/nutrit/nuy001). | Ranges for athletes in general, not a personal need. |

## Compound's own choices

No source settles these. Each must be listed under `ownChoices` in the method note.

- Weekly hours rise evenly from the person's usual week to their biggest week. Weeks 1 and 2 are the same.
- No week is over what the person said they have, or over what they do already where that is more. Each session is rounded
  to five minutes, and what that adds comes off the longest sessions that are neither the long ones nor fixed.
- Every fourth week is easier, at 65% of the hours. I found no trial that tests this pattern by itself.
- A triathlon's split heads for 25% swimming, 30% running and the rest riding (20, 30 and 50% for the full distance).
- At the start, the long ride is at most 40% of the week and the long run 30%. At the peak they are 35% and 25%. In a
  running plan the long run may be 40% of the week.
- For the 70.3 the long run stops at 2 hours and the long ride at 3.5 hours. The finishers in the trial averaged 2:01 and
  3:04 for those legs. The other distances' limits have no such figure behind them.
- Three parts before the taper: the last 6 weeks (4 for the short races, 8 for the full distance) are the race-specific
  ones, and what comes before is halved into a first and a second part. The trial had two parts, so the middle one's 84%
  is the trial's other group, not a tested step.
- **Weekly running grows by at most 10% of the first week's running, for each week that grows.** The time this leaves goes
  to riding. The 10% is the familiar rule of thumb, and no trial I found supports that exact figure.
- A swim is at most 75 minutes, another ride 90 and another run 70, with three of each at most (four runs in a running
  plan). A session under 20 minutes is dropped, not padded.
- The taper is a share of the biggest week as it was reached. A long run that started too low to reach its aim is not made
  longer in the taper.
- After a week or more off, the next week is an easier one. Nothing is made up. The 4-week rule alone would let someone back too fast after a gap.
- A short run straight after the long ride, never longer than the long run, every other full week of the second and last parts where there is time for it, to practice the change. It is practice, not a proven gain: [Walsh 2019](https://doi.org/10.3390/sports7050099) cites one training study, where it didn't improve the run.
- 40% of a hard session counts as hard. The rest is warming up, resting and cooling down.
- On a tight week, a hard ride and a hard run can share a day, so that the days around them stay easy.
- Every warning's threshold.

## What it doesn't do

- It gives no injury score, and doesn't promise to prevent injury.
- It does not read what was done by itself. `planCheck` is given it, and no screen does so yet.
- It diagnoses nothing. `adjustWeek` changes one week at a time and does not move the weeks after it.
- A swim workout is in minutes, not lengths of the pool.
- It does not yet take a threshold from logged sessions, or change one without a test. "Easy", "steady" and "hard" are by feel.
- It can't tell if someone is fit to start. It asks about chest pain, fainting and heart conditions, and sends them to a doctor.

## How it is checked

`contracts/fixtures/plan-parity.json` holds 54 made-up people: every distance under every profile and eight without a race, with their weeks, some
of their workouts, changed weeks and proposals, and the zones and settings. `npm run plan-parity` in `maths/` writes it, a
test there fails when it is out of date, and the Swift copy is held to it. Write it again only for a deliberate change.

`maths/test/planProgress.test.ts` tries 3,000 made-up plans and ways of following them, and checks that a proposal never
starts from more than the plan it replaces, and is not itself written again on its first day.

`maths/test/planHealth.test.ts` changes every week of every plan 12 times, with random sore spots, illnesses and days off,
and checks that it is never bigger or harder than planned, that a stopped sport has no session left, and that its
workouts can still be written.

`maths/test/planWorkout.test.ts` checks more than 10,000 workouts across every distance and profile: each is as long as its
session, each hard one stays within what the plan counted as hard, and each week stays within its hard share, tests
included.

`maths/test/trainingPlan.test.ts` writes plans for 4,000 made-up people at every distance, 2,000 more under settings changed
at random (many to values far outside their ranges), 1,000 seasons and 2,000 people without a race. It holds each to the rules: the long-run limit, the
easy share, the chosen days, the number of sessions, and the taper's cut (for plans that peak at five hours or more, with
a weekend race, a pool and no fixed sessions).

That proves the rules hold. It does not prove a plan is good: no coach has read one yet, and nobody has trained on one.

## Before a screen uses it

- The Swift copy, held to `contracts/fixtures/plan-parity.json`.
- The method note in `Compound/Components/Science/`, with the choices above listed as Compound's own.
- New optional Firestore documents for the answers and the sessions, with their rules. That is a backend change, and the
  owner's to approve.
- Swims from Apple Health, which the app doesn't read today.
- The lowest start it should accept. Today it writes a plan for anyone with 8 weeks, and warns when the long run or ride
  stays too short.

*The papers were read through automatic summaries of their full text, except those marked. Check an exact number against the
paper before it ships.*
