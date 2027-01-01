//
//  ProgramMomentScreen.swift
//  Compound
//
//  Programs at one moment, for screenshots and previews: the app's own screens, tappable from there, on
//  programs made up here. They replace whatever the mock account held.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum ProgramMoment: String, CaseIterable {
    case list = "STARTSCREEN_PROGRAMS"
    case none = "STARTSCREEN_PROGRAMS_NONE"
    case followed = "STARTSCREEN_PROGRAM_FOLLOWED"
    case other = "STARTSCREEN_PROGRAM_OTHER"
    case renaming = "STARTSCREEN_PROGRAM_RENAMING"
    case renamed = "STARTSCREEN_PROGRAM_RENAMED"
    case single = "STARTSCREEN_PROGRAM_SINGLE"
    case block = "STARTSCREEN_PROGRAM_BLOCK"
    case start = "STARTSCREEN_PROGRAM_START"
    case new = "STARTSCREEN_PROGRAM_NEW"
}

struct ProgramMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: ProgramMoment

    @State private var presenter: MacrocycleDetailPresenter?

    var body: some View {
        if let presenter {
            screen(presenter)
        } else {
            ProgressView().task { await open() }
        }
    }

    @ViewBuilder
    private func screen(_ presenter: MacrocycleDetailPresenter) -> some View {
        switch moment {
        case .list, .none: builder.mesocycleLibraryView(router: router)
        case .followed, .other, .renaming, .renamed: MacrocycleDetailView(presenter: presenter)
        case .single: builder.macrocycleDetailView(router: router, delegate: MacrocycleDetailDelegate(macrocycle: ProgramSample.upper))
        case .block:
            builder.editMesocycleView(router: router, delegate: EditMesocycleDelegate(
                mesocycle: ProgramSample.strength, macrocycle: ProgramSample.winter, place: 1
            ))
        case .start: builder.programStartView(router: router, delegate: ProgramStartDelegate(macrocycle: ProgramSample.summer, place: 1))
        case .new: builder.newProgramView(router: router, delegate: NewProgramDelegate(purpose: .program { _ in }))
        }
    }

    private func open() async {
        do {
            try await ProgramSample.fill(builder.interactor, isFollowing: moment != .none)
        } catch {
            builder.interactor.trackEvent(eventName: "ProgramSample_Fail", parameters: error.eventParameters, type: .warning)
        }
        let program = moment == .other ? ProgramSample.summer : ProgramSample.winter
        let presenter = MacrocycleDetailPresenter(
            interactor: builder.interactor, router: CoreRouter(router: router, builder: builder), delegate: MacrocycleDetailDelegate(macrocycle: program)
        )
        if moment == .renaming { presenter.namingPlace = 1 }
        if moment == .renamed, let last = presenter.program.blocks.last { await presenter.onRenamed(last, to: "Peak Week") }
        self.presenter = presenter
    }
}

/// Three programs of six blocks, one of them in two.
@MainActor
enum ProgramSample {
    static let build = block("build", "Build", rounds: 6, from: "program-push-pull-legs")
    static let strength = block("strength", "Strength", rounds: 4, from: "program-push-pull-legs")
    static let peak = block("peak", "Peak", rounds: 3, from: "program-push-pull-legs")
    static let full = block("full", "Full Body Base", rounds: 4, from: "program-full-body")
    static let arms = block("arms", "Arms", rounds: 3, from: "program-full-body")
    static let split = block("split", "Upper Lower", rounds: 6, from: "program-upper-lower")

    static let winter = program("winter", "Winter Strength", [build, strength, peak])
    static let summer = program("summer", "Summer Base", [full, strength, arms])
    static let upper = program("upper", "Upper Lower", [split])

    static var blocks: [Mesocycle] { [build, strength, peak, full, arms, split] }

    /// The first of them is on the third round of its second block.
    static func fill(_ interactor: CoreInteractor, isFollowing: Bool) async throws {
        try await together(interactor.macrocycles) { try await interactor.deleteProgram($0) }
        try await together(interactor.mesocycles) { try await interactor.deleteMesocycle(mesocycleId: $0.id) }
        try await together(blocks) { try await interactor.saveMesocycle(mesocycle: $0) }
        try await together([summer, upper, winter]) { try await interactor.saveMacrocycle($0) }
        // What is saved comes back to the lists a moment later.
        for _ in 0..<40 where interactor.macrocycles.count != 3 || interactor.mesocycles.count != blocks.count {
            try await Task.sleep(for: .milliseconds(50))
        }
        if isFollowing { try await interactor.startMacrocycle(winter, atMesocycle: 1, microcycle: 2) }
        for _ in 0..<40 where isFollowing && interactor.currentMacrocycle?.status != .active { try await Task.sleep(for: .milliseconds(50)) }
    }

    /// The mock server takes half a second over each, and `scripts/screenshots.sh` waits only six seconds.
    private static func together<Item: Sendable>(_ items: [Item], _ work: @escaping @MainActor @Sendable (Item) async throws -> Void) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            for item in items { group.addTask { try await work(item) } }
            try await group.waitForAll()
        }
    }

    private static func program(_ id: String, _ name: String, _ blocks: [Mesocycle]) -> Macrocycle {
        Macrocycle(id: "sample-\(id)", authorId: "sample", name: name, mesocycleIds: blocks.map(\.id), status: .notStarted)
    }

    private static func block(_ id: String, _ name: String, rounds: Int, from prebuiltId: String) -> Mesocycle {
        let prebuilt = PrebuiltSeedData.mesocycles.first { $0.id == prebuiltId } ?? .mock
        return Mesocycle(
            id: "sample-\(id)", authorId: "sample", name: name, icon: "dumbbell", colour: "#FF8D28", numMicrocycles: rounds,
            workoutTemplates: prebuilt.workoutTemplates
        )
    }
}

#Preview("Programs") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { ProgramMomentScreen(builder: builder, router: $0, moment: .list) }
}

#Preview("A program") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { ProgramMomentScreen(builder: builder, router: $0, moment: .renamed) }
}
