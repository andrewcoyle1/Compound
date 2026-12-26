# One TypeScript copy of the maths

**Status: proposed on 26 Dec 2026, waiting for the owner.** Nothing here is built.

The figures exist twice today: in Dart (`app/packages/compound_maths` and `training_rules`, the
reference) and, for the ones the coach quotes, in `functions/coach-maths.js`. The React Native app
needs all of them. This proposal keeps it from adding a third copy.

## Proposal

- **Source:** a new `maths/` folder at the repository root, in strict TypeScript with no
  dependencies. It holds the port of `compound_maths` and `training_rules`. Nothing in it reads a
  clock or a time zone; dates are day keys, as now.
- **The app** imports the TypeScript directly, as it already does `contracts/`.
- **The functions** get `functions/coach-maths.js` generated from it, with the same exports, and
  checked in. A deploy uploads only `functions/`, so it cannot import from outside that folder. A
  script writes the file, and a CI check fails when it is out of date. That is how
  `functions/data/PrebuiltExercises.json` already works.
- **Sources:** `MethodInfo` is ported to `mobile/src/science/` with its citations, and tests check
  that each method it describes is one the app shows.

## How we know it is right

1. `maths/` runs every case in `contracts/fixtures/{coach,nutrition,progression,tracker,program}-parity.json`,
   within the millionth the Dart and JavaScript tests allow.
2. `functions/coach-maths.test.js` runs unchanged against the generated file.
3. The Dart tests not covered by a fixture are ported with the code they test.

Until the switch the Dart copy stays, held to the same fixtures. After it, one copy is left.

## Alternatives

| | For | Against |
|---|---|---|
| **Generate the functions' file (proposed)** | One source. The deploy and `release.yml` do not change | A generated file in the repository |
| Leave `functions/` alone; the app has its own TypeScript | The backend is not touched at all | Two copies for good, held together only by the fixture |
| The app imports `functions/coach-maths.js` | No generated file | It has only the coach's figures, is untyped, and ties the app to the backend's folder |

## What changes in the backend

One file, `functions/coach-maths.js`, is written by a script instead of by hand. The results do not
change. It reaches production with the next release after the merge, like any functions change.
