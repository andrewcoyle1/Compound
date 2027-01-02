# Little wins

Sounds, vibration and motion for the moments that deserve them (owner, 2 Jan 2027: "increase the little dopamine hits
throughout the app"). The owner picked the sound, **Sparkle**: small bells over a soft mallet, at the higher pitch and the
medium softness.

## The moments

| Moment | `LittleWin` | What moves | When |
|---|---|---|---|
| A set is logged | `setLogged(inARow:)` | Its tile squashes and springs back | Each one a step higher, up to the fourth |
| An exercise is done | `exerciseDone` | A collar goes on after its tiles | Its last set, in place of the set's sound |
| A record | `record` | The figure pops over a yellow "Best yet, up 2.5 kg" | In place of either, when a set beats every earlier workout and this one so far |
| A rest is over | `restOver` | Nothing | By the workout's own two rest settings |
| A workout is finished | `workoutFinished` | The total pops | On finishing |
| Its plate goes on the week | `workoutOnWeek` | The plate slides on | After the summary |
| The week is full | `weekDone` | A collar, then every plate jumps, and the app's plate hops in | The one that gets to the goal, not the next |
| A plate for the rack | `rackPlate` | The plate drops and spins until it lies flat | A weeks milestone, and a finished block the first time its end is seen |
| A challenge is over | `challengeFinished` | The same | Once, for everyone who trained in it: a full bar together, or a race that has ended |
| Food is logged | `mealLogged` | Today's plate fills | A new meal. Copying a whole day, or changing a meal, is a plain success |
| Protein or steps reached | `targetReached` | Protein's bar pops | Once a day for each, while Today is on screen |
| A weigh-in | `weighIn` | Nothing | The same whatever the scale says |
| Part of the way to a goal weight | `goalPart` | A plate on Today, until closed or the day ends | See below |
| A cheer is sent | `cheer` | The button pops | Once for "cheer everyone" |

## Rules

- **Never for eating less, hitting calories or a lower weight.** There is no "day done" moment either, because the day's
  checklist needs calories on target.
- **One big moment at a time.** A record replaces the exercise's end, which replaces the set. Today waits a second, so that
  the meal or the weigh-in that brought a win is heard first.
- **Sounds mix with music and follow the silent switch** (`AVAudioSession` `.ambient`).
- **Nothing waits** for a sound or a motion. With Reduce Motion nothing moves; the sound and the taps stay.
- **Plates, not confetti.** Yellow is a record's, soft orange is done.
- **Two switches** in Settings, App: Sounds and Vibration. They are kept on the phone, and both start on. Vibration is for
  every tap in the app. The rest's sound and vibration keep their own settings as well; Vibration off silences both.
- What plays once (a block, a challenge, a day's protein) is kept on the phone by `WinsTold`, so another phone may play it
  again.

## Parts of the way to a goal weight

At a quarter, half and three quarters, losing or gaining (`GoalPart`).

- Measured on the trend weight as it reads that day, never on one weigh-in.
- Each is told once. Going back is never mentioned.
- Nothing where weight is hidden, food and weight are off, or the goal is to hold a weight. Reaching the goal has its own
  screen.
- It isn't a plate for the rack.
- **Compound's own choices, not findings:** the three parts; no parts for a way under 2 kg; and nothing for someone more than
  1.25 times faster than the pace they picked.
- A 2025 review of 38 studies linked using diet and fitness apps with disordered eating in young adults, and could not say
  that one causes the other ([Body Image](https://pubmed.ncbi.nlm.nih.gov/39671845/)). That is why these rules are careful. We
  found no trial of weight milestones.

## Changing one

- **A sound:** change `scripts/reward-sounds/make.py` and run it. It writes the files in
  `Compound/SupportingFiles/Resources/Sounds/`. They are ours: no licensed sounds.
- **Its taps** are in `LittleWin.taps` and fall on the notes, so change both together. `SpinningPlate.touches` is shared by the
  spin, its sound and its taps.
- **A new moment** is a case of `LittleWin`. A presenter calls `interactor.celebrate(_:)`; in a test, read `celebrated` on
  `SpyGlobalInteractor`.
