# Approved boards against the app

Checked on 30 December 2026 against `development` at `b83664d8`. Every approved iPhone board on the Today, Nutrition,
Training, New screens and Settings canvases was compared by its words with the app's strings, and each mismatch was
looked up in the code. This finds what is missing. It doesn't judge the look: the simulator pictures do that.

Not counted: iPad, the dark boards put off for later, the exercise art, subscribing (off for now), and boards that a
later choice replaced.

Tests: the full unit suite passed at `1289bef5`, 4,805 of 4,805. That commit is before the new food library
(PR 372) was merged in.

## A whole group is missing

- [x] **Runs and rides from Apple Health** in Past Workouts: the list, connecting, none yet, only you see them, a run
  saved by two apps, one changed or deleted in Health, and a lift the watch saved too. They are read from Health each
  time and never stored or uploaded.
- [ ] Runs that count toward the week's goal. This is a choice for the owner: the streak is saved with the account and
  the server reads it for the reminder, so counting runs would tell the server how many there were, and a second phone
  could count differently.
- [ ] Runs in Volume, Habits and a finished workout.

## Cases missing that need nothing new from Firebase

Nutrition
- [x] A meal photo taken with no signal, kept and read later (agreed on 30 December). It is read by itself while its
  screen is open, and otherwise when it is opened from Nutrition
- [x] A meal photo described before it is sent: an optional note and Estimate (owner, 2 Jan 2027). The note goes with the
  first request, waits with a photo that has no signal, and stays when the photo is taken again
- [x] The same meal logged twice: Nutrition asks, and the day keeps counting both until it is answered
- [x] A whole day in one quick add, and kilojoules in quick add and new food (built in PR 369)
- [x] A meal's wrong figures read from its label

Goal and diet
- [x] Your own numbers, calories only, a goal by a date, one bigger day, a break from losing, and a long way in stages.
  The bigger day, the break and own numbers are two new optional fields on the diet plan (`spells`, `isOwn`), which
  the older apps and the coach don't read: during a break they still show the usual target

Plans and workouts
- [x] Swaps used only at one gym, and swaps for one round. They are kept on the phone only, and the plan isn't changed
- [x] Ways to shorten a workout that runs too long
- [x] A plan says which muscles it leaves out, and Muscles suggests what fills a gap
- [x] An imported plan's guesses, shown to be checked. The note about percentages of a max is left out: the file reader
  doesn't keep them
- [x] A workout used by two plans says so before it is changed
- [x] A workout for someone who has never lifted, and a photo of a plan (read on the phone)

Fixing a finished workout
- [x] Pounds typed in a kilo gym, the same workout twice, one split in two, and putting back a deleted workout (for 30
  days, on the phone that deleted it: the account forgets it at once)
- [x] What a fix does to the next weight, to the week it counts in and to Strava's copy

Habits and endings
- [x] A reminder that stops once the week has enough, the day that is always missed, a weigh-in read from Health for a
  missed day, and a week that starts on Sunday (it follows the iPhone's own setting)
- [x] Something hurts, stopping a plan early, a break with one reminder, and a last workout that was deleted

Your own equipment
- [x] Broken today, a gym you visit once, a bag of your own plates, and a bar with no number
- [x] A machine marked in levels

First run and Settings
- [x] Only here to train, with food and weight off
- [x] Settings: Health sends nothing, Strava let go, a page of unsent work, settings that can't be read, changed on
  another device, free usernames, and what the coach may read
- [x] Something a friend no longer shares

## Missing, and each needs a new field, a new rule or a server change

The owner chose on 30 Dec 2026 to build only the ones without a server change.

- [x] Social: mute someone, and choose who is on the bar. Muting hides them inside the app; their notifications still
  arrive on the iPhone, because the server sends those
- [x] 1 Jan 2027 (owner): only people who follow each other are on the bar. Likes on comments, suggested strangers and
  follower counts are gone from the SwiftUI app; the stored fields and the older apps keep them. Mentions stay
- [x] Take your data out as files, and see your profile as a friend does
- [ ] Social: keep one workout to yourself, take a break, what is shared before you share, send your weights with a plan
- [ ] A coach answer that failed not using up a message
- [ ] Logging with no signal before the very first sign-in: there is no account yet for the logs to belong to

## Built more simply than drawn

- Volume has no by-muscle board and no "Lifts +3%", which has no published method behind it.
- Nutrients aren't measured against what you need: the app holds no published targets.
- The plate calculator has no weight ruler, and a new exercise has no photo.
- Pointing at a setting works on small copies of the screens, not on the live ones.
- A finished block can't be paused, and Steps has no goal button.
