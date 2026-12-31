//
//  CoachConsentView.swift
//  Compound
//
//  Apple's guideline 5.1.2(i): say what is shared and with whom, and ask, before any of it is.
//

import SwiftUI

struct CoachConsentView: View {

    let isSaving: Bool
    let onAllow: () -> Void
    let onDecline: () -> Void

    private let reads: [(title: LocalizedStringKey, symbol: String)] = [
        ("Workouts, plans and notes", Symbol.workout),
        ("Meals, foods and nutrition targets", Symbol.meal),
        ("Weight, measurements and goals", Symbol.scaleWeight),
        ("Steps from Apple Health", Symbol.steps)
    ]
    private let neverReads: [(title: LocalizedStringKey, symbol: String)] = [
        ("Progress photos", Symbol.camera),
        ("Strava activities", Symbol.cardio),
        ("People you follow", Symbol.friends)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Before You Ask")
                        .plateFont(.title)
                        .accessibilityAddTraits(.isHeader)
                    Text("To answer, the coach reads your data in Compound and sends what each question needs to Google's Gemini model, running in the EU through Google Cloud.")
                        .plateFont(.detail)
                        .foregroundStyle(.inkSecondary)
                }
                section("What It Reads") {
                    PlateGrid {
                        ForEach(Array(reads.enumerated()), id: \.offset) { index, item in
                            tile(item.title, symbol: item.symbol, surface: .surface).settles(index)
                        }
                    }
                }
                section("What It Never Reads") {
                    PlateGrid(columns: 3) {
                        ForEach(Array(neverReads.enumerated()), id: \.offset) { index, item in
                            tile(item.title, symbol: item.symbol, surface: .missing).settles(index + reads.count)
                        }
                    }
                }
                Text("Google doesn't use your data to train its models. Your chats are saved so you can come back to them, and you can delete them, or withdraw this permission, from Settings at any time. The coach can make mistakes and isn't medical advice.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
            .padding()
        }
        .background(.canvas)
        .footActions {
            Button(action: onAllow) {
                Label(isSaving ? "Saving…" : "Allow and Continue", systemImage: Symbol.selected)
            }
            .buttonStyle(.platePrimaryWide)
            .disabled(isSaving)
            Button("Not Now", action: onDecline)
                .buttonStyle(PlateCanvasStyle())
        }
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(title)
                .plateFont(.title)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func tile(_ title: LocalizedStringKey, symbol: String, surface: PlateSurface) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Image(systemName: symbol)
                .plateFont(.plateTitle)
                .accessibilityHidden(true)
            Text(title)
                .plateFont(.detailStrong)
                .multilineTextAlignment(.leading)
        }
        .foregroundStyle(surface == .missing ? Color.inkSecondary : .inkPrimary)
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface(surface)
    }
}

#Preview {
    CoachConsentView(isSaving: false, onAllow: { }, onDecline: { })
}
