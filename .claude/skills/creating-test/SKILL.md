---
name: creating-test
description: Write unit tests for the SwiftUI app with Swift Testing, for a presenter, manager, model or rule. Use when asked for tests in CompoundUnitTests, or after writing code there.
---

# Writing a test

Tests are Swift Testing structs named `FooTests` or `FooPresenterTests`, in the folder of `CompoundUnitTests/` that
matches the code. XCTest is only for `CompoundUITests`.

```swift
import Testing
import Foundation
@testable import Compound

@MainActor
struct FooPresenterTests {

    private final class Interactor: SpyGlobalInteractor, FooInteractor {
        var items: [FooModel] = []
    }

    private final class Router: FooRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []

        func showBarView(delegate: BarDelegate) { shown.append("bar") }
    }

    @Test("Choosing an item opens it")
    func choosingAnItemOpensIt() {
        let router = Router()
        let presenter = FooPresenter(interactor: Interactor(), router: router)

        presenter.onItemPressed(.mock)

        #expect(router.shown == ["bar"])
    }
}
```

- **Presenters:** doubles as above, on `SpyGlobalInteractor` (`Support/TestDoubles.swift`), which records events, haptics
  and toasts.
- **Managers:** build them with `Support/TestManagers.swift`. A sync engine applies a write later, so assert through
  `await TestManagers.eventually { … }`, never with a sleep. A manager holds nothing until it has signed in.
- **A save that clears a field:** `TestManagers.collectionEngine(…, firestoreSaves: true)`. The plain mocks replace the
  whole document and hide the fault.
- **Calculations:** the expected value comes from `maths/` or `contracts/fixtures/`, not from running the Swift.
- **Time:** pass a date and a calendar in. Model mocks are built from `Date()`, so read one once and keep it.
- `try #require(…)` unwraps; `#expect(throws:)` checks an error; `@Test(arguments:)` replaces copied tests.
- Fix a fault by writing the test that fails first.
- Never skip, loosen or re-record a test to make it pass.

Run one suite with `-only-testing:CompoundUnitTests/FooPresenterTests`. A name that matches nothing still passes, so
check the count. See `docs/specs/swiftui/building.md`.
