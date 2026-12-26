import ExpoModulesCore
import ExpoUI

public class CompoundChartsModule: Module {
  public func definition() -> ModuleDefinition {
    Name("CompoundCharts")

    ExpoUIView(SeriesChartView.self)
    ExpoUIView(ChartScreenView.self)
    ExpoUIView(ThumbnailView.self)
  }
}
