# One TypeScript copy of the maths

**Status: agreed with the owner and built on 26 Dec 2026.**

The figures existed twice: in Dart (`app/packages/compound_maths` and `training_rules`, the
reference) and, for the ones the coach quotes, in `functions/coach-maths.js`. The React Native app
needs all of them. Sharing one copy keeps it from adding a third.

## How it works

- **Source:** a new `maths/` folder at the repository root, in strict TypeScript with no
  dependencies. It holds the port of `compound_maths` and `training_rules`. Nothing in it reads a
  clock or a time zone; dates are day keys, as now.
- **The app** imports the TypeScript directly as `@maths`, as it already does `contracts/`.
- **The functions** get `functions/coach-maths.js` generated from it, with the same exports, and
  checked in. A deploy uploads only `functions/`, so it cannot import from outside that folder. A
  script writes the file (`npm run build` in `maths/`), and CI fails when it is out of date
  (`npm run check`). That is how
  `functions/data/PrebuiltExercises.json` already works.
- **Sources:** `MethodInfo` is ported to `mobile/src/science/` with its citations. A changed
  calculation needs its method note changed with it.

## How we know it is right

1. `maths/` runs every case in `contracts/fixtures/{coach,nutrition,progression}-parity.json`, within
   the millionth the Dart and JavaScript tests allow. The tracker and program fixtures cover
   `training_session` and `program_repository`, and come with those screens.
2. `functions/coach-maths.test.js` runs unchanged against the generated file.
3. The Dart tests not covered by a fixture are ported with the code they test.

Since 29 Dec 2026 a calculation is changed in `maths/` only (owner). The Dart copy is frozen with the
deprecated Flutter app, and tested against its own copy of the fixtures as they were that day.

## Alternatives

| | For | Against |
|---|---|---|
| **Generate the functions' file (chosen)** | One source. The deploy and `release.yml` do not change | A generated file in the repository |
| Leave `functions/` alone; the app has its own TypeScript | The backend is not touched at all | Two copies for good, held together only by the fixture |
| The app imports `functions/coach-maths.js` | No generated file | It has only the coach's figures, is untyped, and ties the app to the backend's folder |

## What changes in the backend

One file, `functions/coach-maths.js`, is written by a script instead of by hand. The results do not
change. It reaches production with the next release after the merge, like any functions change.
