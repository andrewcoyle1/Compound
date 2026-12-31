//
//  MealCameraPanel.swift
//  Compound
//

import SwiftUI

/// Photographs a meal in the logger's foot, with its foods still in view above.
struct MealCameraPanel: View {
    let access: CameraAccess
    let onPhoto: (UIImage) -> Void
    let onFailed: (Error) -> Void
    let onLibrary: () -> Void
    let onDescribe: () -> Void
    let onOpenSettings: () -> Void
    let onClose: () -> Void

    @Environment(\.showsSampleCamera) private var showsSample
    @State private var camera = StillCamera()
    @State private var isRunning = false
    @State private var isTaking = false
    @State private var isTorchOn = false
    @State private var angle: CGFloat = 90
    @State private var size: CGSize = .zero

    var body: some View {
        if showsSample || access == .authorized || access == .notDetermined {
            panel
        } else {
            notice
        }
    }

    // MARK: - The camera

    private var panel: some View {
        CameraPanel(onClose: onClose, onLibrary: onLibrary, feed: { feed }, menu: { menu }, control: { shutter })
            .task(id: access) { await start() }
            .onDisappear { stop() }
            .sensoryFeedback(.impact, trigger: isTaking) { _, isTaking in isTaking }
    }

    @ViewBuilder
    private var feed: some View {
        if showsSample {
            SampleScene(subject: .meal)
        } else {
            StillCameraFeed(session: camera.session, isRunning: isRunning) { angle = $0 }
                .opacity(isTaking ? 0.4 : 1)
                .reducedMotionAnimation(.quick, value: isTaking)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var menu: some View {
        if StillCamera.hasTorch {
            Button(
                isTorchOn ? "Turn off flashlight" : "Turn on flashlight",
                systemImage: isTorchOn ? "flashlight.off.fill" : "flashlight.on.fill",
                action: switchTorch
            )
        }
        Button("Describe It", systemImage: Symbol.edit, action: onDescribe)
    }

    private var shutter: some View {
        Button(action: take) {
            Circle()
                .fill(.white)
                .padding(5)
                .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
                .frame(width: CameraMetrics.shutter, height: CameraMetrics.shutter)
                // A plate is often as white as the button.
                .padding(Spacing.xs)
                .background(.black.opacity(0.55), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.platePress)
        .disabled(!isRunning || isTaking)
        .accessibilityLabel("Take Photo")
    }

    // MARK: - Working it

    private func start() async {
        guard access == .authorized, !showsSample else { return }
        do {
            try await camera.start()
            // It can have been closed while the camera woke up.
            guard !Task.isCancelled else { return await camera.stop() }
            isRunning = true
        } catch {
            onFailed(error)
        }
    }

    private func stop() {
        isRunning = false
        let camera = camera
        Task { await camera.stop() }
    }

    private func take() {
        guard !isTaking else { return }
        isTaking = true
        Task {
            defer { isTaking = false }
            do {
                let data = try await camera.photo(turned: angle)
                guard let photo = await CameraCrop.image(from: data, shownIn: size) else { throw StillCameraError.noPhoto }
                onPhoto(photo)
            } catch {
                onFailed(error)
            }
        }
    }

    private func switchTorch() {
        let isOn = !isTorchOn
        Task {
            do {
                isTorchOn = try await camera.setTorch(on: isOn)
            } catch {
                onFailed(error)
            }
        }
    }

    // MARK: - No camera

    private var isOff: Bool { access == .denied }

    private var notice: some View {
        CameraNotice(
            title: isOff ? Text("Camera Is Off") : Text("Camera Unavailable"),
            explanation: isOff
                ? Text("Turn it on in Settings to photograph a meal. Until then, there are other ways.")
                : Text("This device has no camera, but there are other ways."),
            onClose: onClose
        ) {
            if isOff { OpenSettingsButton(action: onOpenSettings) }
            PlateGrid {
                SheetTile(title: "Choose a Photo", symbol: Symbol.photo, action: onLibrary)
                SheetTile(title: "Describe It", symbol: Symbol.edit, action: onDescribe)
            }
        }
    }
}

/// Turning the camera on, where it is off.
struct OpenSettingsButton: View {
    let action: () -> Void

    var body: some View {
        Button("Open Settings", systemImage: Symbol.settings, action: action)
            .buttonStyle(PickStyle(isPicked: true, isWide: true))
            // Picked is only its look here.
            .accessibilityRemoveTraits(.isSelected)
    }
}

private struct MealCameraPreview: View {
    let access: CameraAccess

    var body: some View {
        Color.canvas.footCard {
            MealCameraPanel(
                access: access, onPhoto: { _ in }, onFailed: { _ in }, onLibrary: { }, onDescribe: { }, onOpenSettings: { }, onClose: { }
            )
        }
        .environment(\.showsSampleCamera, access == .authorized)
    }
}

#Preview("Camera") { MealCameraPreview(access: .authorized) }
#Preview("Off") { MealCameraPreview(access: .denied) }
#Preview("None") { MealCameraPreview(access: .unsupported) }
