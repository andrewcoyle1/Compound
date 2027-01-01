//
//  CalendarView.swift
//  Compound
//
//  Created by Andrew Coyle on 16/10/2025.
//

import SwiftUI

struct CalendarDelegate {
    /// The day the host is on, so the calendar opens at its month.
    var selectedDate: Date = .now
    var onDateSelected: (Date) -> Void
    /// Same map the week strip uses, so both mark days the same way.
    var markersByDay: () -> [Date: CalendarDayMarker] = { [:] }
}

/// The week strip's days, month under month, over what the month at the top came to. The scroll settles
/// on a month, and a tap opens the day.
struct CalendarView: View {

    @State var presenter: CalendarPresenter

    /// The month at the top. Kept here, because the scroll view writes it.
    @State private var topMonth: Date?
    /// Until it is on the month it opens at, what it scrolls past is not what is being looked at.
    @State private var isOpen = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let gap = Spacing.xs
    private static let mostWeeks: CGFloat = 6
    /// Six weeks of rings, the most a month has.
    private static let mostRings = mostWeeks * DayRings.height + (mostWeeks - 1) * gap
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        // Opening goes through a proxy: `scrollPosition(id:)` can't open on a month the lazy stack hasn't built.
        ScrollViewReader { proxy in
            months
                .safeAreaInset(edge: .top, spacing: 0) { header(proxy) }
                .task {
                    // After the first layout, and with no animation: this is where it opens, not a movement.
                    await Task.yield()
                    bringToTop(presenter.shownMonth, proxy)
                    await Task.yield()
                    isOpen = true
                }
        }
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .footCard(phase: presenter.food) { foot }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .onChange(of: topMonth) { _, shown in
            if isOpen, let shown { presenter.onMonthShown(shown) }
        }
        .sensoryFeedback(.selection, trigger: presenter.shownMonth)
        .presentationDragIndicator(.visible)
    }

    /// The proxy moves it, and never tells `topMonth`.
    private func bringToTop(_ month: Date, _ proxy: ScrollViewProxy) {
        topMonth = month
        proxy.scrollTo(month, anchor: .top)
    }

    // MARK: - The top

    private func header(_ proxy: ScrollViewProxy) -> some View {
        VStack(spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Text("Calendar")
                    .plateFont(.title)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Today") {
                    withReducedMotionAnimation(.plate) { bringToTop(presenter.currentMonth, proxy) }
                }
                .buttonStyle(PickStyle(isPicked: false))
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.leading, Spacing.xl)
            .padding(.trailing, Spacing.l)
            weekdays
        }
        .padding(.top, Spacing.xl)
        .padding(.bottom, Spacing.s)
        .frame(maxWidth: ContentWidth.readable)
        .frame(maxWidth: .infinity)
        .background(Color.canvas)
    }

    private var weekdays: some View {
        LazyVGrid(columns: columns, spacing: 0) {
            ForEach(Array(presenter.weekdays.enumerated()), id: \.offset) { _, name in
                Text(verbatim: name).plateFont(.noteStrong).foregroundStyle(.inkSecondary)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        // Each day says its own weekday.
        .accessibilityHidden(true)
        .padding(.horizontal, Spacing.l + Spacing.s)
    }

    // MARK: - The months

    private var months: some View {
        ScrollView {
            LazyVStack(spacing: PlateMetrics.gap) {
                ForEach(presenter.months, id: \.start) { month in
                    if month.start == presenter.months.last?.start {
                        // Room under the last one, so that it can come to the top too.
                        plate(month).containerRelativeFrame(.vertical, alignment: .top) { length, _ in max(length, Self.mostRings) }
                    } else {
                        plate(month)
                    }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, Spacing.l)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
        }
        .modifier(SettlesOnAMonth())
        .scrollPosition(id: $topMonth, anchor: .top)
        .scrollIndicators(.hidden)
    }

    private func plate(_ month: HabitMonth) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(verbatim: presenter.title(of: month.start))
                .plateFont(.plateTitle)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, Spacing.s)
            MonthOfRings(presenter: presenter, month: month, columns: columns, gap: Self.gap)
        }
        .padding(.vertical, PlateMetrics.padding)
        .padding(.horizontal, Spacing.s)
        .plateSurface()
    }

    // MARK: - What the month came to

    private var foot: some View {
        FootFigure(figure: presenter.averageText, detail: presenter.averageDetail, method: .monthAverage) {
            if let logged = presenter.loggedText {
                // At the largest sizes it goes under the average, not beside it.
                VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                    Text(verbatim: logged)
                        .plateFont(.figureSmall)
                        .contentTransition(.numericText())
                    Text("days logged").plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                .lineLimit(1)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// As far as it is thrown, and then onto a month. Not at the largest text sizes: the foot card leaves less
/// than a month's height there, and settling would keep the last weeks out of reach.
private struct SettlesOnAMonth: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            content
        } else {
            content.scrollTargetBehavior(.viewAligned(limitBehavior: .never))
        }
    }
}

/// One month's days, each the ring the week strip draws.
private struct MonthOfRings: View {
    let presenter: CalendarPresenter
    let month: HabitMonth
    let columns: [GridItem]
    let gap: CGFloat

    @Namespace private var dots

    var body: some View {
        LazyVGrid(columns: columns, spacing: gap) {
            ForEach(0..<month.leading, id: \.self) { _ in
                Color.clear.accessibilityHidden(true)
            }
            ForEach(Array(month.days.enumerated()), id: \.element) { index, day in
                Button { presenter.onDatePressed(day) } label: {
                    DayRingCell(
                        day: presenter.ring(for: day),
                        isPicked: day == presenter.selectedDay,
                        isStrong: day == presenter.today,
                        hasRing: presenter.hasRing(day),
                        index: index,
                        dots: dots
                    )
                }
                .dayRingButton(presenter.ring(for: day), isPicked: day == presenter.selectedDay)
            }
        }
        // The rings can't grow: seven of them share the width.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

extension CoreBuilder {

    func calendarView(router: AnyRouter, delegate: CalendarDelegate) -> some View {
        CalendarView(
            presenter: CalendarPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }

}

extension CoreRouter {

    /// Tall enough for the top, a month of six weeks and the card at the foot.
    static let calendarSheetHeight: CGFloat = 620

    /// `onDidDismiss` runs after the router has finished tearing the sheet down, which is the
    /// only safe point to present another screen in response to the selection — anything
    /// presented before that is swept away by the router's clean-up pass.
    func showCalendarViewZoom(
        delegate: CalendarDelegate,
        onDismiss: (() -> Void)? = nil,
        onDidDismiss: (() -> Void)? = nil,
        transitionId: String?,
        namespace: Namespace.ID
    ) {
        router.showScreenWithZoomTransition(
            // A solid background, because iOS zooms a glass button into a glass sheet by melting one
            // into the other, and leaves a drop of glass above the sheet's top edge for a moment.
            .sheetConfig(config: ResizableSheetConfig(
                detents: [.height(Self.calendarSheetHeight), .large],
                dragIndicator: .visible,
                background: .custom(Color.canvas)
            )),
            onDismiss: onDismiss,
            onDidDismiss: onDidDismiss,
            transitionID: transitionId,
            namespace: namespace) { router in
                builder.calendarView(router: router, delegate: delegate)
            }
    }
}

// MARK: - Previews

/// Previews without `DevPreview`, whose container opens eighteen SwiftData stores in `init`.
@MainActor
private struct PreviewCalendarInteractor: CalendarInteractor {
    var foodDays: FoodDays { FoodDays(meals: [.mock]) { _ in 2_300 } }
    func trackEvent(event: LoggableEvent) { }
    func trackScreenEvent(event: LoggableEvent) { }
}

@MainActor
private struct PreviewCalendarRouter: CalendarRouter {
    let router: AnyRouter
}

@MainActor
private func previewCalendarDelegate() -> CalendarDelegate {
    CalendarDelegate(
        selectedDate: .now,
        onDateSelected: { _ in },
        markersByDay: {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: .now)
            return (-40...0).reduce(into: [Date: CalendarDayMarker]()) { markers, offset in
                guard offset % 6 != 0, let day = calendar.date(byAdding: .day, value: offset, to: today) else { return }
                markers[day] = .goalProgress(value: Double(1200 + (-offset * 97) % 1400), goal: 2200, grace: 100)
            }
        }
    )
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            RouterView { router in
                CalendarView(
                    presenter: CalendarPresenter(
                        interactor: PreviewCalendarInteractor(),
                        router: PreviewCalendarRouter(router: router),
                        delegate: previewCalendarDelegate()
                    )
                )
            }
            .presentationDetents([.height(CoreRouter.calendarSheetHeight), .large])
        }
}
