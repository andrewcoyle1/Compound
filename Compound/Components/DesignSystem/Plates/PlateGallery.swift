//
//  PlateGallery.swift
//  Compound
//
//  Every shared part of the plates style on made-up figures, for looking at and for screenshots. Launch
//  the Mock scheme with `UI_TESTING` and `STARTSCREEN_PLATES_CARDS` (or `_CHOICES`, `_FIGURES`,
//  `_CHARTS`, `_RULER`, `_KEYPAD`, `_STATES`).
//

#if MOCK || DEBUG
import SwiftUI

struct PlateGallery: View {
    enum Page: String, CaseIterable, Identifiable {
        case cards, choices, figures, charts, ruler, keypad, states
        var id: String { rawValue }
    }

    @State var page: Page = .cards
    @Namespace private var plates

    @State private var weight = 82.4
    @State private var entry = KeypadEntry(60, fractionDigits: 2)
    @State private var repsEntry = KeypadEntry(10, fractionDigits: 0)
    @State private var isTypingReps = false
    @State private var goal = 0
    @State private var isOn = true
    @State private var isOff = false
    @State private var hasRice = true
    @State private var hasSauce = false
    @State private var egg = 2
    @State private var isLogged = false
    @State private var range = "1M"
    @State private var day = PlateGallery.days[6].id
    @State private var round = 3
    @State private var failures = 1

    var body: some View {
        // A real tab bar, because how the foot card meets it is one of the things to judge.
        TabView {
            Tab { NavigationStack { screen } } label: { Label { Text(verbatim: "Today") } icon: { Image(systemName: "house") } }
            Tab { Color.canvas } label: { Label { Text(verbatim: "Training") } icon: { Image(systemName: Symbol.equipment) } }
            Tab { Color.canvas } label: { Label { Text(verbatim: "Nutrition") } icon: { Image(systemName: Symbol.nutrition) } }
            Tab { Color.canvas } label: { Label { Text(verbatim: "Progress") } icon: { Image(systemName: Symbol.analytics) } }
            Tab { Color.canvas } label: { Label { Text(verbatim: "Social") } icon: { Image(systemName: Symbol.friends) } }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
    }

    private var screen: some View {
        ScrollView {
            VStack(spacing: PlateMetrics.gap) { content }
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.xl)
        }
        .background(Color.canvas)
        .scrollIndicators(.hidden)
        .footCard(phase: page) { foot }
        .environment(\.plateZoom, plates)
        .navigationTitle(Text(verbatim: page.rawValue.capitalized))
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            Menu {
                ForEach(Page.allCases) { page in
                    Button(page.rawValue.capitalized) { self.page = page }
                }
            } label: {
                Image(systemName: Symbol.more)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .cards: cards
        case .choices: choices
        case .figures: figures
        case .charts: charts
        case .ruler, .keypad: PlateGrid { weightPlates }
        case .states: states
        }
    }

    @ViewBuilder
    private var foot: some View {
        switch page {
        case .ruler:
            VStack(spacing: Spacing.m) {
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: "Today").plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                        Button { page = .keypad } label: {
                            Figure(weight.formatted(.number.precision(.fractionLength(1))), unit: "kg", font: .footFigure)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Button("Weigh In" as String) { }.buttonStyle(.platePrimary)
                }
                Ruler("Weight", value: $weight, scale: .bodyWeight) { "\($0) kg" }
                    .padding(.horizontal, -PlateMetrics.footPadding)
            }
        case .keypad:
            VStack(spacing: Spacing.m) {
                HStack(spacing: Spacing.s) {
                    KeypadField(text: entry.display(), unit: "kg", isTyping: !isTypingReps) { isTypingReps = false }
                    KeypadField(text: repsEntry.display(), unit: "reps", isTyping: isTypingReps) { isTypingReps = true }
                }
                Keypad(entry: isTypingReps ? $repsEntry : $entry)
                HStack(spacing: Spacing.s) {
                    Button("Use Ruler" as String, systemImage: Symbol.ruler) { page = .ruler }.buttonStyle(.plateRound)
                    Button("Log Set 2" as String, systemImage: Symbol.selected) { }.buttonStyle(.platePrimaryStage)
                }
            }
        default:
            FootFigure(figure: "1,133", unit: "kcal", detail: "left today", method: .adaptiveExpenditure) {
                Button("Scan" as String, systemImage: Symbol.barcode) { }.buttonStyle(.plateRound)
                Button("Log Meal" as String) { }.buttonStyle(.platePrimary)
            }
        }
    }

    // MARK: Pages

    @ViewBuilder
    private var weightPlates: some View {
        PlateCard(
            title: "Weight Trend",
            figure: "82.4",
            unit: "kg",
            detail: "0.4 kg down this week",
            method: .weightTrend,
            zoomID: "weight",
            action: { },
            chart: { TrendLine(points: Self.trend, color: Color.Metric.scaleWeight, lineWidth: 3).frame(height: 64) }
        )
        .settles(0)
        PlateCard(
            title: "Goal",
            figure: "61",
            unit: "%",
            detail: "1.4 kg to go",
            action: { },
            chart: { GrowBar(fraction: 0.61, height: PlateMetrics.ringStroke).padding(PlateMetrics.padding) }
        )
        .settles(1)
    }

    @ViewBuilder
    private var cards: some View {
        PlateGrid {
            weightPlates
            PouringPlate(isFilled: isLogged) {
                PlateCard(title: "Lunch", figure: "640", unit: "kcal", detail: "12:15", action: { isLogged = false })
            } missing: {
                AddPlate(title: "Lunch", detail: "Same as Wednesday, 640 kcal") { isLogged = true }
            }
            .settles(2)
            PlateCard(title: "Bench Press", detail: "3 sets of 8 to 10") {
                ExerciseArt(imageName: "BarbellBenchPress").frame(height: 96).padding(.horizontal, Spacing.s)
            }
            .settles(3)
        }
        PlateGrid(columns: 3) {
            PlateCard(title: "Protein", figure: "42", unit: "g", surface: .hue(.protein))
            PlateCard(title: "Carbs", figure: "61", unit: "g", surface: .hue(.carbs))
            PlateCard(title: "Fat", figure: "18", unit: "g", surface: .hue(.fat))
        }
        .settles(4)
        PlateGrid(columns: 4) {
            LinkPlate(title: "Foods", symbol: Symbol.food) { }
            LinkPlate(title: "Recipes", symbol: Symbol.recipe) { }
            LinkPlate(title: "Plan", symbol: Symbol.strategy) { }
            LinkPlate(title: "Week", symbol: Symbol.calendar) { }
        }
        .settles(5)
        NotePlate(text: "Seat on 4. Left shoulder felt tight.", detail: "Last time, stays with the exercise", isFromLastTime: true)
            .settles(6)
    }

    @ViewBuilder
    private var choices: some View {
        SegmentPills(options: ["1W", "1M", "3M", "1Y"], selection: $range) { $0 }
        PlateGrid {
            ForEach(Array(["Lose", "Maintain", "Gain", "Not Sure"].enumerated()), id: \.offset) { index, name in
                ChoicePlate(title: name, detail: "One line on it", symbol: Symbol.goal, isPicked: goal == index) { goal = index }
            }
            SwitchPlate(title: "Fast Check-In", detail: "Opens at the first question", isOn: $isOn)
            SwitchPlate(title: "Calorie Cycling", detail: "More on training days", isOn: $isOff)
            FoodPlate(name: "White Rice", amount: "180 g", figure: "234", unit: "kcal", isIncluded: $hasRice)
            FoodPlate(name: "Soy Sauce", amount: "1 tbsp", figure: "9", unit: "kcal", isIncluded: $hasSauce)
            StepperPlate(
                name: "Egg",
                amount: "\(egg)",
                figure: "\(egg * 72)",
                unit: "kcal",
                isEditing: true,
                onDecrease: { egg = max(0, egg - 1) },
                onIncrease: { egg += 1 },
                onAmountPressed: { }
            )
            AddPlate(title: "Add Food") { }
        }
    }

    @ViewBuilder
    private var figures: some View {
        DayRings(days: Self.days, selection: $day)
        MacroBars(
            eaten: .init(protein: 110, carbs: 167, fat: 25),
            targets: .init(protein: 165, carbs: 279, fat: 75),
            adding: .init(protein: 30, carbs: 40, fat: 12)
        )
        .padding(Spacing.l)
        .plateSurface()
        MacroBars(eaten: .init(protein: 110, carbs: 167, fat: 25), targets: .init(protein: 165, carbs: 279, fat: 75), isStacked: true)
            .padding(Spacing.l)
            .plateSurface()
        RoundRings(rounds: (1...6).map { RoundRing(id: $0, fraction: $0 < 3 ? 1 : $0 == 3 ? 0.4 : 0) }, selection: $round) { "Round \($0)" }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
        HStack {
            SweepRing(fraction: 0.72) { Figure("72", unit: "%", font: .figure) }.frame(width: PlateMetrics.ringSize)
            Spacer()
            Image(systemName: Symbol.personalRecord)
                .iconSize(.large)
                .foregroundStyle(.personalRecord)
                .flickers(failures)
            Spacer()
            Button("Skip" as String) { failures += 1 }.buttonStyle(.plateQuiet)
        }
        .padding(Spacing.l)
        .plateSurface()
        .shines(true)
        GoalPath(
            left: "1.4",
            unit: "kg",
            detail: "to go, around Feb 20",
            method: .goalTimeline,
            fraction: 0.61,
            start: .init(figure: "84.6", label: "Oct 1"),
            now: .init(figure: "82.4", label: "Now"),
            goal: .init(figure: "81", label: "Goal")
        )
    }

    @ViewBuilder
    private var charts: some View {
        TrendPlate(
            title: "Weight trend",
            points: Self.trend,
            unit: "kg",
            color: Color.Metric.scaleWeight,
            change: "−1.2",
            changeDetail: "kg since Nov 29",
            method: .weightTrend
        ) { $0.formatted(.number.precision(.fractionLength(1))) }
        .settles(0)
        WeekBars(days: Self.weekBars, target: 2400) { $0.formatted(.number.precision(.fractionLength(0))) }
            .padding(Spacing.l)
            .plateSurface()
            .settles(1)
        BandBars(values: [9, 11, 12, 14], band: 10...20, bandLabel: "10 to 20") { $0.formatted() }
            .padding(Spacing.l)
            .plateSurface()
            .settles(2)
        BandScale(value: 0.47, bands: [
            ScaleBand(name: "Lower", range: "under 0.4", bounds: 0.3..<0.4),
            ScaleBand(name: "Healthy", range: "0.4 to 0.49", bounds: 0.4..<0.5),
            ScaleBand(name: "Increased", range: "0.5 to 0.59", bounds: 0.5..<0.6)
        ])
        .padding(Spacing.l)
        .plateSurface()
        .settles(3)
    }

    @ViewBuilder
    private var states: some View {
        EmptyPlate(title: "Same as Monday?", detail: "Oats, berries and whey, 420 kcal", actionTitle: "Log Breakfast") { }
        PlateGrid {
            AddPlate(title: "Lunch", detail: "~12:15") { }
            AddPlate(title: "Dinner", detail: "~7:30") { }
        }
        OfflineNote(text: "Offline. What you log is saved on this iPhone.")
            .padding(Spacing.l)
            .plateSurface()
        ErrorPlate(title: "Photos didn't load", detail: "They're still in your account.", failures: failures) { failures += 1 }
        LoadingPlates()
        HStack(spacing: Spacing.xl) {
            MarkLoader()
            MarkLoader(size: .large)
            MarkLoader(style: .eaten)
            MarkLoader(style: .eaten, size: .large)
        }
        LoadBar(done: 25, total: 40)
    }

    // MARK: Made-up figures

    private static let start = Calendar.current.startOfDay(for: .now)

    private static let trend: [TrendPoint] = [83.6, 83.3, 83.45, 82.9, 82.75, 82.5, 82.6, 82.2, 82.4].enumerated().map { index, value in
        TrendPoint(date: start.addingTimeInterval(Double(index - 8) * 86_400 * 3), value: value)
    }

    private static let days: [DayRing] = [0.98, 0.9, 1, 0.7, 1, 0.98, 0.55].enumerated().map { index, fraction in
        let date = start.addingTimeInterval(Double(index - 6) * 86_400)
        return DayRing(
            id: date,
            letter: date.formatted(.dateTime.weekday(.narrow)),
            spoken: date.formatted(.dateTime.weekday(.wide)),
            value: fraction.formatted(.percent),
            fraction: fraction
        )
    }

    private static let weekBars: [WeekBar] = [2350, 2120, 2480, 1690, 2410, 1267, 0].enumerated().map { index, amount in
        let date = start.addingTimeInterval(Double(index - 5) * 86_400)
        return WeekBar(
            id: date,
            letter: date.formatted(.dateTime.weekday(.narrow)),
            spoken: date.formatted(.dateTime.weekday(.wide)),
            amount: amount,
            isToCome: index == 6,
            isToday: index == 5
        )
    }
}

#Preview("Cards") { PlateGallery(page: .cards) }
#Preview("Choices") { PlateGallery(page: .choices) }
#Preview("Figures") { PlateGallery(page: .figures) }
#Preview("Charts, dark") { PlateGallery(page: .charts).preferredColorScheme(.dark) }
#Preview("Ruler") { PlateGallery(page: .ruler) }
#Preview("Keypad, dark") { PlateGallery(page: .keypad).preferredColorScheme(.dark) }
#Preview("States") { PlateGallery(page: .states) }
#Preview("Cards, large text") { PlateGallery(page: .cards).dynamicTypeSize(.accessibility3) }
#endif
