import ExpoModulesCore
import QuickCharts
import SwiftUI

struct ReadingRecord: Record {
  /// Milliseconds since 1970.
  @Field var at: Double = 0
  @Field var value: Double = 0
  /// The band around the value; both or neither.
  @Field var lower: Double?
  @Field var upper: Double?

  var date: Date { Date(timeIntervalSince1970: at / 1000) }
}

struct SeriesRecord: Record {
  @Field var name: String = ""
  @Field var readings: [ReadingRecord] = []
  @Field var color: Color?
  /// In a combo chart, a line over the other series' bars.
  @Field var isLine: Bool = false

  var timeSeries: TimeSeries {
    TimeSeries(
      name: name,
      data: readings.map { TimeSeriesDatapoint(id: "\(name)-\($0.at)", date: $0.date, value: $0.value) },
      band: readings.compactMap { reading in
        guard let lower = reading.lower, let upper = reading.upper else { return nil }
        return TimeSeriesBandDatapoint(id: "\(name)-\(reading.at)-band", date: reading.date, lower: lower, upper: upper)
      }
    )
  }
}

enum SeriesChartKind: String, Enumerable {
  case line
  case bar
  case stackedBar
  case combo
  /// A square a day, a week to a column.
  case contribution
}

struct ChartRecord: Record {
  @Field var kind: SeriesChartKind = .line
  @Field var series: [SeriesRecord] = []
  /// Whether readings are a day's total, added up and shown as a daily average, rather than averaged.
  @Field var isTotal: Bool = false
  @Field var unit: String = ""
  @Field var decimals: Int = 1
  @Field var goal: Double?
  @Field var height: Double = 220
  /// What VoiceOver calls the chart.
  @Field var title: String = ""

  var colors: [Color] { series.map { $0.color ?? .accentColor } }

  var configuration: ChartConfiguration {
    ChartConfiguration(
      aggregation: isTotal ? .sum : .average,
      summary: isTotal ? .dailyAverage : .combined,
      unit: unit,
      valueFormat: .number.precision(.fractionLength(decimals)),
      // There is at most a reading a day, so a day's range would show one point.
      availableScales: [.week, .month, .sixMonths, .year],
      initialScale: initialScale,
      seriesColors: colors.isEmpty ? [.accentColor] : colors,
      goal: goal,
      height: height,
      accessibilityTitle: title
    )
  }

  /// A chart opens on the calendar's week, which holds next to nothing early in it, or after a few days off.
  private var initialScale: TimeScale {
    guard let week = Calendar.current.dateInterval(of: .weekOfYear, for: .now) else { return .week }
    let readings = series.map { $0.readings.filter { week.contains($0.date) }.count }.max() ?? 0
    return readings < 3 ? .month : .week
  }

  /// QuickCharts reads its configuration once, so a new one needs a new chart.
  var identity: String { "\(kind.rawValue)|\(isTotal)|\(unit)|\(decimals)|\(goal ?? -1)|\(series.map(\.name))" }
}

/// A row under a chart. Tapping one with a `day` marks that day's readings on the chart.
struct ChartRowRecord: Record {
  @Field var title: String = ""
  @Field var value: String = ""
  @Field var unit: String = ""
  @Field var day: Double?
}
