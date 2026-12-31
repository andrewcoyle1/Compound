//
//  MacrocyclesPresenterTests.swift
//  CompoundUnitTests
//
//  The Macrocycles list.
//

import Testing
import Foundation
@testable import Compound

@MainActor
struct MacrocyclesPresenterTests {

    private final class Interactor: SpyGlobalInteractor, MacrocyclesInteractor {
        var macrocycles: [Macrocycle] = []
        var currentMacrocycle: Macrocycle?
    }

    private final class Router: MacrocyclesRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var detailMacrocycleIds: [String?] = []

        func showMacrocycleDetailView(delegate: MacrocycleDetailDelegate) {
            detailMacrocycleIds.append(delegate.macrocycle?.id)
        }
    }

    @Test("Test New Opens An Empty Detail")
    func testNewOpensEmptyDetail() {
        let router = Router()
        let presenter = MacrocyclesPresenter(interactor: Interactor(), router: router)

        presenter.onNewMacrocyclePressed()

        #expect(router.detailMacrocycleIds == [nil])
    }
}
