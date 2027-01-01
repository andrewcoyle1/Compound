//
//  LaunchClock.swift
//  Compound
//
//  When each part of a launch was reached, counted from the start of the process. It goes to the device's own log,
//  which Console and `devicectl` read, and nowhere else: docs/specs/swiftui/performance.md has the command.
//

import Foundation
import os

@MainActor
enum LaunchClock {

    enum Stage: String, CaseIterable {
        /// iOS has loaded the app and handed over.
        case handedOver = "handed over"
        case firebase = "Firebase ready"
        case managers = "managers made"
        case ready = "ready to draw"
        case shown = "first screen"
        /// What the phone keeps has been read, for somebody signed in.
        case opened = "logs opened"
        /// Every listener has given its first answer.
        case listening = "data listening"
        case signedIn = "signed in"
    }

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Compound", category: "Launch")
    private static var reached: Set<Stage> = []

    /// Only the first time each is reached: coming back to the app signs in again.
    static func mark(_ stage: Stage) {
        guard reached.insert(stage).inserted, let started = processStart else { return }
        let milliseconds = Int(Date.now.timeIntervalSince(started) * 1_000)
        // iOS may start the process long before the tap on the icon, and then the count says nothing.
        let isPrewarmed = ProcessInfo.processInfo.environment["ActivePrewarm"] == "1"
        logger.notice("LAUNCH | \(stage.rawValue, privacy: .public) | \(milliseconds) ms\(isPrewarmed ? " | prewarmed" : "", privacy: .public)")
    }

    private static let processStart: Date? = {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&name, UInt32(name.count), &info, &size, nil, 0) == 0 else { return nil }
        let start = info.kp_proc.p_starttime
        return Date(timeIntervalSince1970: TimeInterval(start.tv_sec) + TimeInterval(start.tv_usec) / 1_000_000)
    }()
}
