# What counts as a real change in lifts, tape and steps

1 January 2027. Research and a recommendation. Nothing here is built: `maths/` and the app's verdicts change only
after the owner picks.

## The answer

Progress can judge lifts, most tape measurements and steps. It should not judge body fat or the shoulder and bust
measurements, because no usable source was found for them.

The rule Progress already uses for weight, a change bigger than 1.28 × the error of the difference, sits inside the
range published for judging one athlete, so it can stay. What has to change is what goes into it. Comparing the first
workout with the last is too weak for lifts, even with a published error.

| Figure | Compare | Error to use | Smallest change called real |
|---|---|---|---|
| A lift (estimated 1RM) | Mean of the last three workouts with the mean of the first three, from six workouts up | The larger of 4.2% and the lift's own scatter | 4.4% at best, about 6% for a typical log, about 10% for an erratic one |
| Waist, hips | First with last; means of three from six readings up | 1.2 cm, 1.1 cm, or its own scatter if larger | 2.2 cm, 2.0 cm between two readings |
| Neck, chest, arms, forearms, wrists, thighs, calves, ankles | Same | The [table below](#tape-measurements) | 0.9 to 2.7 cm between two readings |
| Steps | This range's daily mean with the range before | The person's own scatter from week to week | For 8,000 a day: about 1,200 to 1,800 over 4 weeks, 650 to 950 over 3 months |
| Shoulders, bust, body fat | Show the change | None found | No verdict |

The step figures assume days that swing by 42 to 53% and are only slightly alike from one to the next.

"Real" means bigger than normal wobble. It does not mean large, useful or caused by anything.

## How sure is sure enough

The published thresholds for one person disagree, and the choice between them is a judgment, not a finding.

- [Hopkins 2000](https://doi.org/10.2165/00007256-200030010-00001) argues that 95% is too strict for decisions about one
  athlete. He suggests 1.5 to 2.0 times the typical error, which is the standard deviation of one person's repeated
  measurements. He puts the odds of a real change there at about 6 to 1 and 12 to 1.
- [Ulijaszek 1999](https://doi.org/10.1017/S0007114599001348) uses the strict version for body measurements: a change
  above 2 × √2 × the error, which error alone exceeds about 5% of the time.
- [Swinton 2018](https://doi.org/10.3389/fnut.2018.00041) gives the same formula with a multiplier to choose, works its
  examples at 50% and 75%, and warns against treating the line as a fact about the person.

Compound's rule works out at 1.28 × √2 = 1.81 typical errors, inside Hopkins's range. Its cost is that one unchanged
figure in five is called moved, up or down. At 1.96 it is one in twenty, but far more real progress is called level.

**Recommendation:** keep 1.28 for the verdict beside each figure, and use 1.96 for anything Compound picks out as a
headline, such as Worth a Look. Picking the biggest of many figures finds the biggest wobble. In a simulation of ten
lifts where none had changed, at least one was called *up* 70% of the time at 1.28 and 30% at 1.96.

## Lifts

**In a lab, the same person's max varies by about 2 to 4% between days.** The best single figure is from
[Grgic 2020](https://doi.org/10.1186/s40798-020-00260-z), a review of 32 studies and 1,595 people: the median
coefficient of variation was 4.2%, and 3.3% in people who had trained before. Single studies ran from 0.5 to 12.1%.
In trained lifters, [Mitter 2022](https://doi.org/10.1371/journal.pone.0268074) found 1.8% for the bench press a week
apart. [Micke 2025](https://doi.org/10.52082/jssm.2025.303) tested 14 men five times and gives minimal detectable
changes of 10.0 kg for the squat and 5.6 kg for the bench. That is an error of about 3.7% and 2.9% [derived from their
mean lift and body weight].

**An estimated max adds the wobble in reps.** Mitter's lifters varied by 0.7 reps at 80% of their max and 1.1 at 70%.
Put through Epley's formula with the 1.8% above, that is 2.6 to 3.2% [derived]. This assumes every set goes to failure.
People also misjudge how many reps they had left, by about one on average, with wide differences between people
([Halperin 2021](https://doi.org/10.1007/s40279-021-01559-x) (not read in full)).

**In real app logs the scatter is about three times larger.**
[Berglind 2026](https://doi.org/10.21203/rs.3.rs-11862287/v1), a preprint by researchers using 12,240 StrengthLog users,
took each week's best Epley estimate from sets of 1 to 10 reps, which is close to what Compound computes. The scatter
around each person's own curve was about 10% for the bench, 13% for the deadlift and 14% for the squat. Those figures are
too high to use as the error, because they include real ups and downs over two years and sets stopped well short of
failure. They do show that a lab figure alone is too low. For scale, the same study's men gained about 12 to 15% in their
first year.

**The nearest test of sets stopped short of failure agrees with the lab figure.** When 15 young novices twice worked up to a
load that left one rep in reserve, the load varied by 2.7 to 5.7% for the deadlift and 3.8 to 6.2% for the bench
([Lovegrove 2021](https://doi.org/10.1519/JSC.0000000000003952) (not read in full)).

**No published error was found for exactly what Compound shows:** the best estimated max of an ordinary workout. So the rule takes the published 4.2% as a floor and lets the person's own log raise it.

### The rule

```
x_i   = ln(best estimated 1RM of workout i), i = 1…n in the range, n ≥ 6
own   = √( Σ (x_i+1 − x_i)² / (2·(n − 1)) )
s     = max(0.042, own)
change = mean(last 3 x) − mean(first 3 x)
moved when |change| > 1.28 · s · √(2/3)
```

`own` comes from neighboring workouts, so steady progress hardly raises it. Hopkins recommends consecutive pairs for the
same reason, and the statistic is an old one
([von Neumann 1941](https://doi.org/10.1214/aoms/1177731746) (not read in full)).

Simulated share of 12-workout logs called moved (40,000 runs each, normal errors):

| True scatter | True change | First against last, 4.2% error | The rule above |
|---|---|---|---|
| 4.2% | none | 20% | 17% |
| 6% | none | **36%** | 22% |
| 10% | none | **60%** | 24% |
| 4.2% | +8% | 53% | 70% |
| 6% | +8% | 52% up, 3% down | 53% up, 1% down |
| 10% | +8% | 51% up, 14% down | 34% up, 2% down |
| 6%, good and bad spells | none | 36% | **38%** |

The last row is the rule's weak point. When good and bad spells last several workouts, neighbors look alike and the
scatter is underestimated.

### What it means on screen

- **The change shown must be the change judged.** Show the difference between the two means. Today the app shows last
  minus first, so a lift could read "+6 kg" and "level", or the reverse.
- **Fewer than six workouts reads "not enough yet".** A lift trained once a week gets no verdict at 4 weeks.
- **Bodyweight exercises counted in reps** have only Mitter's figures to lean on: about 9% of the reps at 70 to 80% of
  max, or 0.7 to 1.1 reps. Use the same rule on reps with an error of 9% and never under 1 rep. Carrying that over to
  push-ups and pull-ups is a guess.

## Tape measurements

**Trained hands repeat a measurement to within 2 to 10 mm.**
[Nácher-Fernández 2026](https://doi.org/10.1080/15502783.2026.2724094) is the only source found that covers most of
Compound's sites: two expert measurers, 264 young adults, repeats in one session.
[Ulijaszek 1999](https://doi.org/10.1017/S0007114599001348) pools older studies at 2.6 mm for the arm, 3.1 mm for the
calf, and 13 mm for both the waist and hips. In a national survey,
[Nel 2024](https://doi.org/10.1038/s41430-024-01449-1) found 13 mm for the waist and 8 mm for the calf.

**People measuring themselves do worse.** [Barrios 2016](https://doi.org/10.1186/s12874-016-0150-2) is the only study
found of this, in 41 women. With a proper tape their error was 7 mm at the waist, 6 mm at the hips and 4 mm at the neck,
which is 1.3, 1.25 and 1.9 times the technicians'. At home with a printed paper tape the waist error was 19 mm.

**Time of day adds more.** In 40 trained women measured in the morning and again about 9.5 hours later, the error between
the two was 9 mm at the waist and hips, 7 mm at mid-thigh, and 3 mm at the arm and calf
([Bradley O'Connor 2026](https://doi.org/10.1017/S0007114525106181)).

| Site | Error (cm) | Where it comes from | Real between two readings (cm) | At 1.96 |
|---|---|---|---|---|
| Waist | 1.2 | Barrios and Bradley O'Connor combined [derived] | 2.2 | 3.3 |
| Hips | 1.1 | Same [derived] | 2.0 | 3.0 |
| Neck | 0.7 | Nácher-Fernández 0.72, which is above Barrios at home (0.6) | 1.3 | 1.9 |
| Chest | 1.5 | Nácher-Fernández 0.99 × 1.5 | 2.7 | 4.1 |
| Upper arm | 0.6 | 0.40 × 1.5 | 1.1 | 1.7 |
| Forearm, wrist | 0.5 | 0.32 × 1.5 | 0.9 | 1.3 |
| Thigh | 1.2 | 0.81 × 1.5, mid-thigh | 2.2 | 3.4 |
| Calf | 0.85 | 0.57 × 1.5 | 1.5 | 2.4 |
| Ankle | 0.55 | 0.36 × 1.5 | 1.0 | 1.5 |
| Shoulders, bust | none | No source found | No verdict | |

The × 1.5 is Compound's own choice, the average of Barrios's three ratios. Where the paper gives a left and a right, the
larger is used. The waist figure agrees with the two pooled or survey values of 1.3 cm, which were not used to set it.
A review of nine waist studies found errors from 0.7 to 9.2 cm and concluded that a 5% change may be detectable in one
person but 3% may not ([Verweij 2012](https://doi.org/10.1017/S1368980012002741)).

### The rule

```
fewer than 6 readings:  change = last − first;  moved when |change| > 1.28 · √2 · s_site
6 or more:              the lift rule in centimeters, with s = max(s_site, own)
```

Measuring twice and averaging would cut the part of the error that comes from the tape. That is a cheap improvement for
the "measure in one go" screen later.

## Body fat

**Show the change with no verdict.** Compound stores a percentage that may be a guess by eye or a reading from a scale,
and they don't share an error.

- **By eye:** no study was found of how well people repeat their own estimate.
- **Scales:** [Siedler 2022](https://doi.org/10.1017/S0007114522003749) tested 15 devices, but with two readings back to
  back, which says nothing about one day against another. Lab impedance machines, fasted, one to two days apart, were off
  by 1.1 to 1.2 percentage points ([Velasquez 2026](https://doi.org/10.1017/S0007114526107752)). That would need a change
  of about 2 points, and a bathroom scale after breakfast is likely worse.

## Steps

**Here the person's own log is a better source than any paper,** because the app has nearly every day. Studies are needed
only to check that the margins are sensible.

**One day says little.** Daily steps swing by about 40 to 50% of the person's mean.
[El Fatouhi 2021](https://doi.org/10.2196/25385) measured 53% over 30 days in 26,935 people with trackers.
[Yao 2021](https://doi.org/10.1038/s41598-021-89141-3), with 212,048 people, implies about 42% for iPhones, and
[Clemes 2008](https://doi.org/10.1249/mss.0b013e318177eb96) about 38% for 212 adults with pedometers [both derived].
No published threshold was found for a real change in a healthy adult's daily steps.

### The rule

```
Split each range into weeks; keep weeks with at least 4 days of steps; need 4 such weeks on each side.
A, B  = the weekly means in this range and in the one before
moved when |mean(B) − mean(A)| > t · √( var(A)/n_A + var(B)/n_B )
t     = two-sided 80% value on n_A + n_B − 2 degrees of freedom (1.44 for 4 + 4 weeks, 1.32 for 13 + 13)
```

Weeks are used instead of days because busy days cluster and weekends differ. In a simulation where nothing changed,
counting days as independent called 30 to 40% of ranges moved once neighboring days were alike. Weekly means stayed at
20 to 23%. Yao recommends four days as the least for judging a week from a phone.

The means shown must come from the same weeks. Today the app asks only for a quarter of the days on each side.

### Limits that matter

- **The device can move the figure.** iPhones counted 12% fewer steps than a worn pedometer, and the gap was wider for
  people who carried the phone less ([Amagasa 2019](https://doi.org/10.2196/10418)). Starting to wear a watch can look
  like walking more.
- **Seasons are real but not progress.** UK adults walked 12% less in winter than in summer
  ([Hamilton 2008](https://doi.org/10.1080/03014460801908058)). A 3-month verdict will often catch this.
- **Over a year, small changes pass.** Whether 300 steps a day is worth saying is a product question, not a statistical one.

## Compound's own choices

None of these is a research finding, and the method note has to say so.

- The 80% range (1.28), and 1.96 for headlines.
- Using 4.2% as the floor for every lift. The review covers many lifts, but the deadlift's was not found in it.
- Three workouts at each end, and six as the least.
- Letting the person's own scatter raise the error but never lower it.
- The × 1.5 for measuring yourself, except at the waist, hips and neck.
- 9% and 1 rep for bodyweight exercises.
- Four weeks on each side for steps, and weekly means.

## Draft method note

For `MethodInfo.realChange`, once the rule is chosen.

> **Summary.** Your lifts, measurements and steps wobble even when nothing has changed. Compound says one really moved only
> when the change is bigger than that wobble. For lifts it compares your first three workouts with your last three, and for
> steps it compares whole weeks. The wobble comes from published studies, and from your own log when yours is larger.
>
> **Limits.** About one unchanged figure in five will still be called moved, and more if your good and bad spells last for
> weeks. A real but small change will often be called level. Stopping further from failure than usual looks like a weaker
> lift. Measure at the same time of day, with the same tape. A new watch or a change of season can move your steps.
>
> **Citations.** Hopkins 2000, Grgic 2020, Mitter 2022, Nácher-Fernández 2026, Barrios 2016, Bradley O'Connor 2026.

## If this is chosen

1. `maths/src/realChange.ts` gets the three rules, with cases added to `contracts/fixtures/progress-parity.json` on purpose.
2. `RealChange.swift` mirrors them, and `ProgressReader` sets the verdict and shows the change that was judged.
3. The method note, its citations and `docs/specs/adaptive-expenditure.md` §3.8 change together. §3.8 says these figures
   have no published noise in the app, which would no longer be true.
4. Replay the rule on a real log first. If most lifts come out level over 3 months, the floor is not the problem: the log's
   own scatter is, and asking for reps in reserve would help more than a looser rule.

## Coverage

The papers came as an automatic summary of their full text, not the text itself, so check an exact number against the
paper before it goes into code. Nácher-Fernández and Barrios matter most, because the tape table rests on them. Nothing
was found for a true deadlift max, self-measured limbs, shoulders, bust, or body fat by eye;
that is not proof that no study exists.

Free in PubMed Central: [Grgic 2020](https://pmc.ncbi.nlm.nih.gov/articles/PMC7367986/),
[Mitter 2022](https://pmc.ncbi.nlm.nih.gov/articles/PMC9070879/),
[Barrios 2016](https://pmc.ncbi.nlm.nih.gov/articles/PMC4855335/),
[Nácher-Fernández 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC13591961/),
[Swinton 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC5985399/),
[Yao 2021](https://pmc.ncbi.nlm.nih.gov/articles/PMC8100112/),
[El Fatouhi 2021](https://pmc.ncbi.nlm.nih.gov/articles/PMC8085744/),
[Amagasa 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6329418/).
