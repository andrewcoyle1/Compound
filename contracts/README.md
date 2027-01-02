# contracts

Data shared between the SwiftUI app (`Compound/`), the React Native app (`mobile/`), the Cloud Functions
(`functions/`) and the deprecated Flutter app (`app/`), and the fixtures that pin it down.

| Folder | What | Read by |
|---|---|---|
| `firestore/` | The Firestore contract: one folder per model, `full`, `minimal` and `legacy-*` cases, plus `enums.json` | `CompoundUnitTests/Contracts/`, `mobile/src/models/contract.test.ts`, `compound_models/test/contract_test.dart` and the repositories' Firestore tests |
| `fixtures/` | Parity fixtures (`coach`, `nutrition`, `progression`, `tracker`, `program`, `progress`, `weekly-streak`, `short-food-day`, `short-night`, `warm-ups`, `plan`) and the program-import samples in `programs/` | `maths/`, the `*ParityTests` and program-import tests in `CompoundUnitTests/`, the program tests in `mobile/` and `functions/coach-maths.test.js`. Flutter's program-import tests read `programs/`; its parity tests read their own frozen copies in `app/packages/*/test/fixtures/` |
| `catalogue/` | The bundled exercises, workouts and mesocycles (`Prebuilt*.json`) | `Compound/SupportingFiles/Resources/` holds the SwiftUI app's copies, which must match. `training_library_repository` embeds them byte for byte; `functions/data/PrebuiltExercises.json` must stay an exact copy of `PrebuiltExercises.json` (`functions/coach.test.js` checks) |

## The shapes are frozen

Every client reads and writes the same Firestore documents, and Swift **silently drops** any document it
cannot decode. So a careless change loses a user's data without an error:

- Never rename or retype an existing field, and never make an optional field required.
- A new field must be optional, so an old client that does not know it still decodes the document.
- Keep the `legacy-*` cases: they are shapes the clients accept and may still hold.
- A change to a fixture is a change to the contract. Check it in all three clients' tests. A Swift
  model must re-encode `full` and `minimal` to exactly themselves, and its sample must set every field.

The parity fixtures were recorded from the Swift app. They hold `maths/`, the source of truth, and the Swift copy
to the same figures. Change an expected value only with a deliberate change to a calculation. For
`coach-parity.json`, run `npm run build` in `maths/`, then `node scripts/coach-parity-expected.mjs`,
which rewrites the values from the generated JavaScript. `plan-parity.json` was recorded from `maths/`: after a
deliberate change there, run `npm run plan-parity` in `maths/`.

See `docs/specs/flutter/firestore-contract.md` for the contract's rules.
