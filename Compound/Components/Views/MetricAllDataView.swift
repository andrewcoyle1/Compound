//
//  MetricAllDataView.swift
//  Compound
//
//  Created by Andrew Coyle on 19/09/2026.
//

import SwiftUI

/// Every entry of a metric, newest first, by month: the day, and the value that leads. The page behind
/// `AllEntriesPlate`, sharing its presenter. An entry kept here is deleted from the foot once it is tapped.
struct MetricAllDataView<Presenter: MetricDetailPresenter>: View {

    let presenter: Presenter

    @State private var pickedId: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private struct Month: Identifiable {
        let id: Date
        let entries: [Presenter.Entry]
    }

    private var months: [Month] {
        let calendar = Calendar.current
        let byMonth = Dictionary(grouping: presenter.entries) { entry in
            calendar.dateInterval(of: .month, for: entry.date)?.start ?? entry.date
        }
        return byMonth.keys.sorted(by: >).map { month in
            Month(id: month, entries: byMonth[month, default: []].sorted { $0.date > $1.date })
        }
    }

    var body: some View {
        let configuration = presenter.configuration
        let months = months

        ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: PlateMetrics.gap) {
                ForEach(months) { month in
                    Section {
                        ForEach(month.entries) { plate($0, configuration: configuration) }
                    } header: {
                        Text(month.id, format: .dateTime.month(.wide).year())
                            .plateFont(.plateTitle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, Spacing.s)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.bottom, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .overlay {
            // Deleting the last entry leaves nothing.
            if months.isEmpty {
                EmptyPlate(title: configuration.title, detail: configuration.emptyStateMessage)
                    .padding(.horizontal, Spacing.l)
            }
        }
        .navigationTitle("Every Entry")
        .navigationSubtitle(Text(verbatim: configuration.title))
        .navigationBarTitleDisplayMode(.inline)
        // Not a foot card, which would start the page again at the top when it came and went.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let picked { foot(picked, configuration: configuration) }
        }
    }

    private func foot(_ entry: Presenter.Entry, configuration: MetricConfiguration) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: value(of: entry, configuration: configuration)).plateFont(.plateTitle)
                Text(entry.date, format: .dateTime.weekday(.wide).month(.wide).day())
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
            Button("Delete", systemImage: Symbol.delete, role: .destructive) {
                pickedId = nil
                Task { await presenter.onDeleteEntry(entry) }
            }
            .buttonStyle(.plateQuietWide)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.l)
        .background(Color.surface.ignoresSafeArea(edges: .bottom))
    }

    private var picked: Presenter.Entry? {
        presenter.entries.first { $0.id == pickedId }
    }

    /// A day of macros says three values, so it takes the whole width.
    private var columns: [GridItem] {
        let isLong = presenter.entries.first.map { presenter.displayValue(for: $0).count > 8 } ?? false
        let count = isLong || dynamicTypeSize.isAccessibilitySize ? 1 : 3
        return Array(repeating: GridItem(.flexible(), spacing: PlateMetrics.gap), count: count)
    }

    private func value(of entry: Presenter.Entry, configuration: MetricConfiguration) -> String {
        let figure = presenter.displayValue(for: entry)
        return configuration.unitText.isEmpty ? figure : "\(figure) \(configuration.unitText)"
    }

    /// Only entries stored here can be deleted, so only they can be picked; the rest show values derived
    /// from meals, workouts or the profile.
    @ViewBuilder
    private func plate(_ entry: Presenter.Entry, configuration: MetricConfiguration) -> some View {
        if presenter.supportsDeletion {
            let isPicked = entry.id == pickedId
            Button { pickedId = isPicked ? nil : entry.id } label: { face(entry, configuration: configuration, isPicked: isPicked) }
                .buttonStyle(.platePress)
                .accessibilityAddTraits(isPicked ? .isSelected : [])
        } else {
            face(entry, configuration: configuration, isPicked: false)
        }
    }

    private func face(_ entry: Presenter.Entry, configuration: MetricConfiguration, isPicked: Bool) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(entry.date, format: .dateTime.month(.abbreviated).day())
                .plateFont(.note)
                .opacity(0.7)
            Text(verbatim: presenter.displayValue(for: entry)).plateFont(.figure)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.m)
        .plateSurface(isPicked ? .picked : .surface, radius: PlateMetrics.keyRadius)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(entry.date, format: .dateTime.month(.wide).day().year()))
        .accessibilityValue(Text(verbatim: value(of: entry, configuration: configuration)))
    }
}
