---
name: creating-component
description: Create a reusable SwiftUI view (card, row, chart, control) in the SwiftUI app. Use when asked for a component or shared UI element, not a whole screen.
---

# Creating a component

1. Look for one that exists: the primitives in `Compound/Components/DesignSystem/` and the table in `CLAUDE.md`, then
   `Compound/Components/Views/`. Extend it if it is close.
2. Choose where it goes. Used by one screen: in that screen's folder. Shared: `Compound/Components/Views/`, `Modals/`,
   `Images/` or `ViewModifiers/`. A new primitive or token goes in `DesignSystem/`, in a pull request of its own.
3. Write one file, named after the view.

Rules:
- Plain UI. Data comes in through `init` and actions go out through closures. No presenter, manager or `CoreInteractor`.
- `@State private` only for the UI itself, such as an animation or focus.
- Native controls inside, with design system tokens only. Never a literal color, font size, spacing or animation.
- Text that the caller writes is a `LocalizedStringKey`, or a `Text`, so that it is translated.
- It reads well in VoiceOver: combine the parts of one fact, label images, and say what a control does.
- It survives the largest accessibility text size, a long Spanish word and a missing value.

```swift
import SwiftUI

/// What it is, and when to use it in place of another.
struct FooCard: View {

    let title: LocalizedStringKey
    var detail: String?
    var onTap: (() -> Void)?

    var body: some View { … }
}

#Preview("Light") { FooCardPreview().preferredColorScheme(.light) }
#Preview("Dark") { FooCardPreview().preferredColorScheme(.dark) }
#Preview("Accessibility size") { FooCardPreview().dynamicTypeSize(.accessibility3) }
```

`FooCardPreview` is a private view that shows its states together: full, partial and empty.
