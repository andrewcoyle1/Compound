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

/// The week strip's days, a month to a page, over what that month came to. A tap opens the day.
struct CalendarView: View {

    @State var presenter: CalendarPresenter

    /// The month on the page. Kept here, because the scroll view writes it.
    @State private var page: Date?

    private static let gap = Spacing.xs
    private static let mostWeeks: CGFloat = 6
    /// Room for six weeks, so that nothing jumps between a short month and a long one.
    private static let pageHeight = mostWeeks * DayRings.height + (mostWeeks - 1) * gap + 2 * PlateMetrics.padding
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.s) {
                header
                weekdays
                pages
            }
            .padding(.top, Spacing.xl)
            .padding(.bottom, Spacing.s)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .footCard(phase: presenter.food) { foot }
        .onAppear {
            if page == nil { page = presenter.shownMonth }
            presenter.onViewAppear()
        }
        .onDisappear { presenter.onViewDisappear() }
        .onChange(of: page) { _, shown in
            if let shown { presenter.onMonthShown(shown) }
        }
        .sensoryFeedback(.selection, trigger: presenter.shownMonth)
        .presentationDragIndicator(.visible)
    }

    // MARK: - The month's name

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Text(verbatim: presenter.title)
                .plateFont(.title)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !presenter.isThisMonth {
                Button("Today") { turn(to: presenter.currentMonth) }
                    .buttonStyle(PickStyle(isPicked: false))
                    .transition(.opacity)
            }
            turnButton("Month Before", symbol: Symbol.back, by: -1)
            turnButton("Month After", symbol: "chevron.right", by: 1)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.leading, Spacing.xl)
        .padding(.trailing, Spacing.l)
        .reducedMotionAnimation(.quick, value: presenter.isThisMonth)
    }

    private func turnButton(_ title: LocalizedStringKey, symbol: String, by offset: Int) -> some View {
        let month = presenter.month(by: offset)
        return Button(title, systemImage: symbol) { turn(to: month) }
            .buttonStyle(.plateRoundOnCanvas)
            .disabled(month == nil)
    }

    private func turn(to month: Date?) {
        guard let month else { return }
        withReducedMotionAnimation(.plate) { page = month }
    }

    // MARK: - The days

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

    private var pages: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(presenter.months, id: \.start) { month in
                    MonthOfRings(presenter: presenter, month: month, columns: columns, gap: Self.gap)
                        .padding(.vertical, PlateMetrics.padding)
                        .padding(.horizontal, Spacing.s)
                        .plateSurface()
                        .padding(.horizontal, Spacing.l)
                        .containerRelativeFrame(.horizontal)
                        // The next month is built before it is turned to.
                        .accessibilityHidden(month.start != presenter.shownMonth)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .frame(height: Self.pageHeight)
    }

    // MARK: - What the month came to

    private var foot: some View {
        FootFigure(figure: presenter.averageText, detail: presenter.averageDetail, method: .monthAverage) {
            if let logged = presenter.loggedText {
                VStack(alignment: .trailing, spacing: 0) {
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

    /// Tall enough for a month's name, six weeks and the card at the foot.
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
            .sheetConfig(config: ResizableSheetConfig(detents: [.height(Self.calendarSheetHeight), .large], dragIndicator: .visible)),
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
