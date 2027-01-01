# Notifications

What the SwiftUI app and `functions/` send, and the rules they keep. Reviewed and repaired in January 2027.

## From the server

Words are `loc-key`s from the app's string catalog (`RemotePushCopy` puts them there), so each phone reads them in its own
language. Somebody without a name has keys of their own, because a name is an argument and is never translated.

| Push | Opens | Switch in private settings |
|---|---|---|
| Like, comment, reply, mention | the workout, and its comments | `social_push_likes`, `_comments`, `_mentions` |
| New follower, request accepted | the person | `social_push_follows` |
| Follow request | the Notifications screen | `social_push_follows` |
| Nudge | Today | `social_push_nudges` |
| Something shared | what was shared | `social_push_shares` |
| Challenge finished, asked into one | the challenge, or the question | `social_push_challenges` |
| Asked into a group | the question, or the group on Social once joined | `social_push_challenges` |
| Streak reminder, "Your Week" | Training | `social_push_streak_reminder`, off until chosen |
| Weekly digest, Sunday evening | Social | `social_push_weekly_digest`, off until chosen |

- A push goes to every phone in `fcm_tokens`. Each phone adds its own at sign-in and removes it at sign-out. `fcm_token` is the
  last one, kept for the older apps.
- Somebody muted or blocked sends none, and raises no banner in the app.
- The digest skips a week in which nobody trained.

## From the phone

`LocalReminder.allIds` lists them; anything else pending is withdrawn at the next launch.

| Reminder | When | Left out |
|---|---|---|
| Meals | 8:00, 12:30 and 18:30, a week ahead, quietly | a meal already logged, the day off, a break |
| Weigh-in | the time picked, two weeks ahead | a day weighed, a week with enough, a break |
| Training | the days and moment picked ([training-habit.md](training-habit.md)) | during a workout, a day trained, a break |
| What you ate | once, when asked for in Habits | once a break from logging starts |
| Your break is over | the day a plan's break ends | |
| Your break is over | 9:00 on the day back from a break from training | training days picked |
| Rest over | the end of a rest | |
| Still training? | an hour after the last set, or after the start with none | |

- A break is either kind: from logging, which has no end until it is ended, or between blocks (`remindersQuietUntil`).
- Each of the first four has a switch in Notification Settings. One with nothing picked yet opens the page that picks it.
- Signing out withdraws all of them, clears what was delivered and takes the number off the icon.

## Left out on purpose

- **No come-back reminders** ("It's been three days"). The owner removed them on 1 Jan 2027. The stored switch,
  `push_come_back_reminders`, stays for the older apps.
- **Firebase installation IDs** in place of tokens: nothing needs it yet, and it has to be tried on a real phone.
