import SwiftUI

@MainActor
protocol BarcodeScannerRouter: GlobalRouter {
    func showCreateFoodView(delegate: CreateFoodDelegate)
}

extension CoreRouter: BarcodeScannerRouter { }
