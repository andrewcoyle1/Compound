---
paths:
  - "Compound/**/*.swift"
  - "CompoundUnitTests/**/*.swift"
  - "Shared/**/*.swift"
  - "WorkoutSessionActivity/**/*.swift"
---

# VIPER rules

Compound has one RIB, Core: `CoreInteractor`, `CoreRouter` and `CoreBuilder` in `Compound/Root/RIBs/Core/`. `CLAUDE.md`
describes the four files of a screen. These are the rules between them.

**Data flow:** View → Presenter → Interactor → Manager. Never skip a layer.

| Layer | Does | Never |
|---|---|---|
| View | Shows what the presenter holds, and calls its methods. `@State var presenter`; other `@State` is `private` and for the UI alone (focus, animation) | Holds logic in a button's closure, or reaches an interactor or manager |
| Presenter | `@Observable @MainActor class`. All the screen's logic and state. Tracks analytics through `interactor.trackEvent` | Reaches a manager, or keeps the delegate |
| Interactor | A protocol for the screen, which `CoreInteractor` implements. Reads and saves data, and may combine managers | Navigates, or decides what the screen shows |
| Router | A protocol for the screen, which `CoreRouter` implements. Navigation, alerts and dialogs | Reads data |

- A screen's protocols list only what that screen uses. Never declare a method that `CoreInteractor` or `CoreRouter`
  will not have.
- **Routes.** `showFooView` and `fooView` are defined once, at the bottom of `FooView.swift`, on `CoreRouter` and
  `CoreBuilder`. Search for `func showFooView` before writing one. `FooRouter.swift` holds only the protocol and the
  conformance.
- **Pages that share a presenter** share the first page's router, and a push goes straight after the page whose router
  asked. So push them with `location: .append`, and close one with `dismissLastScreen()`: `dismissScreen()` closes the
  first page too. A test's router can't see this, so walk three pages in a row in `PagesInARowUITests`.
- **Alerts** go through the router (`showAlert`, `showConfirmationDialog`, `showDiscardChangesDialog` in
  `GlobalRouter.swift`), so that a test can press their buttons. The title says what failed.
- **Delegates** carry data to a screen, and only what a manager cannot supply: a choice made in a flow, or a callback.
  `struct FooDelegate` is in the view's file. The view holds it and passes it to the presenter's methods. The
  presenter's `init` takes only `interactor` and `router`.
- **Components** are plain UI: data and closures come in, with no presenter and no manager. One used by a single screen
  lives in that screen's folder; a shared one in `Compound/Components/`.
- A small new screen can skip a layer that adds nothing. Don't restructure an old one while adding a feature.
