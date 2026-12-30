//
//  Marks.swift
//  Compound
//

import SwiftUI

/// The check on something done in training: black on soft orange. Its size is the font's.
struct DoneMark: View {
    var body: some View {
        Image(systemName: Symbol.success)
            .symbolRenderingMode(.palette)
            .foregroundStyle(.onDone, .doneMark)
    }
}

/// The sign for a warning: a black triangle on yellow. Words always go beside it.
struct WarningMark: View {
    var body: some View {
        Image(systemName: Symbol.warning)
            .foregroundStyle(.onWarning)
            .imageScale(.small)
            .padding(Spacing.xs)
            .background(.warning, in: .circle)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.l) {
        Label { Text("Goal Met") } icon: { DoneMark() }
        Label { Text("At Risk") } icon: { WarningMark() }
    }
    .padding()
}
