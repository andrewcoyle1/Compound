//
//  CoachHoldPlates.swift
//  Compound
//
//  What stands where an answer would, when there can't be one now: why, that the question is safe, and
//  what the app can show meanwhile. The buttons that go with each are in `CoachFoot`.
//

import SwiftUI

/// Under a question that can't be answered now.
struct CoachPausePlates: View {
    let pause: CoachPresenter.Pause
    let question: String
    let untilMidnight: String
    let figures: [CoachFigures]
    /// The day the chat is about, "Tuesday", once it is over.
    let day: String
    let onFigures: (CoachFigures) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            switch pause {
            case .outForToday:
                CoachWaitPlate(
                    title: String(localized: "That's \(CoachPresenter.perDay) for today"),
                    detail: String(localized: "More at midnight, in \(untilMidnight). Your question is safe."),
                    question: question
                )
                CoachFiguresGrid(figures: figures, action: onFigures)
            case .waiting(let from, let until):
                CoachWaitPlate(
                    title: String(localized: "One moment"),
                    detail: String(localized: "\(CoachPresenter.perMinute) in a minute is the most. It sends by itself.")
                ) {
                    CoachWaitBar(from: from, until: until)
                }
            case .dayEnded:
                CoachWaitPlate(title: String(localized: "\(day) is over"), detail: String(localized: "Its chat is saved. Go on in today's."))
                CoachLine(
                    symbol: Symbol.move, title: String(localized: "Your question moves with you"),
                    detail: String(localized: "So you don't type it twice.")
                )
            case .down:
                CoachWaitPlate(title: String(localized: "It can't answer now"), detail: String(localized: "Something went wrong on our side."))
            case .noSignal:
                CoachLine(
                    symbol: Symbol.offline, title: String(localized: "Waiting for signal"),
                    detail: String(localized: "Send it when you're back online.")
                )
            case .urgent:
                CoachWaitPlate(title: String(localized: "Don't wait for us"), detail: String(localized: "This needs a person, now. It wasn't sent to the coach."))
                CoachLine(
                    symbol: Symbol.health, title: String(localized: "We're not a doctor"),
                    detail: String(localized: "The coach can't judge this.")
                )
            }
        }
        .settles()
    }
}

/// A question kept on this phone: safe until tomorrow, or ready to be asked.
struct CoachKeptPlates: View {
    let presenter: CoachPresenter
    let kept: KeptQuestion

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if presenter.isKeptWaiting {
                CoachWaitPlate(
                    title: presenter.isOutForToday ? String(localized: "Kept for tomorrow") : String(localized: "Kept for later"),
                    detail: String(localized: "It waits here. You send it when you're ready."),
                    question: kept.text,
                    isKept: true
                )
                if presenter.isOutForToday {
                    CoachFiguresGrid(figures: presenter.figuresNow) { presenter.onFiguresPressed($0) }
                }
            } else {
                Text(verbatim: presenter.keptTitle)
                    .plateFont(.title)
                    .accessibilityAddTraits(.isHeader)
                CoachLine(
                    symbol: Symbol.question, title: kept.text,
                    detail: String(localized: "You kept this \(kept.keptAt.formatted(.relative(presentation: .named)))"),
                    surface: .picked
                )
                CoachLine(symbol: Symbol.edit, title: String(localized: "Change it first")) { presenter.onChangeKeptPressed() }
                CoachLine(symbol: Symbol.delete, title: String(localized: "I don't need it now")) { presenter.onDropKeptPressed() }
                CoachLine(symbol: Symbol.swap, title: String(localized: "Ask something else first")) { presenter.onLeaveKeptPressed() }
                Text("We never send it for you.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .padding(.horizontal, PlateMetrics.padding)
            }
        }
        .settles()
    }
}

/// "3 coach messages left today", as many full as are left.
struct CoachFewLeftPlate: View {
    let left: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("\(left) coach messages left today").plateFont(.plateTitle)
            HStack(spacing: Spacing.s) {
                ForEach(0..<CoachPresenter.fewLeft, id: \.self) { index in
                    let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                    Group {
                        if index < left {
                            shape.fill(.doneMark)
                        } else {
                            shape.strokeBorder(.inkSecondary, style: StrokeStyle(lineWidth: PlateMetrics.dash, dash: PlateMetrics.dashPattern))
                        }
                    }
                    .frame(height: ControlSize.row)
                }
            }
            .accessibilityHidden(true)
            Text("\(CoachPresenter.perDay) a day. You'll rarely see this.")
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .accessibilityElement(children: .combine)
        .settles()
    }
}

// MARK: - Parts

private struct CoachWaitPlate<Extra: View>: View {
    let title: String
    let detail: String
    var question: String?
    var isKept = false
    @ViewBuilder var extra: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title).plateFont(.title)
                Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            if let question {
                Label {
                    Text(verbatim: question).plateFont(.plateTitle)
                } icon: {
                    Image(systemName: isKept ? Symbol.selected : Symbol.question).plateFont(.plateTitle)
                }
                .multilineTextAlignment(.leading)
                .padding(PlateMetrics.padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .plateSurface(isKept ? .picked : .canvas, radius: Radius.l)
            }
            extra
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }
}

private extension CoachWaitPlate where Extra == EmptyView {
    init(title: String, detail: String, question: String? = nil, isKept: Bool = false) {
        self.init(title: title, detail: detail, question: question, isKept: isKept) { EmptyView() }
    }
}

/// How much of the minute has gone.
private struct CoachWaitBar: View {
    let from: Date
    let until: Date

    var body: some View {
        TimelineView(.periodic(from: from, by: 1)) { context in
            let whole = max(1, until.timeIntervalSince(from))
            let gone = min(1, max(0, context.date.timeIntervalSince(from) / whole))
            Capsule()
                .fill(.quietFill)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule().fill(.doneMark).frame(width: proxy.size.width * gone)
                    }
                }
                .frame(height: PlateMetrics.bar)
                .reducedMotionAnimation(.linear(duration: 1), value: gone)
        }
        .accessibilityHidden(true)
    }
}

/// One line with its symbol: something to know, or, with an action, to do.
struct CoachLine: View {
    let symbol: String
    let title: String
    var detail: String?
    var surface: PlateSurface = .surface
    var action: (() -> Void)?

    var body: some View {
        if let action {
            Button(action: action) { face }.buttonStyle(.platePress)
        } else {
            face.accessibilityElement(children: .combine)
        }
    }

    private var face: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: symbol)
                .plateFont(.plateTitle)
                .frame(minWidth: Spacing.xl)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title).plateFont(.plateTitle)
                if let detail {
                    Text(verbatim: detail).plateFont(.note).foregroundStyle(surface.softInk)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide, alignment: .leading)
        .plateSurface(surface)
    }
}

private struct CoachFiguresGrid: View {
    let figures: [CoachFigures]
    let action: (CoachFigures) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("You can see this now")
                .plateFont(.plateTitle)
                .accessibilityAddTraits(.isHeader)
            PlateGrid {
                ForEach(figures, id: \.self) { item in
                    ChoicePlate(title: item.title, detail: item.detail, symbol: item.symbol, isPicked: false) { action(item) }
                }
            }
        }
        .padding(.top, Spacing.s)
    }
}

#Preview("Why it waits") {
    ScrollView {
        VStack(spacing: Spacing.xl) {
            let pauses: [CoachPresenter.Pause] = [
                .outForToday, .waiting(from: .now, until: .now.addingTimeInterval(40)), .dayEnded, .down, .noSignal, .urgent
            ]
            ForEach(Array(pauses.enumerated()), id: \.offset) { _, pause in
                CoachPausePlates(
                    pause: pause, question: "Should I eat more on leg days?", untilMidnight: "6 hours",
                    figures: [.week, .weight], day: "Tuesday"
                ) { _ in }
            }
            CoachFewLeftPlate(left: 3)
        }
        .padding()
    }
    .background(.canvas)
}
