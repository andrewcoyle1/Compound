import ExpoModulesCore
import ExpoUI

public class CompoundViewsModule: Module {
  public func definition() -> ModuleDefinition {
    Name("CompoundViews")

    ExpoUIView(CalendarStripView.self)
    ExpoUIView(TopBarView.self)
    ExpoUIView(FlowView.self)
  }
}
