//
//  WhatsNextFaces.swift
//  WorkoutSessionActivity
//
//  The What's Next widget on the Home Screen, small and wide. A usual meal and Undo are buttons that work
//  without opening the app; the rest are links into it, because a widget can't ask for a number.
//

import AppIntents
import SwiftUI
import UIKit
import WidgetKit

struct WhatsNextFaceView: View {
    let entry: WhatsNextEntry
    let isWide: Bool

    private var today: DaySnapshot { entry.today }

    private var left: Left? {
        today.target.map { Left(eaten: today.eatenCalories, target: $0.calories) }
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            // A widget is one size: past this its words would only be cut off.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder
    private var content: some View {
        switch entry.face {
        case .weighIn: weighIn
        case .meal(let time): meal(time)
        case .justLogged(let log): figures(after: log)
        case .left: figures(after: nil)
        case .done: done
        case .setUp, .trainingOnly, .onBreak, .dayOff, .quiet: quiet
        }
    }

    // MARK: - Weighing in

    private var weighInButton: some View {
        Link(destination: DaySnapshotStore.logWeightURL) {
            Text("Weigh In")
                .pill(height: isWide ? 44 : 40, fills: !isWide)
                .widgetButton(.main, in: .capsule)
        }
        .accessibilityLabel("Weigh In")
    }

    private var weighInTitle: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Weigh in").font(.title3.weight(.heavy))
            Text(today.hasEverWeighedIn ? "before breakfast" : "for the first time")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    @ViewBuilder
    private var weighIn: some View {
        if isWide {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "scalemass.fill").font(.title)
                    weighInTitle
                    Spacer(minLength: 0)
                    weighInButton
                }
                Spacer(minLength: 0)
                WeekBeads(count: today.weighIns(inWeekOf: entry.date), enough: today.enoughWeighIns)
                Text("\(today.weighIns(inWeekOf: entry.date)) this week, \(today.enoughWeighIns) is enough")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.top, 8)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: "scalemass.fill").font(.title2)
                Spacer(minLength: 0)
                weighInTitle
                weighInButton.padding(.top, 8)
            }
        }
    }

    // MARK: - A meal

    @ViewBuilder
    private func meal(_ time: DaySnapshot.MealTime) -> some View {
        let usual = today.usualMeals[time] ?? []
        if usual.isEmpty {
            blankMeal(time)
        } else if isWide {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(time.title).font(.callout.weight(.bold))
                    Spacer(minLength: 4)
                    Text("your usual ones").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                HStack(spacing: 6) {
                    ForEach(Array(usual.prefix(2).enumerated()), id: \.element.id) { index, meal in
                        UsualMealTile(meal: meal, time: time, kind: index == 0 ? .main : .gray)
                    }
                    VStack(spacing: 6) {
                        RoundLink(symbol: "camera.fill", label: "Photo", url: DaySnapshotStore.photoMealURL)
                        RoundLink(symbol: "plus", label: "Log Food", url: DaySnapshotStore.logMealURL)
                    }
                }
            }
        } else if let meal = usual.first {
            VStack(alignment: .leading, spacing: 4) {
                Text(time.title).eyebrow()
                FoodPictures(files: meal.pictures, size: 38)
                Text(verbatim: meal.name)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                LogMealButton(meal: meal, time: time, kind: .main)
            }
        }
    }

    @ViewBuilder
    private func blankMeal(_ time: DaySnapshot.MealTime) -> some View {
        if isWide {
            VStack(alignment: .leading, spacing: 0) {
                Text(time.title).font(.callout.weight(.bold))
                Text([left?.sentence, today.proteinSentence].compactMap { $0 }.joined(separator: ", "))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    WayIn(symbol: "camera.fill", title: "Photo", url: DaySnapshotStore.photoMealURL)
                    WayIn(symbol: "barcode.viewfinder", title: "Scan", url: DaySnapshotStore.scanMealURL)
                    WayIn(symbol: "magnifyingglass", title: "Search", url: DaySnapshotStore.searchMealURL)
                    WayIn(symbol: "plus", title: "More", url: DaySnapshotStore.logMealURL)
                }
            }
            .lineLimit(1)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(time.title).eyebrow()
                if let left {
                    Text(left.figure).heavyFigure(34, relativeTo: .largeTitle).minimumScaleFactor(0.5)
                    Text(left.unit).font(.subheadline.weight(.bold))
                }
                Spacer(minLength: 0)
                Link(destination: DaySnapshotStore.logMealURL) {
                    Label("Log", systemImage: "plus").pill(height: 40, fills: true).widgetButton(.main, in: .capsule)
                }
                .accessibilityLabel("Log Food")
            }
            .lineLimit(1)
        }
    }

    // MARK: - What is left

    private var figure: String { left?.figure ?? Int(today.eatenCalories.rounded()).formatted() }
    private var unit: String { left?.unit ?? String(localized: "kcal eaten") }
    /// The heading can say "left" for the figures under it, until the day is over its target.
    private var saysLeft: Bool { left.map { !$0.isOver } ?? false }

    @ViewBuilder
    private func figures(after log: DaySnapshot.WidgetLog?) -> some View {
        let isHeaded = log == nil && saysLeft
        let unit = isHeaded ? "kcal" : self.unit
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if let log {
                    WidgetDoneMark()
                    if isWide {
                        Text("\(log.time.title), \(Int(log.calories.rounded()).formatted()) kcal")
                            .font(.subheadline.weight(.bold))
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                    UndoButton(mealId: log.mealId)
                } else {
                    (saysLeft ? Text("Left today") : Text("Today")).eyebrow()
                    Spacer(minLength: 0)
                    logFood
                }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if isWide {
                HStack(alignment: .top, spacing: 26) {
                    BigFigure(figure: figure, unit: unit, size: 38)
                    if let protein = today.proteinLeft {
                        BigFigure(
                            figure: String(localized: "\(protein) g"),
                            unit: isHeaded ? String(localized: "protein") : String(localized: "protein left"),
                            size: 38
                        )
                    }
                }
            } else {
                BigFigure(figure: figure, unit: unit, size: 36)
            }
            if let left {
                ShareBar(share: left.share).padding(.top, 8)
                if !isWide, let protein = today.proteinSentence {
                    Text(protein)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.top, 5)
                }
            }
        }
    }

    @ViewBuilder
    private var logFood: some View {
        if isWide {
            Link(destination: DaySnapshotStore.logMealURL) {
                Label("Log Food", systemImage: "plus").pill(height: 38, fills: false).widgetButton(.main, in: .capsule)
            }
        } else {
            RoundLink(symbol: "plus", label: "Log Food", url: DaySnapshotStore.logMealURL, size: 34)
        }
    }

    // MARK: - Nothing to ask

    @ViewBuilder
    private var done: some View {
        if isWide {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 9) {
                    WidgetDoneMark(font: .title)
                    Text("Today is logged").font(.title3.weight(.heavy))
                }
                Spacer(minLength: 0)
                HStack(alignment: .top, spacing: 22) {
                    if entry.tiles.contains(.weighIn), let weight = today.weight {
                        BigFigure(figure: weight, unit: String(localized: "this morning"), size: 26)
                    }
                    BigFigure(figure: Int(today.eatenCalories.rounded()).formatted(), unit: eatenOf, size: 26)
                    BigFigure(
                        figure: String(localized: "\(Int(today.eatenProtein.rounded())) g"), unit: String(localized: "protein"), size: 26
                    )
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                WidgetDoneMark(font: .largeTitle)
                Spacer(minLength: 0)
                Text("Today is logged").font(.title3.weight(.heavy)).lineLimit(2).minimumScaleFactor(0.8)
                Text("See you in the morning").font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }

    private var eatenOf: String {
        today.target.map { String(localized: "of \(Int($0.calories.rounded()).formatted()) kcal") } ?? String(localized: "kcal eaten")
    }

    private var quiet: some View {
        let words = QuietWords(entry.face)
        return VStack(alignment: .leading, spacing: 2) {
            Image(systemName: words.symbol).font(.title2)
            Spacer(minLength: 0)
            Text(words.title).font(.title3.weight(.heavy)).lineLimit(2).minimumScaleFactor(0.8)
            Text(words.detail).font(.footnote.weight(.medium)).foregroundStyle(.secondary).lineLimit(2)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Parts

private extension View {
    func pill(height: CGFloat, fills: Bool) -> some View {
        font(.subheadline.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, fills ? 8 : 16)
            .frame(maxWidth: fills ? .infinity : nil)
            .frame(height: height)
    }
}

/// A usual meal's energy is the button that logs it.
private struct LogMealButton: View {
    let meal: DaySnapshot.UsualMeal
    let time: DaySnapshot.MealTime
    let kind: WidgetButtonKind

    private var calories: String { Int(meal.calories.rounded()).formatted() }

    var body: some View {
        Button(intent: LogUsualMealIntent(mealId: meal.id, time: time)) {
            Label("\(calories) kcal", systemImage: "plus")
                .pill(height: 38, fills: true)
                .widgetButton(kind, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(meal.name), \(calories) kcal")
    }
}

private struct UsualMealTile: View {
    let meal: DaySnapshot.UsualMeal
    let time: DaySnapshot.MealTime
    let kind: WidgetButtonKind

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            FoodPictures(files: meal.pictures, size: 28)
            Text(verbatim: meal.name)
                .font(.footnote.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            LogMealButton(meal: meal, time: time, kind: kind)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(.fill.quaternary, in: .rect(cornerRadius: 18, style: .continuous))
    }
}

/// Drawn by the app, which has every drawing. None is shown where there is no file.
private struct FoodPictures: View {
    let files: [String]
    let size: CGFloat

    var body: some View {
        HStack(spacing: -8) {
            ForEach(Array(files.enumerated()), id: \.offset) { _, file in
                if let url = WidgetFoodArt.url(file), let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image)
                        .resizable()
                        .widgetAccentedRenderingMode(.fullColor)
                        .scaledToFit()
                        .frame(width: size, height: size)
                }
            }
        }
        .frame(height: size)
        .accessibilityHidden(true)
    }
}

private struct UndoButton: View {
    let mealId: String

    var body: some View {
        Button(intent: UndoWidgetMealIntent(mealId: mealId)) {
            Text("Undo").pill(height: 34, fills: false).widgetButton(.gray, in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

private struct RoundLink: View {
    let symbol: String
    let label: LocalizedStringKey
    let url: URL
    var size: CGFloat = 42

    var body: some View {
        Link(destination: url) {
            Image(systemName: symbol)
                .font(.callout.weight(.bold))
                .frame(width: size, height: size)
                .widgetButton(.gray, in: .circle)
        }
        .accessibilityLabel(Text(label))
    }
}

private struct WayIn: View {
    let symbol: String
    let title: LocalizedStringKey
    let url: URL

    var body: some View {
        Link(destination: url) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.caption.weight(.semibold)).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .widgetButton(.gray, in: .rect(cornerRadius: 18, style: .continuous))
        }
    }
}

private struct BigFigure: View {
    let figure: String
    let unit: String
    let size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(figure).heavyFigure(size, relativeTo: .largeTitle)
            Text(unit).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .combine)
    }
}

private struct ShareBar: View {
    let share: Double

    var body: some View {
        Capsule()
            .fill(.fill.tertiary)
            .overlay(alignment: .leading) {
                GeometryReader { bar in
                    Capsule().fill(Color.widgetMark).widgetAccentable().frame(width: bar.size.width * share)
                }
            }
            .frame(height: 10)
            .accessibilityHidden(true)
    }
}

/// A bead for each day of the week, with a line after the last one that is needed.
private struct WeekBeads: View {
    let count: Int
    let enough: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { index in
                Capsule()
                    .fill(index < count ? AnyShapeStyle(Color.widgetMark) : AnyShapeStyle(.fill.tertiary))
                    .widgetAccentable(index < count)
                    .frame(height: 16)
                if index == enough - 1, enough < 7 {
                    Line()
                        .stroke(.primary, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 4]))
                        .frame(width: 2, height: 24)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            }
        }
    }
}

// MARK: - Previews

private let previewMeals = [
    DaySnapshot.UsualMeal(id: "1", name: "Oats and banana", calories: 420, protein: 14, pictures: [], items: Data()),
    DaySnapshot.UsualMeal(id: "2", name: "Yogurt and berries", calories: 310, protein: 24, pictures: [], items: Data())
]

private let previewDay: [WhatsNextEntry] = [
    .sample(hour: 7),
    .sample(hour: 8) { $0.weighInDays.append($0.day); $0.usualMeals = [.breakfast: previewMeals] },
    .sample(hour: 9) { $0.loggedMeals = [.breakfast]; $0.hasEaten = true; $0.eatenCalories = 420; $0.eatenProtein = 14 },
    .sample(hour: 18),
    .sample(hour: 20) { $0.loggedMeals = [.dinner]; $0.hasEaten = true; $0.eatenCalories = 2_240; $0.eatenProtein = 158; $0.weight = "82.1 kg" },
    .sample(hour: 8) { $0.isTrainingOnly = true }
]

#Preview("Small", as: .systemSmall) {
    WhatsNextWidget()
} timeline: {
    previewDay[0]
    previewDay[1]
    previewDay[2]
    previewDay[3]
    previewDay[4]
    previewDay[5]
}

#Preview("Wide", as: .systemMedium) {
    WhatsNextWidget()
} timeline: {
    previewDay[0]
    previewDay[1]
    previewDay[2]
    previewDay[3]
    previewDay[4]
    previewDay[5]
}

#Preview("Lock Screen", as: .accessoryRectangular) {
    WhatsNextWidget()
} timeline: {
    previewDay[0]
    previewDay[2]
}
