//
//  ShortNightView.swift
//  Compound
//

import SwiftUI

/// What a short night was, beside a usual one, and what studies found. It changes nothing.
struct ShortNightView: View {
    let night: ShortNightReading
    let onDone: () -> Void
    let onStop: () -> Void

    /// A usual night fills most of its bar, so that the gap to last night is what shows.
    private static let usualFills = 0.83

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("A short night").plateFont(.title).accessibilityAddTraits(.isHeader)
                Text("It changes nothing in your workout.").plateFont(.body).foregroundStyle(.inkSecondary)
            }
            .padding(.top, Spacing.l)
            VStack(spacing: Spacing.m) {
                row(String(localized: "Last night"), minutes: night.minutes, color: .accentColor)
                row(String(localized: "Your usual"), minutes: night.usual, color: .inkTertiary)
            }
            .padding(Spacing.l)
            .plateSurface()
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.s) {
                    Text("What one short night does").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    MethodInfoButton(.shortNight, color: .inkSecondary)
                }
                Text("In studies, 6 hours or less lowered strength by about 3% on average, and endurance by about 6%. People varied a lot, so you may not notice.")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
        }
        .footActions {
            PlateButtonPair {
                Button("Got It", systemImage: Symbol.selected, action: onDone).buttonStyle(.platePrimaryWide)
                Button("Stop Telling Me", action: onStop).buttonStyle(.plateQuietWide)
            }
        }
    }

    private func row(_ title: String, minutes: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(verbatim: title).plateFont(.detail).foregroundStyle(.inkSecondary)
                Spacer(minLength: 0)
                Figure(Format.sleep(minutes: minutes), font: .figure)
            }
            GrowBar(fraction: night.usual > 0 ? minutes / night.usual * Self.usualFills : 0, color: color)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title), \(Format.spokenSleep(minutes: minutes))"))
    }
}

/// The one line on Today's stage.
struct ShortNightLine: View {
    let night: ShortNightReading
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.m) {
                Image(systemName: Symbol.sleep).plateFont(.plateTitle).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("You slept \(Format.sleep(minutes: night.minutes))")
                        .plateFont(.detailStrong)
                        .accessibilityLabel(Text("You slept \(Format.spokenSleep(minutes: night.minutes))"))
                    Text("Hard work may feel harder today.").plateFont(.note).foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: Symbol.forward).plateFont(.note).foregroundStyle(.inkSecondary).accessibilityHidden(true)
            }
            .foregroundStyle(.inkPrimary)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quietFill, in: .rect(cornerRadius: Radius.xl, style: .continuous))
        }
        .buttonStyle(.platePress)
        .accessibilityIdentifier("TodaysWorkoutCard.shortNight")
    }
}

/// Asked once, after the first workout made lighter.
struct SleepOfferPlate: View {
    var isBusy = false
    let onRead: () -> Void
    let onNo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.m) {
                Image(systemName: Symbol.sleep).plateFont(.plateTitle).accessibilityHidden(true)
                Text("Was it a short night?").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
            }
            Text("Compound can read how long you slept from Apple Health, and say so on mornings like this. It stays on this iPhone.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
            PlateButtonPair {
                Button(action: onRead) { Text("Read My Sleep").frame(maxWidth: .infinity) }
                Button(action: onNo) { Text("No Thanks").frame(maxWidth: .infinity) }
            }
            .buttonStyle(.plateQuiet)
            .disabled(isBusy)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}

extension CoreRouter {
    func showShortNightView(night: ShortNightReading, onStop: @escaping () -> Void) {
        router.showScreen(.sheetConfig(config: .half)) { router in
            ShortNightView(
                night: night,
                onDone: { router.dismissScreen() },
                onStop: {
                    onStop()
                    router.dismissScreen()
                }
            )
        }
    }
}

extension ShortNightReading {
    static var mock: ShortNightReading { ShortNightReading(day: Calendar.current.startOfDay(for: .now), minutes: 320, usual: 430) }
}

#Preview("The sheet") {
    ShortNightView(night: .mock, onDone: { }, onStop: { })
}

#Preview("On Today") {
    VStack(spacing: PlateMetrics.gap) {
        ShortNightLine(night: .mock) { }
        SleepOfferPlate(onRead: { }, onNo: { })
    }
    .padding()
    .background(Color.canvas)
}
