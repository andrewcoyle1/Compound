//
//  BlockDoneCard.swift
//  Compound
//

import SwiftUI

/// A block that is done and waits for what comes next: where it is said, there is one way on, to its screen.
struct BlockDoneCard: View {
    let ended: EndedBlock
    /// "Build is done", or what just happened.
    var title: String?
    let action: () -> Void

    private var name: String { ended.isPlanDone ? ended.macrocycle.name : ended.block.name }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: title ?? String(localized: "\(name) is done")).plateFont(.title)
                    Text(verbatim: BlockWords.workouts(ended.block)).plateFont(.detail).foregroundStyle(PlateSurface.picked.softInk)
                }
                LoadedBar(plates: LoadedBar.Plate.plates(of: ended.block), height: 110)
                    // In dark the picked card is white, and the dark colors' bar is lost on it.
                    .environment(\.colorScheme, .light)
                HStack(spacing: Spacing.s) {
                    Text(verbatim: next).plateFont(.detailStrong).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: Symbol.nextField).plateFont(.plateTitle)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface(.picked)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the block, and what can come next")
    }

    private var next: String {
        guard let next = ended.next else { return String(localized: "Pick what comes next") }
        return String(localized: "Next: \(next.name), when you're ready")
    }
}
