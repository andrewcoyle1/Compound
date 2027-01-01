# The 70.3 training plan

**Status, 1 Jan 2027:** the generator is `maths/src/trainingPlan.ts`, asked for by the owner. No screen uses it yet.

`trainingPlan(input)` works out every week to the race from someone's answers. It is fixed rules, not AI: the same answers
always give the same plan, and it works offline. When something changes, run it again from that day with the new answers.

## What it asks, and what each answer does

| Answer | What it changes |
|---|---|
| Race day | The number of weeks. Under 8 there is no plan. Under 12 the taper is two weeks instead of three. |
| A usual week, and the biggest that fits | Where the hours start and where they peak. |
| Longest swim, ride and run in the last 4 weeks | Where each starts. The run also sets how fast the long run may grow. |
| Long ride day, long run day, pool days, lifting days, rest days | Where sessions go. Race week ignores them, because it counts back from the race. |
| Finish or a time | A time adds one hard run a week in the race-ready part. |
| Raced a 70.3 before | The runs straight after a ride start later, in the last weeks before the race. |
| A sport that hurts | It stays at what is done now, and easy. The plan doesn't move those hours to another sport. |
| A week or more off | The first week is an easier one. |

**In short:** the plan starts from what the person does now, grows a little each week, has an easier week every fourth week, keeps most training easy, keeps two lifting days, and cuts back over the last three weeks. Research backs the taper, the long-run limit, the easy share and the lifting. It does not settle how fast weekly hours should grow or how to split them, so those are Compound's own choices and the app must say so.

## Rules with a source

| Rule | What it rests on | Limits |
|---|---|---|
| A long run is at most 10% longer than the longest in the last 4 weeks. | [Frandsen 2025](https://doi.org/10.1136/bjsports-2024-109380): runs more than 10% past the longest of the prior 30 days had more overuse injuries (hazard ratio 1.64 for 10 to 30%). The week-to-week ratio showed no such link. | Observational, runners only. It measured distance; the plan uses minutes. |
| At least 88% of the time is easy in the first part, and at least 78% in the race-ready part. | [Sellés-Pérez 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6873141): 13 recreational men, 20 weeks to a half-Ironman at about 11.9 h a week. 88/10/2 in general training, then 84/4/11 or 78/19/3. Both groups improved and finished 2 seconds apart. | Small, men only, no group that trained mostly hard. |
| No claim that one way of sharing out hard work is best. | [Silva Oliveira 2024](https://doi.org/10.1007/s40279-024-02034-z): 17 studies, no difference in time trials. [Rosenblat 2025](https://doi.org/10.1007/s40279-024-02149-3) (not read in full): 348 athletes, none in time trials; recreational athletes may gain more VO2max from the pyramidal kind. | The plan uses the pyramidal kind. |
| Two lifting days a week through the plan. | The half-Ironman trial above lifted twice a week in both groups. [Luckin-Baldwin 2021](https://doi.org/10.1123/ijspp.2020-0170) (not read in full): 26 weeks of added strength work improved economy in long-distance triathletes. [Schumann 2021](https://doi.org/10.1007/s40279-021-01587-7): 43 studies, no loss of muscle or maximum strength from combining. | Explosive strength suffers a little, mainly when both are done in one session. |
| The best lifting day for legs is the one furthest from the long run, and at least two days before it. A hard run avoids that day and the one after where the week allows. | [Doma 2019](https://doi.org/10.1186/s40798-019-0195-y): running cost more for 24 to 48 hours after leg training. [de Carvalho e Silva 2022](https://doi.org/10.1186/s40798-022-00497-w): 19 studies, deficits seen from 30 minutes to 48 hours. | Doma tested ten men new to lifting; trained lifters may recover sooner. |
| Three weeks of taper, with 41 to 60% less training and the same sessions, hard ones included. | [Wang 2023](https://doi.org/10.1371/journal.pone.0282838): tapers up to 21 days, volume down 41 to 60%, intensity and frequency kept. | Mostly single sports, not long triathlon. |
| Lifting goes light two weeks out and stops in race week. | [Berryman 2020](https://doi.org/10.3390/sports9010001) (read about, not read in full): eight runners kept their running economy through four weeks without strength work. | Eight people and no control group. Weak. |
| Carbs: 3 to 5 g/kg on a rest or light day, 5 to 7 around an hour, 6 to 10 for one to three hours, 8 to 12 beyond four. | [Vitale 2019](https://doi.org/10.3390/nu11061289); the rest-day band is the ACSM's, as given in [Murray 2018](https://doi.org/10.1093/nutrit/nuy001). | Ranges for athletes in general, not a personal need. |

## Compound's own choices

No source settles these. Each must be listed under `ownChoices` in the method note.

- Weekly hours rise evenly from the person's usual week to their biggest week. Weeks 1 and 2 are the same.
- Every fourth week is easier, at 65% of the hours. I found no trial that tests this pattern by itself.
- The split heads for 25% swimming, 30% running and the rest riding.
- At the start, the long ride is at most 40% of the week and the long run 30%. At the peak they are 35% and 25%.
- The long run stops at 2 hours and the long ride at 3.5 hours. The finishers in the trial averaged 2:01 and 3:04 for those legs.
- The race-ready part is the last 13 weeks, as in the trial.
- A swim is at most 75 minutes, another ride 90 and another run 70, with three of each at most. A session under 20 minutes is dropped, not padded.
- After a week or more off, the next week is an easier one. Nothing is made up. The 4-week rule alone would let someone back too fast after a gap.
- A short run straight after the long ride, every other full week in the race-ready part where there is time for it, to practice the change. It is practice, not a proven gain: [Walsh 2019](https://doi.org/10.3390/sports7050099) cites one training study, where it didn't improve the run.
- 40% of a hard session counts as hard. The rest is warming up, resting and cooling down.
- On a tight week, a hard ride and a hard run can share a day, so that the days around them stay easy.
- Every warning's threshold.

## What it doesn't do

- It gives no injury score, and doesn't promise to prevent injury.
- It sets no pace, heart-rate zone or power yet. "Easy", "steady" and "hard" are by feel.
- It can't tell if someone is fit to start. It asks about chest pain, fainting and heart conditions, and sends them to a doctor.

## How it is checked

`maths/test/trainingPlan.test.ts` writes plans for 4,000 made-up people and holds each one to the rules: the long-run limit,
the easy share, the chosen days, and the taper's cut (for plans that peak at five hours or more, with a weekend race).

## Before a screen uses it

- A parity fixture in `contracts/fixtures/` and the Swift copy.
- The method note in `Compound/Components/Science/`, with the choices above listed as Compound's own.
- New optional Firestore documents for the answers and the sessions, with their rules. That is a backend change, and the
  owner's to approve.
- Swims from Apple Health, which the app doesn't read today.
- The lowest start it should accept. Today it writes a plan for anyone with 8 weeks, and warns when the long run or ride
  stays too short.

*The papers were read through automatic summaries of their full text, except those marked. Check an exact number against the
paper before it ships.*
