//
//  RacePlanShareCardView.swift
//  Compound
//
//  One week of the training plan as a 4:5 picture, 1080 by 1350 pixels, in the three ways the owner picked on 2 Jan 2027.
//  It is a fixed-size image, so its text and its plates are sized by hand.
//

import SwiftUI

struct RacePlanShareCardView: View {

    nonisolated static let size = CGSize(width: 360, height: 450)

    let content: RacePlanShareContent
    let card: RacePlanShareCard

    var body: some View {
        Group {
            switch card {
            case .bar: LoadedBarCard(content: content)
            case .road: RoadToRaceCard(content: content)
            case .sports: SportBandsCard(content: content)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
        .dynamicTypeSize(.large)
        .environment(\.layoutDirection, .leftToRight)
    }

    @MainActor
    static func render(_ content: RacePlanShareContent, as card: RacePlanShareCard, in colorScheme: ColorScheme) -> UIImage? {
        let renderer = ImageRenderer(content: RacePlanShareCardView(content: content, card: card).environment(\.colorScheme, colorScheme))
        renderer.scale = ShareCardRenderer.scale
        renderer.proposedSize = ProposedViewSize(size)
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

// MARK: - Shared

private enum CardMetrics {
    static let margin: CGFloat = 23
    static let foot: CGFloat = 20
}

private extension Font {
    static func card(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight) }
    static func cardFigure(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
}

/// The app's mark, standing still.
private struct CardMark: View {
    let size: CGFloat
    var middle: Color = .markMiddle

    var body: some View {
        Canvas { context, canvas in
            let scale = canvas.width / MarkShape.bounds.width
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -MarkShape.bounds.minX, y: -MarkShape.bounds.minY)
            context.fill(MarkShape.middle, with: .color(middle))
            context.fill(MarkShape.plate, with: .color(.inkPrimary))
        }
        .frame(width: size, height: size)
    }
}

private struct CardWordmark: View {
    var middle: Color = .markMiddle

    var body: some View {
        HStack(spacing: 6) {
            CardMark(size: 20, middle: middle)
            Text(verbatim: "Compound").font(.cardFigure(14)).fixedSize()
        }
        .foregroundStyle(Color.inkPrimary)
    }
}

/// A figure with a word on its baseline. The word gives way first.
private struct CardHeadline: View {
    let figure: String
    let words: String
    let size: CGFloat
    let wordSize: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: figure).font(.cardFigure(size)).tracking(-size / 25).fixedSize()
            Text(verbatim: words).font(.card(wordSize, .heavy)).tracking(-wordSize / 36).lineLimit(1).minimumScaleFactor(0.5)
        }
        // A line as tall as its digits, without the room a font keeps above and below.
        .frame(height: size * 0.88)
    }
}

// MARK: - 1. The loaded bar

/// Where each session's plate goes. A plate is as tall as its session was long, and never too short for its picture.
struct LoadedBarLayout: Equatable {

    struct Plate: Equatable {
        let session: RacePlanShareContent.Session
        let frame: CGRect
    }

    struct Day: Equatable {
        let day: String
        let middle: CGFloat
    }

    static let middle: CGFloat = 249
    static let tallest: CGFloat = 216
    private static let widest: CGFloat = 31
    private static let perMinute: CGFloat = 1.27
    private static let margin: CGFloat = 17

    private(set) var plates: [Plate] = []
    private(set) var days: [Day] = []

    init(_ sessions: [RacePlanShareContent.Session], width: CGFloat = RacePlanShareCardView.size.width) {
        guard let most = sessions.map(\.minutes).max() else { return }
        let gaps = sessions.indices.map { index -> CGFloat in
            guard index > 0 else { return 0 }
            return sessions[index].day == sessions[index - 1].day ? 3 : 6
        }
        let allGaps = gaps.reduce(0, +)
        let plateWidth = min(Self.widest, (width - 2 * Self.margin - allGaps) / CGFloat(sessions.count))
        let scale = min(Self.perMinute, Self.tallest / CGFloat(max(most, 1)))
        var left = (width - allGaps - plateWidth * CGFloat(sessions.count)) / 2
        for (session, gap) in zip(sessions, gaps) {
            left += gap
            let height = max(CGFloat(session.minutes) * scale, plateWidth * 0.7)
            plates.append(Plate(session: session, frame: CGRect(x: left, y: Self.middle - height / 2, width: plateWidth, height: height)))
            left += plateWidth
        }
        for plate in plates where days.last?.day != plate.session.day {
            let own = plates.filter { $0.session.day == plate.session.day }
            days.append(Day(day: plate.session.day, middle: (plate.frame.minX + (own.last?.frame.maxX ?? plate.frame.maxX)) / 2))
        }
    }
}

private struct LoadedBarCard: View {
    let content: RacePlanShareContent

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let layout = LoadedBarLayout(content.sessions)
        ZStack(alignment: .topLeading) {
            Color.doneMark
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: content.placeWords).font(.card(16))
                CardHeadline(
                    figure: content.sessions.count.formatted(.number.locale(content.wording.locale)), words: content.sessionsWord,
                    size: 88, wordSize: 29
                )
            }
            .padding(.horizontal, CardMetrics.margin)
            .padding(.top, CardMetrics.foot)
            Color.cardAccent
                .frame(width: RacePlanShareCardView.size.width, height: 8)
                .position(x: RacePlanShareCardView.size.width / 2, y: LoadedBarLayout.middle)
            ForEach(Array(layout.plates.enumerated()), id: \.offset) { _, plate in BarPlate(plate: plate) }
            ForEach(layout.days, id: \.day) { day in
                Text(verbatim: letter(day.day)).font(.card(12)).position(x: day.middle, y: 372)
            }
            foot
        }
        .foregroundStyle(Color.inkPrimary)
    }

    private var foot: some View {
        HStack(spacing: 12) {
            if let words = content.countdownWords ?? content.hoursWords {
                Text(verbatim: words).font(.card(16)).lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
            // The mark's own orange is lost on the soft one.
            CardWordmark(middle: colorScheme == .dark ? .markMiddle : .white)
        }
        .padding(.horizontal, CardMetrics.margin)
        .padding(.bottom, CardMetrics.foot)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private func letter(_ day: String) -> String {
        Date(dayKey: day)?.formatted(.dateTime.weekday(.narrow).locale(content.wording.locale)) ?? ""
    }
}

private struct BarPlate: View {
    let plate: LoadedBarLayout.Plate

    private var isLift: Bool { plate.session.sport == nil }

    var body: some View {
        let frame = plate.frame
        RoundedRectangle(cornerRadius: min(9, frame.height / 2, frame.width / 2), style: .continuous)
            .fill(isLift ? Color.onAccent : .cardAccent)
            .overlay {
                Image(systemName: plate.session.sport?.symbol ?? Symbol.equipment)
                    .font(.card(min(17, frame.width * 0.56)))
                    .foregroundStyle(isLift ? Color.cardAccent : .onAccent)
            }
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
    }
}

// MARK: - 2. The road to race day

/// Where the plan's weeks, the flag and the week's own words go.
struct RoadLayout: Equatable {

    /// Where the words end, or begin in the plan's first weeks, and the line they stand on.
    struct Words: Equatable {
        let edge: CGFloat
        let bottom: CGFloat
        let isLeading: Bool
    }

    static let floor: CGFloat = 389
    static let tallest: CGFloat = 200
    static let flagTop: CGFloat = 151
    static let flagSize = CGSize(width: 29, height: 23)
    /// Room for "Week 12" and "8:05 hours" under it.
    private static let wordsWidth: CGFloat = 90

    private(set) var bars: [CGRect] = []
    private(set) var pole: CGPoint?
    private(set) var fliesLeft = true
    private(set) var words = Words(edge: 0, bottom: 0, isLeading: true)

    init(_ content: RacePlanShareContent, width: CGFloat = RacePlanShareCardView.size.width) {
        let margin = CardMetrics.margin
        let count = CGFloat(max(content.road.count, 1))
        let gap: CGFloat = count > 40 ? 1.5 : 2.7
        let barWidth = (width - 2 * margin - gap * (count - 1)) / count
        let most = CGFloat(max(content.road.max() ?? 1, 1))
        bars = content.road.enumerated().map { index, minutes in
            // A week with nothing done keeps its place on the road.
            let height = max(4, Self.tallest * CGFloat(minutes) / most)
            return CGRect(x: margin + CGFloat(index) * (barWidth + gap), y: Self.floor - height, width: barWidth, height: height)
        }
        if let place = content.racePlace, bars.indices.contains(place) {
            pole = CGPoint(x: bars[place].maxX - 1.5, y: bars[place].minY - 5)
            fliesLeft = bars[place].maxX - Self.flagSize.width > margin
        }
        guard bars.indices.contains(content.number - 1) else { return }
        let bar = bars[content.number - 1]
        let isLeading = bar.maxX - Self.wordsWidth < margin
        var edge = isLeading ? bar.minX : bar.maxX
        // Close to the race the words stand clear of the flag.
        if !isLeading, fliesLeft, let pole { edge = min(edge, pole.x - Self.flagSize.width - 5) }
        let span = isLeading ? edge...(edge + Self.wordsWidth) : (edge - Self.wordsWidth)...edge
        let under = bars.filter { $0.maxX > span.lowerBound && $0.minX < span.upperBound } + [bar]
        words = Words(edge: edge, bottom: (under.map(\.minY).min() ?? bar.minY) - 5, isLeading: isLeading)
    }
}

private struct RoadToRaceCard: View {
    let content: RacePlanShareContent

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let layout = RoadLayout(content)
        ZStack(alignment: .topLeading) {
            CardGround()
            title
                .padding(.horizontal, CardMetrics.margin)
                .padding(.top, 18)
            ForEach(Array(layout.bars.enumerated()), id: \.offset) { index, bar in
                RoundedRectangle(cornerRadius: min(4, bar.width / 2, bar.height / 2), style: .continuous)
                    .fill(color(at: index))
                    .frame(width: bar.width, height: bar.height)
                    .position(x: bar.midX, y: bar.midY)
            }
            if let pole = layout.pole { RaceFlag(pole: pole, fliesLeft: layout.fliesLeft).fill(Color.inkPrimary) }
            words(layout.words)
            CardWordmark()
                .padding(.horizontal, CardMetrics.margin)
                .padding(.bottom, CardMetrics.foot)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .foregroundStyle(Color.inkPrimary)
    }

    private var title: some View {
        let headline = content.headline
        return VStack(alignment: .leading, spacing: 2) {
            if let figure = headline.figure {
                CardHeadline(figure: figure, words: headline.words, size: 100, wordSize: 35).padding(.leading, -4)
            } else {
                Text(verbatim: headline.words).font(.card(46, .heavy)).tracking(-1.3).lineLimit(1).minimumScaleFactor(0.5)
            }
            if let detail = headline.detail {
                Text(verbatim: detail).font(.card(21)).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
    }

    private func words(_ place: RoadLayout.Words) -> some View {
        let width = RacePlanShareCardView.size.width
        return VStack(alignment: place.isLeading ? .leading : .trailing, spacing: 0) {
            Text(verbatim: content.weekWords).font(.card(16, .heavy))
            if let hours = content.hoursWords {
                Text(verbatim: hours).font(.card(13, .semibold)).foregroundStyle(Color.inkSecondary)
            }
        }
        .fixedSize()
        .padding(.leading, place.isLeading ? place.edge : 0)
        .padding(.trailing, place.isLeading ? 0 : width - place.edge)
        .frame(width: width, height: max(place.bottom, 0), alignment: place.isLeading ? .bottomLeading : .bottomTrailing)
    }

    private func color(at index: Int) -> Color {
        if index == content.number - 1 { return .cardAccent }
        return index < content.number && content.road[index] > 0 ? .doneMark : .cardGray(colorScheme)
    }
}

private struct RaceFlag: Shape {
    let pole: CGPoint
    let fliesLeft: Bool

    func path(in rect: CGRect) -> Path {
        let top = RoadLayout.flagTop
        let flag = RoadLayout.flagSize
        let staff = Path(roundedRect: CGRect(x: pole.x - 1.5, y: top, width: 3, height: max(pole.y - top, flag.height)), cornerRadius: 1.5)
        var cloth = Path()
        cloth.move(to: CGPoint(x: pole.x, y: top))
        cloth.addLine(to: CGPoint(x: pole.x + (fliesLeft ? -flag.width : flag.width), y: top + flag.height / 2))
        cloth.addLine(to: CGPoint(x: pole.x, y: top + flag.height))
        cloth.closeSubpath()
        // Joined, because where two shapes of one path overlap they can cancel out.
        return staff.union(cloth)
    }
}

// MARK: - 3. A band for each sport

private struct SportBandsCard: View {
    let content: RacePlanShareContent

    private static let header: CGFloat = 69
    private static let shortest: CGFloat = 68

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let sports = content.sports
        let heights = Self.heights(sports.map(\.minutes), in: RacePlanShareCardView.size.height - Self.header, shortest: Self.shortest)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: content.weekAndHours).font(.card(20, .heavy)).tracking(-0.4)
                    Text(verbatim: content.countdownWords ?? content.placeWords)
                        .font(.card(14, .semibold)).foregroundStyle(Color.inkSecondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                CardMark(size: 38)
            }
            .padding(.horizontal, CardMetrics.margin)
            .frame(height: Self.header)
            ForEach(Array(zip(sports, heights)), id: \.0.id) { total, height in band(total, height) }
        }
        .foregroundStyle(Color.inkPrimary)
        .background { CardGround() }
    }

    private func band(_ total: RacePlanShareContent.SportTotal, _ height: CGFloat) -> some View {
        let size = min(99, height - 28)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: total.sport.title).font(.card(17, .heavy))
                Text(verbatim: content.wording.hours(total.minutes))
                    .font(.cardFigure(size))
                    .tracking(-size / 22)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: size * 0.86)
            }
            Spacer(minLength: 0)
            Image(systemName: total.sport.symbol)
                .font(.card(min(84, height * 0.56), .semibold))
                .fixedSize()
                .layoutPriority(1)
        }
        .padding(.horizontal, CardMetrics.margin)
        .frame(height: height)
        .foregroundStyle(total.sport == .run ? Color.onAccent : .inkPrimary)
        .background(ground(of: total.sport))
    }

    private func ground(of sport: PlanSport) -> Color {
        switch sport {
        case .swim: .cardGray(colorScheme)
        case .ride: .doneMark
        case .run: .cardAccent
        }
    }

    /// Each as tall as its share of the time, except that a short one keeps room for its words.
    static func heights(_ minutes: [Int], in height: CGFloat, shortest: CGFloat) -> [CGFloat] {
        var fixed: Set<Int> = []
        while true {
            let room = height - CGFloat(fixed.count) * shortest
            let total = CGFloat(minutes.indices.filter { !fixed.contains($0) }.reduce(0) { $0 + minutes[$1] })
            let heights = minutes.indices.map { fixed.contains($0) ? shortest : room * CGFloat(minutes[$0]) / max(total, 1) }
            let short = heights.indices.filter { !fixed.contains($0) && heights[$0] < shortest }
            if short.isEmpty { return heights }
            fixed.formUnion(short)
        }
    }
}

/// The app's own background, a shade off a feed's in light and in dark.
private struct CardGround: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View { colorScheme == .dark ? Color.surface : .canvas }
}

private extension Color {
    /// The app's accent, by its asset's name: `ImageRenderer` draws `Color.accentColor` in the system's blue.
    static let cardAccent = Color("AccentColor")
    /// Solid, because a fill you can see through changes with what is under it.
    static func cardGray(_ colorScheme: ColorScheme) -> Color {
        Color(uiColor: colorScheme == .dark ? .systemGray3 : .systemGray4)
    }
}

// MARK: - Previews

private struct RacePlanShareCardPreview: View {
    let content: RacePlanShareContent

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                ForEach(content.cards) { RacePlanShareCardView(content: content, card: $0) }
            }
        }
    }
}

#Preview("Light") { RacePlanShareCardPreview(content: .mock) }
#Preview("Dark") { RacePlanShareCardPreview(content: .mock).preferredColorScheme(.dark) }
#Preview("Race week") {
    RacePlanShareCardPreview(content: .mock(.raceWeek(.half), number: 27, sessions: [
        .init(day: "2027-07-06", sport: .swim, minutes: 30), .init(day: "2027-07-08", sport: .run, minutes: 20)
    ]))
}
#Preview("A year without a race") { RacePlanShareCardPreview(content: .mock(.noRace, number: 3, count: 52)) }
