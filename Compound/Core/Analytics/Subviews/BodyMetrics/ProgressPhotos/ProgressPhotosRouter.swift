import SwiftUI

@MainActor
protocol ProgressPhotosRouter: ShareSheetRouter {
    func showProgressPhotoCompareView(delegate: ProgressPhotoCompareDelegate)
}

extension CoreRouter: ProgressPhotosRouter { }
