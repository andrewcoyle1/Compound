# The profile page

Andrew chose "On the Bar" on 2 Jan 2027, from four drawn options and a decision matrix.
The code is in `Compound/Core/Social/SocialProfile/`. Your own page and a friend's are the same screen.

## Your own page

- **The bar** holds every plate you have earned, with the newest in front (`PlateBar`). Tap one or swipe to bring it
  forward. The plates still to earn are dashed. Only you see your plates: a friend is never told how many you have.
- **Under it:** Edit, Share (the front plate as a picture) and the weekly goal. Settings is a named button.
- **Thirteen weeks** are stacks with one piece to a workout (`TrainingWeek`). Tap a week to read it, and tap its row to
  open its workouts. A week off on a break shows a moon.
- **Friends**, with Invite, and **What friends see**, which opens the real page with your own sessions.
- **Orange** appears only when something waits: a first workout, an account to keep what is logged, or a plate earned today.

## A friend's page

- It opens on their last workout, then their thirteen weeks. The orange button cheers today's workout, or sends a plan.
- Their weeks are loaded by date, not as their last thirty workouts, which left the older weeks of a frequent lifter empty.
- It shows nothing they kept private and nothing moderation has hidden. "What friends see" follows the same rules.
- The start of a friend's break isn't shared, so only the current week is marked as a break.

## Seeing it on sample data

Run the Mock scheme with one of `STARTSCREEN_PROFILE_OWN`, `_NEW`, `_GUEST`, `_PLATE`, `_BREAK`, `_YEARS`, `_AS_FRIEND`,
`_FRIEND`, `_AWAY`, `_WEEK` or `_CARD` (`ProfileMomentScreen`). iPad was not drawn.
