# What's New and tips

People are told what changed after an update (owner, 2 Jan 2027). This says how to add a line, when it shows, and the same
for tips.

## Every change to the app adds its line

Each pull request that changes the app adds what changed to `Compound/SupportingFiles/Resources/WhatsNew.json`, in the same
pull request (owner, 2 Jan 2027: "ensure that changes from now on are added to the whats new list"). The workflow
`whats-new.yml` fails without one.

1. Find the newest version in the file. If that version is already in `main`, put a new one above it and raise
   `MARKETING_VERSION` to match, in all six places in the project: the middle number for something new, the last for
   fixes only.
2. Add the change to its `changes`. Keep the biggest first, because the sheet shows the first three.
3. Run `node scripts/check-whats-new.mjs`.

| Field | What goes in it |
|---|---|
| `id` | A short name of its own, never used before |
| `kind` | `big`: worth a picture. `small`: one line. `fix`: something that was wrong |
| `title` | What they can do now, in `en` and `es`. US spelling, 64 letters at most, no full stop |
| `short` | `big` only. For the banner: "A lighter day". 44 letters at most |
| `detail` | `big` only. Where it is and what it does, in one or two short sentences. 90 letters at most |
| `picture` | `big` only. `exercise:<name in the library>`, `symbol:<SF Symbol>`, or `drawing:` and a case of `WhatsNewPicture` |
| `opens` | Optional: `add-widget` or `social`. A new one is a case of `WhatsNewChange.Destination` |

Write for the person using the app: what they can do, named as the screen names it. "Search forgives a typo", not "Added
fuzzy matching". Leave out what is switched off, and add it when it is switched on.

**When nobody could notice** (a test, a refactor, a comment), write `What's New: none, <why>` in the pull request's
description. A change to the server, `docs/` or the other apps needs nothing.

**A release** is checked again, in the job `Cloud Functions unit tests`: the version is above `main`'s and has its notes.
`"changes": []` says that there is nothing to announce.

## When the banner shows

- On Today just above the week, under anything that asks a question. It opens the sheet.
- It goes for good once it is opened or closed, or a week after it was first shown.
- It waits while a workout is running. Somebody new never sees it.
- The sheet has three changes at most, counted over every version since the one they had. The rest are one line each behind
  "smaller changes", which opens every version. Settings, App, What's New opens the same page.
- Fixes alone bring no banner.
- It is a plain card: soft orange means done.

`WhatsNewManager` keeps the version they had on the phone (`whats_new`), after the yes to keeping data. Somebody with the yes
and no record had 1.3.0, the last version that kept none. The Mock scheme has no news: open a `WhatsNewMoment`.

## Tips

Three, with TipKit, in `Compound/Managers/Tips/`. The rule for each is a pure function in `TipRules`.

| Tip | Shows | Not for |
|---|---|---|
| A lighter day still counts | The day after a skipped workout, over "Not Feeling It?" | Somebody who has asked for a lighter day |
| Log this from your Home Screen | On a meal had three times or more | Somebody with the widget |
| Keep this one to yourself | Over "Friends See It", with every set done and a follower | Somebody who has kept one private |

- One a day at most. Gone for good after its close button, after using the thing, or after three showings.
- Never in the first week, during a set or over the keyboard. On Today it waits for the banner.
- **Nothing about tips leaves the phone**: no tip is tracked.
- To add one: a case of `AppTip`, a `Tip` with its own `isDue`, a rule with tests, and a `TipPlate` over the real button. The
  presenter sets `isDue`, and retires the tip when the thing is used.
