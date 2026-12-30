import ExpoModulesCore
import ExpoUI

public class CompoundViewsModule: Module {
  public func definition() -> ModuleDefinition {
    Name("CompoundViews")

    ExpoUIView(CalendarStripView.self)
    ExpoUIView(TopBarView.self)
    ExpoUIView(FootButtonView.self)
    ExpoUIView(SheetLockView.self)
    ExpoUIView(SearchFocusView.self)
    ExpoUIView(FlowView.self)
    ExpoUIView(ReadableWidthView.self)
    ExpoUIView(StageScreenView.self)
    ExpoUIView(RibbonView.self)
    ExpoUIView(EntranceView.self)
    ExpoUIView(FillBarView.self)
    ExpoUIView(MacroBarView.self)
    ExpoUIView(PopInView.self)
    ExpoUIView(PlatesScreenView.self)
    ExpoUIView(PlateGridView.self)
    ExpoUIView(PlateView.self)
    ExpoUIView(PlatePageView.self)
    ExpoUIView(TrayScreenView.self)
    ExpoUIView(TileView.self)
    ExpoUIView(LiftView.self)
    ExpoUIView(CardGridView.self)
    ExpoUIView(RingView.self)
    ExpoUIView(TimerBarView.self)
    ExpoUIView(TargetGridView.self)
    ExpoUIView(FoodScannerView.self)
    ExpoUIView(StorePlansView.self)

    AsyncFunction("readText") { (photo: URL) in
      try readText(in: photo)
    }

    AsyncFunction("playChime") { @MainActor () async throws in
      try Chime.play()
    }

    AsyncFunction("renderShareCard") { @MainActor (card: ShareCard) async throws -> URL in
      try await card.render()
    }
  }
}
