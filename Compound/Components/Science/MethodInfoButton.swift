//
//  MethodInfoButton.swift
//  Compound
//
//  The ⓘ beside a calculated figure. Tapping it opens `MethodInfoSheet`: what the figure is, how it
//  is worked out, its limits, and the sources, each linking to its DOI.
//
//  The sheet is view state, not navigation, so the button presents it itself and any screen can
//  place one without routing: in a section header, beside a stat's title, or in a toolbar.
//

import SwiftUI

struct MethodInfoButton: View {
    let info: MethodInfo
    private let color: Color

    @State private var isPresented = false

    /// `color` is for a plate, where the ⓘ is as quiet as the words beside it.
    init(_ info: MethodInfo, color: Color = .accentColor) {
        self.info = info
        self.color = color
    }

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Image(systemName: Symbol.info)
                .iconSize(.small)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(color)
        .accessibilityLabel(Text("How \(Text(info.title)) is calculated"))
        .accessibilityHint(Text("Shows the method and its sources"))
        .sheet(isPresented: $isPresented) {
            MethodInfoSheet(info: info)
        }
    }
}

/// A section header with a method button at its trailing edge.
struct MethodInfoHeader: View {
    let title: LocalizedStringResource
    let info: MethodInfo

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Text(title)
            Spacer(minLength: Spacing.xs)
            MethodInfoButton(info)
                .textCase(nil)
        }
    }
}

struct MethodInfoSheet: View {
    let info: MethodInfo

    var body: some View {
        SheetFrame {
            Text(info.title).plateFont(.title).accessibilityAddTraits(.isHeader)
            Text(info.summary).plateFont(.body)
            if let formula = info.formula {
                part("Formula") {
                    Text(verbatim: formula).monospaced().textSelection(.enabled)
                }
            }
            if let limitations = info.limitations {
                part("Limitations") { Text(limitations) }
            }
            if let ownChoices = info.ownChoices {
                part("Compound's own choices") { Text(ownChoices) }
            }
            if !info.citations.isEmpty {
                PlateRows(title: String(localized: "Sources")) {
                    ForEach(info.citations) { citation in
                        CitationRow(citation: citation)
                    }
                }
            }
        }
    }

    private func part(_ title: LocalizedStringKey, @ViewBuilder text: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
            text().plateFont(.detail)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}

struct CitationRow: View {
    let citation: Citation

    var body: some View {
        if let link = citation.link {
            Link(destination: link) {
                content
            }
            .accessibilityHint(Text("Opens the source"))
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: citation.reference)
                .plateFont(.detail)
                .foregroundStyle(.inkPrimary)
            if !citation.isPeerReviewed {
                Text("Not peer reviewed")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
            if let linkText = citation.linkText {
                Text(verbatim: linkText)
                    .plateFont(.noteStrong)
                    .foregroundStyle(.tint)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

#Preview {
    MethodInfoSheet(info: MethodInfo(
        id: "preview",
        title: "Resting energy",
        summary: "Estimated with the Mifflin-St Jeor equation.",
        formula: "RMR = 10·W + 6.25·H − 5·A + s",
        limitations: "About three in four people fall within 10% of a measured value.",
        citations: [.mifflin1990, .frankenfield2005]
    ))
}
