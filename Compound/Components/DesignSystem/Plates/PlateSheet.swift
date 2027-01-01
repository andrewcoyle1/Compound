//
//  PlateSheet.swift
//  Compound
//
//  A sheet in the plates style, and the small cards that are its choices.
//

import SwiftUI

/// A small card of a sheet: a symbol, what it does, and what it is now.
struct SheetTile: View {
    let title: LocalizedStringKey
    var detail: String?
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: symbol).plateFont(.action).frame(minHeight: 26)
                Spacer(minLength: Spacing.s)
                Text(title).plateFont(.detailStrong)
                if let detail {
                    Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary)
                }
            }
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .leading)
            .padding(PlateMetrics.padding)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
    }
}

struct SheetFrame<Content: View>: View {
    var detents: Set<PresentationDetent> = [.medium, .large]
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.xl)
                .padding(.bottom, Spacing.l)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        // Half a screen of accessibility text is a title and its buttons, with no room for the choices.
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : detents)
        .presentationDragIndicator(.visible)
    }
}
