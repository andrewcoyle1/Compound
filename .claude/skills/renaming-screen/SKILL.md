---
name: renaming-screen
description: Rename a screen in the SwiftUI app across its files, routes and tests. Use when asked to rename a screen or its presenter in Compound/.
---

# Renaming a screen

1. Find every use first: `grep -rnE '\b(show)?Old(View|Presenter|Interactor|Router|Delegate)|\boldView\(' Compound CompoundUnitTests CompoundUITests`.
2. Move the folder and its files with `git mv`, so that history follows. Presenter splits (`OldPresenter+Topic.swift`)
   and the tests move too.
3. Rename the types, `oldView(` on `CoreBuilder` and `showOldView(` on `CoreRouter`, then each caller's router protocol,
   the test doubles, and `AppViewForUITesting.swift`.
4. **Ask before changing analytics names.** `"OldView_Appear"` is what past data is filed under, and renaming it splits
   the reports. Keep the old strings unless the owner says otherwise.
5. Leave stored values, `Keys` and accessibility identifiers alone, unless the UI tests change with them.
6. Repeat the search, build, and run the screen's tests.
