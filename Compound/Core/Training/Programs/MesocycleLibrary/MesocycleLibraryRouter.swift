//
//  MesocycleLibraryRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol MesocycleLibraryRouter: GlobalRouter {
    func showNewProgramView(delegate: NewProgramDelegate)
    func showEditMesocycleView(delegate: EditMesocycleDelegate)
    func showPrebuiltMesocycleDetailView(delegate: PrebuiltMesocycleDetailDelegate)
    func showImportProgramView()
    func showMacrocycleDetailView(delegate: MacrocycleDetailDelegate)
    func showLibraryBlocksView(delegate: MesocycleLibraryDelegate, shelf: BlockShelf)
    func showFinishedBlocksView()
    func showShareToFollowerView(delegate: ShareToFollowerDelegate)
}

extension CoreRouter: MesocycleLibraryRouter { }
