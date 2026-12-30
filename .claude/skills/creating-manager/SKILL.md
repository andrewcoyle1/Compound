---
name: creating-manager
description: Create a manager in the SwiftUI app with a service protocol, mock and production services, and its registration. Use when asked for a new manager or service in Compound/Managers.
---

# Creating a manager

Check first that no manager already owns the data: `python3 scripts/codebase-map.py`, then the Managers table in
`docs/codebase-map.md`. Extending one is usually right.

Files, in `Compound/Managers/<Area>/Foo/`:

```
FooManager.swift
Models/
Services/FooService.swift, MockFooService.swift, FirebaseFooService.swift
```

Name the production service after what it wraps (`FirebaseFooService`), or `ProductionFooService` when that is nothing
in particular. One that only stores documents needs no service: give it a sync engine, as `StepsManager` has.

```swift
@MainActor
protocol FooService: Sendable {
    func fetchFoo(id: String) async throws -> FooModel
}

@MainActor
@Observable
class FooManager {
    private let service: FooService
    private let logger: LogManager?

    init(service: FooService, logger: LogManager? = nil) {
        self.service = service
        self.logger = logger
    }
}
```

- The mock is a class whose answers and errors a test can set. It never touches the network or Firebase.
- Register it in all four places in `.claude/rules/manager-lifecycle.md`. Previews crash when `DevPreview` is missed.
- If it holds a user's data, add it to sign-in and to `stopListeningBeforeAccountDeletion()`.
- Expose what screens need as methods on `CoreInteractor`, in `CoreInteractor+Topic.swift` when there are several.
- Write its tests with the `creating-test` skill: what it holds after sign-in, after sign-out, and after a failure.
