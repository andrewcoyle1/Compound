# Additions to Social

Owner, 1 Jan 2027: keep one workout private, take a break, a challenge with one shared target, named groups, the
shared bar when a workout ends, a friend's card led by their week, and asking before adding someone to a challenge.
This file grows with each part as it is built.

## One workout kept private

- **Where it is.** `users/{uid}/private_workouts/{session_id}`, which only its owner reads. It is never also in
  `workout_sessions`, and the rules refuse a copy there. The document is a whole `WorkoutSessionModel` with
  `is_kept_private: true`.
- **The app** sees one list. `KeptPrivateSessionService` joins the two places under the sync engine. It sends a save to
  the right one, and takes a workout across in one batch (`WorkoutMover`).
- **Never saved in public by mistake.** The choice is offered only once the server has answered for the private place
  (`canKeepWorkoutsPrivate`). A save that can't go there fails, and the workout stays on the phone. A copy from before
  it was kept private stays private: only `setKeptPrivate(false, …)` shares it again.
- **What it counts for.** Its author's week, streak and records. Not the friends' bar, a challenge or the weekly digest's
  figures for friends. It isn't sent to Strava, and has no web link.
- **Changing it later** can't take back what friends already saw. Its cheers go.
- **A limit.** Deleting a private workout leaves no mark, so a save from when it was public, still waiting on another
  phone, can bring it back as public.
- **Older versions of the app** don't read the private place, so they don't show its author these workouts.
- **Release order.** The rules and functions go live before any build with this reaches a phone.

## Taking a break

- **Where it is.** `training_breaks` in the private settings: every break, with its first day and the day back. Friends
  are told only the day back, in `users/{uid}/shared/status` (`away_until`), which whoever may see the person's workouts
  reads. Nothing holds a reason, and the app's statistics don't say that someone took one.
- **It ends by itself** on the day back. "I'm Back" ends it today. One that began today is removed.
- **The bar.** Someone away is off it with their goal. Their face stays, faded, with a moon, and opens "Tom is taking a
  break" with the date. Nothing beside the total says who is away (owner, 1 Jan 2027).
- **The streak.** A short week with a day of a break in it changes nothing and uses no spare. A week that meets the goal
  counts. `maths/src/weeklyStreak.ts` is the reference.
- **Quiet until then:** nudges (the server drops them), the training and streak reminders. Meals and weigh-ins
  go on. The training days start again from the day back, with nothing missed.
- **Training on a break** counts for its author. The page after the workout asks "Back already?".
- **"Cheer Tom On"** cheers their last workout.

## A friend's card

It leads with their week, "3rd of 4", and never with the weight.

## The bar when a workout ends

`FriendsBar` is on the page after the summary when at least one friend is on the bar: "Your plate is on: 9 of 16", and
who still has some to go. A workout kept private says only that the bar hasn't changed.

## A challenge together

- **Two kinds.** `kind: "together"` is one target between everyone. Without it, a challenge is a race, as every older one
  is, and as an older version of the app shows both. The server completes a shared one once, from the sum.
- **Asked first.** A challenge starts with only its owner in it. The others are in `invited_ids` until they say yes, and
  only they can move themselves. A no is kept in the private settings (`declined_invitations`), so nobody is told: the
  owner keeps seeing "asked". Older apps still add people outright, and the server turns that into asking.
- **No ranking.** The bar has a plate for each workout in its owner's color, and no count beside a name. The server keeps
  how many each person did and not in which order, so the plates take turns (`SharedBar.together`).
- **What is left** is set beside each person's weekly goal (`TogetherMaths`), and asks for no more than one workout a day.
- It names itself: "24 Together", or "8 in 2 weeks" for a race.
- Someone who leaves a shared challenge takes their plates with them.

## Groups

- **Where they are.** `groups/{id}`: a name, an owner, `member_ids` and `invited_ids`, eight people across both. Each
  member writes `groups/{id}/weeks/{uid}`: when they trained this week, and their goal. That is all the others learn.
- **A group widens nothing else.** Who can open whose workouts, and who can nudge whom, is as it was. A workout kept
  private isn't in the week.
- **The week is written** when a workout is finished (`putOnGroupBars`) and when Social loads, and only when it changed.
- **On Social** the name of what is on screen opens the others, once there is a group. The one on screen isn't kept
  between launches.
- **Leaving** tells nobody. A group passes to whoever has been in it longest when its owner leaves, and goes with its last
  member. A block between two people in one takes out the one blocked where the blocker owns it or they
  are only asked, else the blocker.
