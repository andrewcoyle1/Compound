//
//  KeptLogs.swift
//  Compound
//

import Foundation
import SwiftfulDataManagers

/// A collection this phone keeps a copy of.
@MainActor
protocol KeptLog: AnyObject, Sendable {
    var isLoaded: Bool { get }
    func load() async
}

extension CollectionSyncEngine: KeptLog { }
extension CollectionGroupSyncEngine: KeptLog { }

/// What the account has logged, as this phone keeps it.
///
/// Nothing is opened when the app is made: signed out there is nothing to read, and with years of logs reading them
/// on the main thread held up every launch. Once somebody is signed in, `open()` reads them all at once, off the main
/// thread. Signing in opens whatever is still shut, because an engine loads before it listens.
@MainActor
final class KeptLogs {

    private var logs: [any KeptLog] = []

    /// Anything that works from the logs without waiting for sign-in has to wait for this, or it would take them for
    /// empty: the first screen, Siri, and the Live Activity's buttons.
    func open() async {
        await withTaskGroup(of: Void.self) { group in
            for log in logs where !log.isLoaded {
                group.addTask { await log.load() }
            }
        }
    }

    // MARK: - Making them

    /// - Parameter isKept: False for something switched off, which this phone then keeps no copy of.
    func collection<T: DataSyncModelProtocol>(
        of _: T.Type, remote: any SwiftfulDataManagers.RemoteCollectionService<T>, managerKey: String, isKept: Bool = true, logger: LogManager
    ) -> CollectionSyncEngine<T> {
        guard isKept else {
            return CollectionSyncEngine<T>(remote: remote, managerKey: managerKey, enableLocalPersistence: false, logger: logger)
        }
        let engine = CollectionSyncEngine<T>(remote: remote, managerKey: managerKey, loadsOnInit: false, logger: logger)
        logs.append(engine)
        return engine
    }

    func group<T: DataSyncModelProtocol>(
        of _: T.Type, remote: any SwiftfulDataManagers.RemoteCollectionGroupService<T>, managerKey: String, logger: LogManager
    ) -> CollectionGroupSyncEngine<T> {
        let engine = CollectionGroupSyncEngine<T>(remote: remote, managerKey: managerKey, loadsOnInit: false, logger: logger)
        logs.append(engine)
        return engine
    }
}
