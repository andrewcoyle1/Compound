//
//  MesocycleLibraryRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol MesocycleLibraryRouter: GlobalRouter {
#if DEV || MOCK
func showDevSettingsView()
#endif
    func showCreateMesocycleView(delegate: CreateMesocycleDelegate)
    func showEditMesocycleView(delegate: EditMesocycleDelegate)
    func showPrebuiltMesocycleDetailView(delegate: PrebuiltMesocycleDetailDelegate)
    func showImportProgramView()
    func showMacrocyclesView()
    func showMacrocycleDetailView(delegate: MacrocycleDetailDelegate)
    func showFinishedBlocksView()
    func showShareToFollowerView(delegate: ShareToFollowerDelegate)
}

extension CoreRouter: MesocycleLibraryRouter { }
