//
//  CalendarView.swift
//  Compound
//
//  Created by Andrew Coyle on 16/10/2025.
//

import SwiftUI

struct CalendarDelegate {
    /// The day the header is currently on, so the sheet opens there rather than on today.
    var selectedDate: Date = .now

    /// Whether `selectedDate` is drawn as selected. Off for hosts that do not track a selection,
    /// where the sheet is only a date picker.
    var showsSelection: Bool = true
    var onDateSelected: (Date, Date) -> Void
    /// Same map the week strip uses, so both mark days the same way.
    var markersByDay: () -> [Date: CalendarDayMarker] = { [:] }
}

struct CalendarView: View {

    @State var presenter: CalendarPresenter

    /// Scrolling goes through a proxy: `scrollPosition(id:)` can't open on a month the lazy stack hasn't built.
    @State private var scrollProxy: ScrollViewProxy?

    var body: some View {
        monthsScrollView
            .foregroundStyle(.inkPrimary)
            .background(Color.canvas)
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .onAppear { presenter.onViewAppear() }
            .onDisappear { presenter.onViewDisappear() }
            .presentationDragIndicator(.visible)
    }

    private var header: some View {
        HStack {
            Text("Calendar").plateFont(.title).accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.s)
            Button("Today") {
                withReducedMotionAnimation(.standard) {
                    scrollProxy?.scrollTo(presenter.currentMonth, anchor: .top)
                }
            }
            .buttonStyle(PickStyle(isPicked: false))
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.xl)
        .padding(.bottom, Spacing.s)
        .background(Color.canvas)
    }

    private var monthsScrollView: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: PlateMetrics.gap) {
                    ForEach(presenter.months) { month in
                        VStack(alignment: .leading, spacing: Spacing.s) {
                            Text(verbatim: month.title)
                                .plateFont(.plateTitle)
                                .accessibilityAddTraits(.isHeader)
                                .padding(.horizontal, Spacing.s)
                            monthGrid(month)
                        }
                        .padding(PlateMetrics.padding)
                        .plateSurface()
                        .id(month.id)
                    }
                }
                .padding(.horizontal, Spacing.l)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                scrollProxy = proxy
            }
            .task {
                // A hop after the first layout pass: scrolling straight from `onAppear` asks
                // the lazy stack for a month it has not built yet.
                await Task.yield()
                // No animation: this is where the sheet opens, not a movement.
                proxy.scrollTo(presenter.initialMonth, anchor: .top)
            }
        }
    }

    private func monthGrid(_ month: CalendarPresenter.Month) -> some View {
        LazyVGrid(columns: presenter.columns, spacing: Spacing.xs) {
            ForEach(Array(month.days.enumerated()), id: \.offset) { _, day in
                if let day {
                    dayCell(day)
                } else {
                    // Keeps the 1st in its own weekday column.
                    Color.clear
                        .frame(height: 1)
                }
            }
        }
    }

    private func dayCell(_ day: Date) -> some View {
        Button { presenter.onDateSelected(day: day) } label: {
            CalendarDayCell(
                day: day,
                marker: presenter.marker(for: day),
                isToday: presenter.isToday(day),
                isSelected: presenter.isSelected(day)
            )
        }
        .buttonStyle(.platePress)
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

    /// Tall enough for a month title, six week rows and the toolbar. The previous 0.45 fraction
    /// cut the last row off on shorter devices, and the rows grew when they took on the week
    /// strip's weekday letter.
    static let calendarSheetHeight: CGFloat = 520

    func showCalendarView(delegate: CalendarDelegate) {
        router.showScreen(.sheetConfig(config: ResizableSheetConfig(detents: [.height(Self.calendarSheetHeight), .large], dragIndicator: .visible))) { router in
            builder.calendarView(router: router, delegate: delegate)
        }
    }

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

/// `CalendarInteractor` only tracks events and `CalendarRouter` only needs an `AnyRouter`, so the
/// sheet previews without `DevPreview`, whose container opens eighteen SwiftData stores in `init`.
@MainActor
private struct PreviewCalendarInteractor: CalendarInteractor {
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
        onDateSelected: { date, _ in
            print("Date selected: \(date.formatted(date: .abbreviated, time: .omitted))")
        },
        markersByDay: {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: .now)
            return (-40...5).reduce(into: [Date: CalendarDayMarker]()) { markers, offset in
                guard offset % 3 != 0, let day = calendar.date(byAdding: .day, value: offset, to: today) else { return }
                markers[day] = .goalProgress(value: Double(1200 + (offset * 97) % 1400), goal: 2200, grace: 100)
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
