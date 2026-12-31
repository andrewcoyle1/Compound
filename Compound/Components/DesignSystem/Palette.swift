//
//  Palette.swift
//  Compound
//

import SwiftUI

// MARK: - Accent
//
// Orange leads (the owner's choice, 30 Dec 2026). Each color has one job:
//
// | Job | Token | Words on it |
// |---|---|---|
// | A screen's one main button | `action`, solid orange | `onAction`, black |
// | Done, in a large area: a finished workout, resting, a set's pill | `doneArea` | `.primary` |
// | Done, in a small mark or a training chart: a check, a ring, a dot, a bar | `doneMark` | `onDone`, black |
// | Now, or picked: the current set, a chosen option, the latest bar | the accent (`.tint`) | `.onAccent` |
// | Everything else, warm-up sets included | gray | |
//
// Done always comes with a check, a number or words as well.
//
// The accent itself stays black (white in dark), so the tab bar, toolbar symbols, text buttons and
// alerts need nothing: the `AccentColor` asset is `labelColor`, and the `OnAccent` asset (text and
// glyphs drawn on an accent fill) is its inverse. It is the app's tint, so it must never be the orange.
//
// **Change `AccentColor` and `OnAccent` together.** That one edit to two assets must recolour the
// whole app, which only holds if code never bypasses them:
//
// - Draw accent with `.tint` as a `ShapeStyle` (`.foregroundStyle(.tint)`, `.fill(.tint)`). Use
//   `Color.accentColor` only where a `Color` value is required. `Color.accent` / bare `.accent`
//   are retired.
// - Text on an accent fill uses `.onAccent` (generated from the asset), never `.white`, `.black`
//   or `colorScheme.*`.
// - Use the accent for selected state, non-data toggles/sliders/progress, links,
//   the active tab, focus rings and the user's own goal progress. Never for data meaning, body
//   text or surfaces, and never write its current value (`.primary`, `.black`, `labelColor`)
//   where the accent is meant.

// MARK: - Surfaces, data and status

/// Named colours. Nothing outside `DesignSystem/` writes `Color(red:…)`; the exceptions are user
/// data (`Color(hex:)`), share cards and the widget.
///
/// - `canvas` is the screen background, `surface` a card or grouped row on it.
/// - `tintedSurface(_:)` is the one fill for tinted tiles, chips and badges.
/// - Macro and nutrient colours are data: use them for that nutrient only.
/// - Errors are always `danger`, toasts included.
extension Color {
    /// A card or grouped row. Identical to the old `colorScheme.backgroundPrimary`.
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    /// The screen background behind surfaces. Identical to the old `colorScheme.backgroundSecondary`.
    static let canvas = Color(uiColor: .systemGroupedBackground)

    /// The fill for tinted tiles, chips and badges.
    static func tintedSurface(_ color: Color) -> Color { color.opacity(0.15) }

    /// A color with a light and a dark value, and other ones for Increase Contrast where it needs them.
    fileprivate static func adaptive(light: Int, dark: Int, lightContrast: Int? = nil, darkContrast: Int? = nil) -> Color {
        Color(uiColor: UIColor { traits in
            let isHigh = traits.accessibilityContrast == .high
            let hex = traits.userInterfaceStyle == .dark
                ? (isHigh ? darkContrast : nil) ?? dark
                : (isHigh ? lightContrast : nil) ?? light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }

    // Orange
    /// The one main button on a screen, and nothing else.
    static let action = adaptive(light: 0xFF8D28, dark: 0xFF9230, lightContrast: 0xC55300, darkContrast: 0xFFA056)
    static let onAction = Color.black
    /// Behind something done, over a large area. Its words are `.primary`.
    static let doneArea = adaptive(light: 0xFFE8D4, dark: 0x573B23)
    /// A small mark of something done. Too faint for words, so never a text color.
    static let doneMark = adaptive(light: 0xFFC694, dark: 0xA96529)
    static let onDone = Color.black
    /// The middle of the app's own mark (`Mark/`), and nothing else. The icon's orange, whatever the contrast setting.
    static let markMiddle = adaptive(light: 0xFF8D28, dark: 0xFF9230)

    // Macros and nutrient categories
    static let calories = Color.blue
    static let protein = Color(red: 0.9, green: 0.4, blue: 0.3)
    static let carbs = Color(red: 0.4, green: 0.75, blue: 0.5)
    static let fat = Color(red: 0.95, green: 0.75, blue: 0.2)
    static let vitamins = Color(red: 0.55, green: 0.35, blue: 0.75)
    static let minerals = Color(red: 0.95, green: 0.5, blue: 0.65)
    static let otherNutrients = Color(red: 0.55, green: 0.78, blue: 0.95)

    // Status. Never colour alone: pair it with a symbol or text.
    static let success = Color.green
    /// Behind a black triangle (`WarningMark`), and always with words. Never a text color.
    static let warning = adaptive(light: 0xFFCC00, dark: 0xFFD600)
    static let onWarning = Color.black
    static let danger = Color.red

    // Workout set kinds and records
    /// Always with its W, or the word.
    static let warmup = adaptive(light: 0x5F5F66, dark: 0xA0A0A6)
    static let superset = Color.indigo
    static let personalRecord = Color.yellow

    /// A friend's own color on the shared bar, and nowhere it could be taken for a metric. The reader's is
    /// the accent. Always with a name or an initial.
    static let friends: [Color] = [carbs, Metric.habits, Metric.exercises, Metric.muscleGroups, protein, fat, Metric.expenditure]

    /// One hue per metric. No two metrics shown on the Analytics tab share a hue, and none uses a
    /// macro colour (blue, coral, green, yellow).
    ///
    /// | Metric | Hue | Was |
    /// |---|---|---|
    /// | `workouts` | soft orange, `doneMark` | orange |
    /// | `steps` | mint | orange (clashed with workouts) |
    /// | `expenditure` | pink | pink |
    /// | `scaleWeight` | purple | green (scale weight) / purple (weight trend) |
    /// | `bodyFat` | teal | teal |
    /// | `measurements` | brown | green. Not on the Analytics tab; shares brown with nutrition, which never appears beside it |
    /// | `goalProgress` | accent | green. The user's own target, so it is accent, not a metric hue |
    /// | `nutrition` | brown | protein coral |
    /// | `muscleGroups` | indigo | blue (the calories colour) |
    /// | `exercises` | cyan | cyan |
    /// | `habits` | magenta | green/orange/teal per card |
    enum Metric {
        static let workouts = Color.doneMark
        static let steps = Color.mint
        static let expenditure = Color.pink
        static let scaleWeight = Color.purple
        static let bodyFat = Color.teal
        static let measurements = Color.brown
        static let goalProgress = Color.accentColor
        static let nutrition = Color.brown
        static let muscleGroups = Color.indigo
        static let exercises = Color.cyan
        static let habits = Color(red: 0.8, green: 0.3, blue: 0.75)
    }
}

/// Lets the colour tokens be written as `ShapeStyle`s: `.foregroundStyle(.protein)`.
/// `onAccent` needs no mirror; the asset catalog generates it.
extension ShapeStyle where Self == Color {
    static var surface: Color { Color.surface }
    static var canvas: Color { Color.canvas }
    static var action: Color { Color.action }
    static var onAction: Color { Color.onAction }
    static var doneArea: Color { Color.doneArea }
    static var doneMark: Color { Color.doneMark }
    static var onDone: Color { Color.onDone }
    static var markMiddle: Color { Color.markMiddle }
    static var calories: Color { Color.calories }
    static var protein: Color { Color.protein }
    static var carbs: Color { Color.carbs }
    static var fat: Color { Color.fat }
    static var vitamins: Color { Color.vitamins }
    static var minerals: Color { Color.minerals }
    static var otherNutrients: Color { Color.otherNutrients }
    static var success: Color { Color.success }
    static var warning: Color { Color.warning }
    static var onWarning: Color { Color.onWarning }
    static var danger: Color { Color.danger }
    static var warmup: Color { Color.warmup }
    static var superset: Color { Color.superset }
    static var personalRecord: Color { Color.personalRecord }
}

// MARK: - Preview

private struct PaletteSwatch: View {
    let name: String
    let color: Color

    var body: some View {
        HStack(spacing: Spacing.m) {
            RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                .fill(color)
                .frame(width: ControlSize.thumbnail, height: ControlSize.thumbnail)
            Text(name).font(.rowTitle)
            Spacer()
            Text(name)
                .font(.label)
                .padding(.horizontal, Spacing.s)
                .padding(.vertical, Spacing.xs)
                .background(Color.tintedSurface(color), in: .capsule)
                .foregroundStyle(color)
        }
    }
}

private struct PalettePreview: View {
    var body: some View {
        List {
            Section("Accent") {
                Text("Primary action")
                    .font(.sectionTitle)
                    .foregroundStyle(.onAction)
                    .frame(maxWidth: .infinity, minHeight: ControlSize.row)
                    .background(.action, in: .capsule)
                PaletteSwatch(name: "doneArea", color: .doneArea)
                PaletteSwatch(name: "doneMark", color: .doneMark)
                PaletteSwatch(name: "accentColor", color: .accentColor)
            }
            Section("Surfaces") {
                PaletteSwatch(name: "surface", color: .surface)
                PaletteSwatch(name: "canvas", color: .canvas)
            }
            Section("Nutrition") {
                PaletteSwatch(name: "calories", color: .calories)
                PaletteSwatch(name: "protein", color: .protein)
                PaletteSwatch(name: "carbs", color: .carbs)
                PaletteSwatch(name: "fat", color: .fat)
                PaletteSwatch(name: "vitamins", color: .vitamins)
                PaletteSwatch(name: "minerals", color: .minerals)
                PaletteSwatch(name: "otherNutrients", color: .otherNutrients)
            }
            Section("Status and sets") {
                PaletteSwatch(name: "success", color: .success)
                PaletteSwatch(name: "warning", color: .warning)
                PaletteSwatch(name: "danger", color: .danger)
                PaletteSwatch(name: "warmup", color: .warmup)
                PaletteSwatch(name: "superset", color: .superset)
                PaletteSwatch(name: "personalRecord", color: .personalRecord)
            }
            Section("Metrics") {
                PaletteSwatch(name: "workouts", color: Color.Metric.workouts)
                PaletteSwatch(name: "steps", color: Color.Metric.steps)
                PaletteSwatch(name: "expenditure", color: Color.Metric.expenditure)
                PaletteSwatch(name: "scaleWeight", color: Color.Metric.scaleWeight)
                PaletteSwatch(name: "bodyFat", color: Color.Metric.bodyFat)
                PaletteSwatch(name: "measurements", color: Color.Metric.measurements)
                PaletteSwatch(name: "goalProgress", color: Color.Metric.goalProgress)
                PaletteSwatch(name: "nutrition", color: Color.Metric.nutrition)
                PaletteSwatch(name: "muscleGroups", color: Color.Metric.muscleGroups)
                PaletteSwatch(name: "exercises", color: Color.Metric.exercises)
                PaletteSwatch(name: "habits", color: Color.Metric.habits)
            }
        }
    }
}

#Preview("Palette, light") {
    PalettePreview().preferredColorScheme(.light)
}

#Preview("Palette, dark") {
    PalettePreview().preferredColorScheme(.dark)
}
