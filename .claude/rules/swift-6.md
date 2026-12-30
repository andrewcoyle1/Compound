---
paths:
  - "Compound/**/*.swift"
  - "CompoundUnitTests/**/*.swift"
  - "Shared/**/*.swift"
  - "WorkoutSessionActivity/**/*.swift"
---

# Swift 6 rules

**Concurrency**
- `@MainActor` belongs on presenters, managers, interactors, routers and other code that touches the UI. Leave it off
  pure computation and networking.
- Never use `Task.detached`, `DispatchQueue`, `DispatchSemaphore` or `DispatchGroup`. Use `nonisolated` functions to
  leave an actor.
- `@unchecked Sendable` and `@preconcurrency` need a comment that says why they are safe.
- Independent work runs with `async let`, or a `TaskGroup` when its size varies. `Task { }` is for starting async work
  from a synchronous method. Keep the task and cancel it when it can outlive its use.
- An actor's or a main-actor object's state can change at any `await`. Check it again afterwards.
- A view starts work with `.task { await presenter.… }`, which stops when the view goes.
- Sleep with `Task.sleep(for:)`, and never to wait for something else to finish.

**Style**
- One main type per file, named after it. Split a long presenter into `FooPresenter+Topic.swift`.
- `private` unless something else needs it. `// MARK: -` between sections.
- No force unwrap without a comment that gives the reason. No `= nil` on an optional `var`.
- Log through `LogManager`, never `print()`. No TODO comments.
- A type extension goes in `Compound/Extensions/X+EXT.swift`, not in a screen.
- Presenter methods say what happened: `onSavePressed`, `onViewAppear`. Manager methods say what they do.
- `swiftlint --strict` must stay clean. Fix what it reports; don't disable a rule.

**Views**
- Use native controls: `Button`, `Toggle`, `Menu`, `List`. Use the primitives and tokens in
  `Compound/Components/DesignSystem/`, never a literal color, size, spacing or animation.
- Remote images use `ImageLoaderView`. An image-only button has an accessibility label.
- `ForEach` uses stable ids, never indices of a list that changes. Search text with `localizedStandardContains`.
- Every string a person reads goes through `Localizable.xcstrings`, in US spelling, with its Spanish.
