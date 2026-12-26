import ExpoModulesCore
import ExpoUI
import QuickCharts
import SwiftUI

/// One of QuickCharts' scrolling charts.
struct SeriesChart: View {
  let chart: ChartRecord
  /// Zero until it is laid out. A chart keeps its scroll offset in points when it is resized, which
  /// scrolls it to dates without readings, so it is made at its width and made again at a new one.
  @State private var width: CGFloat = 0

  var body: some View {
    Group {
      if width > 0 {
        plot.id("\(chart.identity)|\(width)")
      } else {
        Color.clear.frame(height: chart.height)
      }
    }
    .frame(maxWidth: .infinity)
    .onGeometryChange(for: CGFloat.self) { $0.size.width.rounded() } action: { width = $0 }
  }

  private var plot: some View {
    let data = chart.series.map(\.timeSeries)
    return Group {
      switch chart.kind {
      case .line:
        LineChart(data: data, configuration: chart.configuration)
      case .bar:
        BarChart(data: data, configuration: chart.configuration)
      case .stackedBar:
        StackedBarChart(data: data, configuration: chart.configuration)
      case .combo:
        ComboChart(data: data, lineSeries: Set(chart.series.filter(\.isLine).map(\.name)), configuration: chart.configuration)
      case .contribution:
        ContributionChart(data: data, configuration: chart.configuration)
          .padding(.vertical)
      }
    }
  }
}

final class SeriesChartProps: UIBaseViewProps {
  @Field var chart: ChartRecord = ChartRecord()
}

/// A chart in a row or a card.
struct SeriesChartView: ExpoSwiftUI.View {
  @ObservedObject var props: SeriesChartProps

  var body: some View {
    SeriesChart(chart: props.chart)
  }
}

final class ChartScreenProps: UIBaseViewProps {
  @Field var chart: ChartRecord = ChartRecord()
  @Field var rows: [ChartRowRecord] = []
  /// Behind a "Show More" button; none hides it.
  @Field var moreRows: [ChartRowRecord] = []
}

/// A screen in the style of Health's: the chart edge to edge at the top, its rows, then list sections as children.
struct ChartScreenView: ExpoSwiftUI.View {
  @ObservedObject var props: ChartScreenProps

  var body: some View {
    if props.moreRows.isEmpty {
      ChartScreen(title: props.chart.title) {
        SeriesChart(chart: props.chart)
      } accessories: {
        rows(props.rows)
      } sections: {
        Children()
      }
    } else {
      ChartScreen(title: props.chart.title) {
        SeriesChart(chart: props.chart)
      } accessories: {
        rows(props.rows)
      } moreRows: {
        rows(props.moreRows)
      } sections: {
        Children()
      }
    }
  }

  private func rows(_ rows: [ChartRowRecord]) -> some View {
    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
      ChartValueRow("\(row.title)", value: row.value, unit: row.unit, highlight: row.day.flatMap(highlight))
    }
  }

  private func highlight(day: Double) -> ChartHighlight? {
    let date = Date(timeIntervalSince1970: day / 1000)
    var points: [String: [TimeSeriesDatapoint]] = [:]
    for series in props.chart.series {
      let readings = series.timeSeries.data.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
      if !readings.isEmpty { points[series.name] = readings }
    }
    return points.isEmpty ? nil : ChartHighlight(points: points, color: props.chart.colors.first ?? .accentColor)
  }
}

enum ThumbnailKind: String, Enumerable {
  case line
  case bars
  case combo
}

final class ThumbnailProps: UIBaseViewProps {
  @Field var kind: ThumbnailKind = .line
  @Field var series: [SeriesRecord] = []
  @Field var goal: Double?
  @Field var height: Double = 36
}

/// A small chart that takes no touches, for a card that opens the full one.
struct ThumbnailView: ExpoSwiftUI.View {
  @ObservedObject var props: ThumbnailProps

  var body: some View {
    ChartThumbnail(
      data: props.series.map(\.timeSeries),
      style: style,
      colors: props.series.map { $0.color ?? .accentColor },
      goal: props.goal,
      height: props.height
    )
  }

  private var style: ChartThumbnail.Style {
    switch props.kind {
    case .line: .line
    case .bars: .bars
    case .combo: .combo(lineSeries: Set(props.series.filter(\.isLine).map(\.name)))
    }
  }
}

final class ProgressThumbnailProps: UIBaseViewProps {
  @Field var value: Double = 0
  @Field var target: Double?
  @Field var maximum: Double = 1
  @Field var color: Color = .accentColor
  @Field var height: Double = 36
}

/// One value on its way to a target.
struct ProgressThumbnailView: ExpoSwiftUI.View {
  @ObservedObject var props: ProgressThumbnailProps

  var body: some View {
    ProgressThumbnail(value: props.value, target: props.target, maxValue: props.maximum, color: props.color, height: props.height)
  }
}

final class HabitThumbnailProps: UIBaseViewProps {
  /// Whether it was done, a day at a time, ending today.
  @Field var days: [Bool] = []
  @Field var color: Color = .accentColor
}

/// The last thirty days as squares.
struct HabitThumbnailView: ExpoSwiftUI.View {
  @ObservedObject var props: HabitThumbnailProps

  var body: some View {
    ContributionGridView(
      grid: ContributionGrid(values: props.days.map { $0 ? 1 : 0 }, layout: .packed(rows: 3, columns: 10)),
      color: props.color,
      style: .card()
    )
  }
}
