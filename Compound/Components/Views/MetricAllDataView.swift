//
//  MetricAllDataView.swift
//  Compound
//
//  Created by Andrew Coyle on 19/09/2026.
//

import SwiftUI

/// Every entry of a metric, newest first, by month: the day, and the value that leads. The page behind
/// `AllEntriesPlate`, sharing its presenter. A list, for its swipe to delete.
struct MetricAllDataView<Presenter: MetricDetailPresenter>: View {

    let presenter: Presenter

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

        List {
            ForEach(months) { month in
                Section {
                    ForEach(month.entries) { entry in
                        row(entry, configuration: configuration)
                    }
                    // Only screens whose entries are stored here can delete them; the rest show values
                    // derived from meals, workouts or the profile.
                    .onDelete(perform: presenter.supportsDeletion ? { offsets in delete(offsets, from: month.entries) } : nil)
                } header: {
                    Text(month.id, format: .dateTime.month(.wide).year())
                        .plateFont(.plateTitle)
                        .foregroundStyle(.inkPrimary)
                        .textCase(nil)
                }
                .listRowBackground(Color.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.canvas)
        .overlay {
            // Deleting the last entry leaves nothing.
            if months.isEmpty {
                ProgressNote(symbol: Symbol.analytics, title: configuration.title, detail: configuration.emptyStateMessage)
                    .padding(Spacing.l)
            }
        }
        .navigationTitle("Every Entry")
        .navigationSubtitle(Text(verbatim: configuration.title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if presenter.supportsDeletion && !months.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }
        }
    }

    private func row(_ entry: Presenter.Entry, configuration: MetricConfiguration) -> some View {
        AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.s) {
            Text(entry.date, format: .dateTime.weekday(.abbreviated).day())
                .plateFont(.detailStrong)
                .foregroundStyle(.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            // A macro row carries three values ("148 g P · 214 g C · 69.7 g F"), so it scales down to
            // fit on one line rather than wrapping mid-item.
            Figure(
                presenter.displayValue(for: entry),
                unit: configuration.unitText.isEmpty ? nil : configuration.unitText,
                font: .figureSmall
            )
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .frame(minHeight: PlateMetrics.target)
        .accessibilityElement(children: .combine)
    }

    private func delete(_ offsets: IndexSet, from entries: [Presenter.Entry]) {
        let deleted = offsets.map { entries[$0] }
        Task {
            for entry in deleted {
                await presenter.onDeleteEntry(entry)
            }
        }
    }
}
