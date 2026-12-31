//
//  DayStrip.swift
//  Compound
//

import SwiftUI

/// The days as rings, a week to a page. Turning a page only looks: a tap picks the day.
struct DayStrip: View {
    @Binding var selection: Date
    let today: Date
    /// What each day holds, by its start.
    let markers: [Date: CalendarDayMarker]

    @State private var page: Int?

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(DayWeeks.pages(showing: selection, today: today)), id: \.self) { page in
                    DayRings(days: rings(onPage: page), selection: $selection)
                        .padding(.horizontal, PlateMetrics.gap)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .frame(height: DayRings.height)
        .onAppear {
            if page == nil { page = DayWeeks.page(of: selection, today: today) }
        }
        // A day picked in the calendar, or midnight.
        .onChange(of: DayWeeks.page(of: selection, today: today)) { _, picked in
            withReducedMotionAnimation(.plate) { page = picked }
        }
    }

    private func rings(onPage page: Int) -> [DayRing] {
        DayWeeks.days(onPage: page, today: today).map { day in
            let marker = markers[day]
            return DayRing(
                id: day,
                // On any other week the letter doesn't say which day it is.
                letter: page == 0 ? day.formatted(.dateTime.weekday(.narrow)) : day.formatted(.dateTime.day()),
                spoken: day.formatted(.dateTime.weekday(.wide).month(.wide).day()),
                value: marker?.accessibilityDescription ?? String(localized: "Nothing Logged"),
                fraction: marker?.fraction ?? 0
            )
        }
    }
}

#Preview {
    @Previewable @State var selection = Calendar.current.startOfDay(for: .now)
    let today = Calendar.current.startOfDay(for: .now)
    let markers = (0..<20).reduce(into: [Date: CalendarDayMarker]()) { markers, offset in
        guard let day = Calendar.current.date(byAdding: .day, value: -offset, to: today) else { return }
        markers[day] = .goalProgress(value: Double(500 + offset * 90), goal: 2300, grace: 100)
    }
    DayStrip(selection: $selection, today: today, markers: markers)
        .frame(maxHeight: .infinity)
        .background(.canvas)
}
