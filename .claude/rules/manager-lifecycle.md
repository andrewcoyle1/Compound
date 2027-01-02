---
paths:
  - "Compound/Managers/**/*.swift"
  - "Compound/Root/**/*.swift"
---

# Manager rules

- A manager is `@MainActor @Observable`. It wraps a service protocol with a mock and a production version, or one or
  more sync engines (`CollectionSyncEngine`, `DocumentSyncEngine`). Give it only what it needs: not every manager has
  state, a sign-in or a `LogManager`.
- Presenters reach it through `CoreInteractor`, never directly.

## Where one is registered

1. `Compound/Root/Dependencies/Dependencies.swift`: declare it, create it in **each** of the `.mock`, `.dev` and
   `.prod` arms, and register it in the list at the end. `.mock` uses mock services only.
2. `Compound/Root/Dependencies/DevPreview.swift`: previews build their own container, so create and register it there
   too, on mocks.
3. `Compound/Root/RIBs/Core/CoreInteractor.swift`: a property, resolved from the container in `init`.
4. `CompoundUnitTests/Support/TestManagers.swift`: a way to build it with `enableLocalPersistence: false`.

Write a new manager key where the engine is created, not in `Keys.swift`. That file is gitignored, so a new constant
breaks every checkout until it is copied in by hand. Never change a key that has shipped: it names saved data.

## One that holds a user's data

- Start it in `CoreInteractor.logIn` with the other `async let` lines, and await it there.
- Stop it in `stopListeningBeforeAccountDeletion()` (`CoreInteractor+AccountDeletion.swift`), which both signing out and
  deleting the account call. A manager left out keeps the last person's data on screen for the next one.
- Make its collection engines with `keptLogs.collection(of:…)` in `Dependencies.swift`. They read nothing until
  `KeptLogs.open()` or `startListening()`, so never read a collection in a manager's `init`. Code that can run with no
  screen, such as an App Intent, awaits `openKeptLogs()` first.
- `DevPreview` signs its managers in by itself. Add the new one there.
- Its Firestore collection needs a rule, an index if it is queried, and a contract fixture. Rules and indexes change the
  backend, so ask the owner first.

## Saving

- A save is done once it is on the device. Never make the screen wait for the server; report a later refusal.
- A save merges, so a cleared field stays in Firestore unless the model adopts `ReplacesClearedFields`. `CLAUDE.md` says
  when to adopt it.

## Analytics

Name events `StepsMan_Import_Start`, `_Success`, `_Fail`, in a nested `enum Event: LoggableEvent`. Track the start and
the end of anything that can fail. Never put health figures, names or emails in the parameters.
