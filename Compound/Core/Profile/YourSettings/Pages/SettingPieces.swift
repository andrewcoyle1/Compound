//
//  SettingPieces.swift
//  Compound
//
//  What the settings screens with their own choices are built from.
//

import SwiftUI

struct SettingSection<Content: View>: View {
    let title: LocalizedStringKey
    var note: LocalizedStringKey?
    var method: MethodInfo?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text(title).plateFont(.title).accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.s)
                if let method { MethodInfoButton(method) }
            }
            .padding(.top, Spacing.s)
            content
            if let note { Text(note).plateFont(.note).foregroundStyle(.inkSecondary) }
        }
    }
}

/// One choice out of a few, all in sight.
struct SettingPicks<Option: Hashable>: View {
    let title: String
    var detail: String?
    let options: [Option]
    @Binding var selection: Option
    let name: (Option) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(verbatim: title).plateFont(.plateTitle)
            if let detail { Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary) }
            FlowLayout(spacing: Spacing.s) {
                ForEach(options, id: \.self) { option in
                    Button(name(option)) { selection = option }
                        .buttonStyle(PickStyle(isPicked: option == selection, isOnCanvas: false))
                        .accessibilityAddTraits(option == selection ? .isSelected : [])
                }
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .accessibilityElement(children: .contain)
    }
}

#Preview {
    @Previewable @State var picked = 15
    PlanPage(title: "Settings", subtitle: "") {
        SettingSection(title: "Behavior") {
            SettingPicks(title: "Myo-reps", options: [10, 15, 20], selection: $picked) { "\($0) s" }
        }
    }
}
