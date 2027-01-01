//
//  LooksShots.swift
//  CompoundUITests
//

import XCTest

/// Pictures of start screens on an iPad on its side, or in a narrow window, which `simctl` can't do. It
/// only runs when told where to put them:
///
///     TEST_RUNNER_SHOTS=/tmp/shots TEST_RUNNER_SCREENS="TODAY TRACKER_LIST" TEST_RUNNER_LANDSCAPE=1 \
///         xcodebuild test … -parallel-testing-enabled NO -only-testing:CompoundUITests/LooksShots
///
/// `TEST_RUNNER_NARROW=375` drags the window to that width. `NAME:Not_Now` taps the button whose label
/// starts that way first. Without `-parallel-testing-enabled NO` it all happens on a clone of the iPad.
@MainActor
final class LooksShots: XCTestCase {
    private let env = ProcessInfo.processInfo.environment

    func testShots() throws {
        guard let out = env["SHOTS"] else { throw XCTSkip("Set TEST_RUNNER_SHOTS to a folder") }
        let notes = NSMutableString()
        func note(_ line: String) { notes.append(line + "\n"); try? notes.write(toFile: "\(out)/notes.txt", atomically: true, encoding: String.Encoding.utf8.rawValue) }
        let device = XCUIDevice.shared
        continueAfterFailure = true
        if env["LANDSCAPE"] == "1" { device.orientation = .landscapeLeft; sleep(3) }
        for entry in (env["SCREENS"] ?? "").split(separator: " ") {
            // NAME or NAME:Label_one:Label_two, with what to tap.
            let parts = entry.split(separator: ":").map(String.init)
            let app = XCUIApplication()
            app.launchArguments = ["UI_TESTING", "SIGNED_IN", "STARTSCREEN_\(parts[0])"]
            app.launchEnvironment["SMOKE"] = "1"
            app.launch()
            _ = app.staticTexts.firstMatch.waitForExistence(timeout: 20)
            sleep(4)
            for label in parts.dropFirst() {
                let words = label.replacingOccurrences(of: "_", with: " ")
                let match = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
                if match.waitForExistence(timeout: 5) { match.tap() } else { note("no button \(words) in \(app.buttons.allElementsBoundByIndex.prefix(30).map(\.label))") }
                sleep(2)
            }
            if let width = env["NARROW"].flatMap(Double.init) { narrow(app, to: width) }
            note("\(parts[0]) orientation \(device.orientation.rawValue) window \(app.windows.firstMatch.frame)")
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(parts[0]).png"))
        }
        device.orientation = .portrait
    }

    /// Drags the window's own corner, as a hand would. A centered window grows and shrinks on both sides.
    private func narrow(_ app: XCUIApplication, to width: Double) {
        let frame = app.windows.firstMatch.frame
        guard abs(frame.width - width) > 20 else { return }
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let origin = board.coordinate(withNormalizedOffset: .zero)
        let corner = origin.withOffset(CGVector(dx: frame.maxX - 6, dy: frame.maxY - 6))
        corner.press(forDuration: 0.3, thenDragTo: origin.withOffset(CGVector(dx: frame.midX + width / 2, dy: frame.maxY - 6)), withVelocity: .slow, thenHoldForDuration: 0.5)
        sleep(2)
    }
}
