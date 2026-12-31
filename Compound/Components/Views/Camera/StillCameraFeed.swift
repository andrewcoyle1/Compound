//
//  StillCameraFeed.swift
//  Compound
//

import AVFoundation
import SwiftUI

/// What a `StillCamera` sees, filling the room it is given.
struct StillCameraFeed: UIViewRepresentable {
    let session: AVCaptureSession
    /// Turned to match the screen only once it is running: until then there is nothing to turn.
    let isRunning: Bool
    /// How far the picture is turned, for a photo the same way up.
    let onTurn: (CGFloat) -> Void

    func makeUIView(context: Context) -> FeedView {
        let view = FeedView()
        view.show(session)
        return view
    }

    func updateUIView(_ view: FeedView, context: Context) {
        view.onTurn = onTurn
        if isRunning { view.followRotation() }
    }

    final class FeedView: UIView {
        var onTurn: ((CGFloat) -> Void)?
        private var rotation: AVCaptureDevice.RotationCoordinator?
        private var observation: NSKeyValueObservation?

        // The view's own layer, so that it grows with the panel in one movement.
        override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        private var feed: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }

        func show(_ session: AVCaptureSession) {
            feed?.videoGravity = .resizeAspectFill
            feed?.session = session
        }

        func followRotation() {
            guard rotation == nil, let device = StillCamera.device else { return }
            let rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: feed)
            self.rotation = rotation
            turn(to: rotation.videoRotationAngleForHorizonLevelPreview)
            observation = rotation.observe(\.videoRotationAngleForHorizonLevelPreview, options: .new) { [weak self] _, change in
                guard let angle = change.newValue else { return }
                Task { @MainActor in self?.turn(to: angle) }
            }
        }

        private func turn(to angle: CGFloat) {
            guard let connection = feed?.connection, connection.isVideoRotationAngleSupported(angle) else { return }
            connection.videoRotationAngle = angle
            // Not while SwiftUI is still laying this view out.
            Task { onTurn?(angle) }
        }
    }
}
