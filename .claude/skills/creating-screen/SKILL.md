---
name: creating-screen
description: Create a new screen in the SwiftUI app, with its View, Presenter, Interactor, Router and test. Use when asked for a new screen, page, sheet or step in Compound/.
---

# Creating a screen

1. Read the artboard the owner approved, and what the React Native screen does (`mobile/src/features/`,
   `docs/specs/react-native/parity.md`). Say so if either is missing.
2. Choose the folder: `Compound/Core/<Area>/<Foo>/`, beside the screens it belongs with. Read one of them first.
3. Write the four files below. The project's folders are synchronized, so Xcode picks them up.
4. Add `func showFooView(delegate:)` to the router protocol of the screen that opens it.
5. Write `FooPresenterTests` with the `creating-test` skill.

Leave the delegate out when the screen needs nothing from its caller.

## FooView.swift

```swift
import SwiftUI

struct FooDelegate {
    var itemId: String

    var eventParameters: [String: Any]? { ["foo_item_id": itemId] }
}

struct FooView: View {

    @State var presenter: FooPresenter
    let delegate: FooDelegate

    var body: some View {
        List {
            // Sections, from the design system's primitives
        }
        .navigationTitle("Foo")
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
    }
}

extension CoreBuilder {
    func fooView(router: AnyRouter, delegate: FooDelegate) -> some View {
        FooView(
            presenter: FooPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}

extension CoreRouter {
    func showFooView(delegate: FooDelegate) {
        router.showScreen(.push) { router in
            builder.fooView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.fooView(router: router, delegate: FooDelegate(itemId: "preview"))
    }
}
```

Add a preview for each state the screen can be in: empty, loading, failed, and full.

## FooPresenter.swift

```swift
import SwiftUI

@Observable
@MainActor
class FooPresenter {
    private let interactor: FooInteractor
    private let router: FooRouter

    init(interactor: FooInteractor, router: FooRouter) {
        self.interactor = interactor
        self.router = router
    }

    func onViewAppear(delegate: FooDelegate) {
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
    }

    func onViewDisappear(delegate: FooDelegate) {
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
    }

    enum Event: LoggableEvent {
        case onAppear(delegate: FooDelegate)
        case onDisappear(delegate: FooDelegate)

        var eventName: String {
            switch self {
            case .onAppear: return "FooView_Appear"
            case .onDisappear: return "FooView_Disappear"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let delegate), .onDisappear(let delegate): return delegate.eventParameters
            }
        }

        var type: LogType { .analytic }
    }
}
```

## FooInteractor.swift and FooRouter.swift

```swift
@MainActor
protocol FooInteractor: GlobalInteractor {
    // Only what this screen uses
}

extension CoreInteractor: FooInteractor { }
```

```swift
@MainActor
protocol FooRouter: GlobalRouter {
    // The screens this one opens
}

extension CoreRouter: FooRouter { }
```

## Done

It matches its artboard and the React Native app's behavior, works offline, its strings have their Spanish, its tests
pass and `swiftlint --strict` is clean. Check it in light and dark, and at an accessibility text size.
