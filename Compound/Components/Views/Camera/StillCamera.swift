//
//  StillCamera.swift
//  Compound
//

import AVFoundation
import UIKit

enum StillCameraError: LocalizedError {
    /// There is no camera, or another app has it.
    case unavailable
    case noPhoto

    var errorDescription: String? {
        switch self {
        case .unavailable: String(localized: "Camera Unavailable")
        case .noPhoto: String(localized: "Unable to Load Photo")
        }
    }
}

/// The back camera, for one still at a time. Its work waits on the hardware, so it is kept off the main actor.
actor StillCamera {
    /// Unsafe only to the compiler, which can't tell that a session may be shown on the main thread while it is
    /// worked elsewhere, as Apple advises. Outside this actor it is handed to the preview layer and nothing else.
    nonisolated(unsafe) let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private var isSetUp = false
    /// Kept until it has answered: Apple doesn't promise that the output holds on to it.
    private var taking: PhotoTaken?

    /// The one with the closest focus comes first: a plate is near. The same one each time it is asked for.
    static var device: AVCaptureDevice? {
        AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back)
            ?? .default(.builtInDualWideCamera, for: .video, position: .back)
            ?? .default(.builtInWideAngleCamera, for: .video, position: .back)
            ?? .default(for: .video)
    }

    static var hasTorch: Bool { device?.hasTorch ?? false }

    func start() throws {
        if !isSetUp { try setUp() }
        if !session.isRunning { session.startRunning() }
    }

    func stop() {
        if session.isRunning { session.stopRunning() }
    }

    private func setUp() throws {
        guard let device = Self.device else { throw StillCameraError.unavailable }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input), session.canAddOutput(output) else { throw StillCameraError.unavailable }
        session.addInput(input)
        session.addOutput(output)
        try device.lockForConfiguration()
        // Several lenses act as one that starts at its widest. This is what Apple's camera calls 1x.
        if let main = device.virtualDeviceSwitchOverVideoZoomFactors.first {
            device.videoZoomFactor = CGFloat(truncating: main)
        }
        device.unlockForConfiguration()
        isSetUp = true
    }

    /// Whether the light is on now.
    func setTorch(on isOn: Bool) throws -> Bool {
        guard let device = Self.device, device.hasTorch else { return false }
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        device.torchMode = isOn ? .on : .off
        return isOn
    }

    /// - Parameter angle: how far the picture on screen is turned, so that the photo is the same way up.
    func photo(turned angle: CGFloat) async throws -> Data {
        // Asking for a photo without a live connection raises an exception that Swift can't catch.
        guard session.isRunning, let connection = output.connection(with: .video), connection.isActive, connection.isEnabled else {
            throw StillCameraError.unavailable
        }
        if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        defer { taking = nil }
        return try await withCheckedThrowingContinuation { continuation in
            let taking = PhotoTaken(continuation: continuation)
            self.taking = taking
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: taking)
        }
    }
}

/// Answers once with the photo.
private final class PhotoTaken: NSObject, AVCapturePhotoCaptureDelegate {
    private let continuation: CheckedContinuation<Data, Error>

    init(continuation: CheckedContinuation<Data, Error>) {
        self.continuation = continuation
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let data = photo.fileDataRepresentation() {
            continuation.resume(returning: data)
        } else {
            continuation.resume(throwing: error ?? StillCameraError.noPhoto)
        }
    }
}

/// A photo cut to what the panel showed of it.
enum CameraCrop {
    /// Plenty to tell foods apart, and a fraction of a full photo's memory.
    static let longestSide: CGFloat = 2_048
    private static let quality: CGFloat = 0.8

    /// The middle of a picture, as far as a frame of this size shows when the picture fills it.
    static func visible(of picture: CGSize, in frame: CGSize) -> CGRect {
        guard picture.width > 0, picture.height > 0, frame.width > 0, frame.height > 0 else {
            return CGRect(origin: .zero, size: picture)
        }
        let scale = max(frame.width / picture.width, frame.height / picture.height)
        let size = CGSize(width: frame.width / scale, height: frame.height / scale)
        return CGRect(
            x: (picture.width - size.width) / 2,
            y: (picture.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }

    /// A photo to send, no larger than it needs to be: one from the library can be many times that.
    @concurrent
    static func jpeg(of photo: UIImage) async -> Data? {
        let size = CGSize(width: photo.size.width * photo.scale, height: photo.size.height * photo.scale)
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = longestSide / max(size.width, size.height)
        guard scale < 1 else { return photo.jpegData(compressionQuality: quality) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let small = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: small, format: format).jpegData(withCompressionQuality: quality) { _ in
            photo.draw(in: CGRect(origin: .zero, size: small))
        }
    }

    /// The right way up, cut and made no larger than it needs to be. Off the main actor: a photo is large.
    @concurrent
    static func image(from data: Data, shownIn frame: CGSize) async -> UIImage? {
        guard let photo = UIImage(data: data) else { return nil }
        let visible = visible(of: photo.size, in: frame)
        let scale = min(1, longestSide / max(visible.width, visible.height, 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: visible.width * scale, height: visible.height * scale)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            photo.draw(in: CGRect(
                x: -visible.minX * scale,
                y: -visible.minY * scale,
                width: photo.size.width * scale,
                height: photo.size.height * scale
            ))
        }
    }
}
