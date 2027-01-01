//
//  Program.swift
//  Compound
//
//  A macrocycle with its mesocycles looked up, as the Programs screens show it: a program and its blocks. It
//  is never stored.
//

import Foundation

struct Program: Identifiable {

    struct Block: Identifiable {
        /// Its place in the program: the same block can come twice.
        let place: Int
        let mesocycle: Mesocycle

        var id: Int { place }
        var rounds: Int { max(mesocycle.numMicrocycles, 1) }
        var workoutsARound: Int { mesocycle.workoutTemplates.count { !$0.exercises.isEmpty } }
    }

    let macrocycle: Macrocycle
    /// Those that still exist.
    let blocks: [Block]

    var id: String { macrocycle.id }
    var isSingle: Bool { macrocycle.isSingle }
    var rounds: Int { blocks.reduce(0) { $0 + $1.rounds } }

    /// A program of one block goes by its block's name.
    var name: String {
        guard isSingle, let block = blocks.first(where: { !Mesocycle.isEasyRound($0.mesocycle.id) }) else { return macrocycle.name }
        return block.mesocycle.name
    }

    init(_ macrocycle: Macrocycle, mesocycles: [Mesocycle]) {
        self.macrocycle = macrocycle
        blocks = macrocycle.mesocycleIds.enumerated().compactMap { place, id in
            mesocycles.first { $0.id == id }.map { Block(place: place, mesocycle: $0) }
        }
    }

    /// "3 blocks, 13 rounds"
    var summary: String { String(localized: "\(blocksText), \(roundsText)") }
    var blocksText: String { String(localized: "\(blocks.count) blocks") }
    var roundsText: String { String(localized: "\(rounds) rounds") }
}

// MARK: - The list

extension Program {

    /// Every program to show, the latest first. Starting one block alone used to make a new program each time,
    /// so of those with the same one block only the one being followed shows, or else the latest.
    static func list(_ macrocycles: [Macrocycle], mesocycles: [Mesocycle]) -> [Program] {
        var singles: Set<String> = []
        return macrocycles
            .sorted { ($0.isFollowed ? 1 : 0, $0.dateModified) > ($1.isFollowed ? 1 : 0, $1.dateModified) }
            .filter { !$0.isSingle || singles.insert($0.blockIds[0]).inserted }
            .map { Program($0, mesocycles: mesocycles) }
            .filter { !$0.blocks.isEmpty }
    }

    /// The program that is this block alone.
    static func single(of mesocycleId: String, in macrocycles: [Macrocycle]) -> Macrocycle? {
        copies(of: mesocycleId, in: macrocycles).max { ($0.isFollowed ? 1 : 0, $0.dateModified) < ($1.isFollowed ? 1 : 0, $1.dateModified) }
    }

    static func copies(of mesocycleId: String, in macrocycles: [Macrocycle]) -> [Macrocycle] {
        macrocycles.filter { $0.isSingle && $0.blockIds == [mesocycleId] }
    }
}

// MARK: - Where it has got to

extension Program {

    enum State: Equatable { case done, now, later }

    func state(of block: Block) -> State {
        guard macrocycle.isFollowed else { return .later }
        if block.place == macrocycle.mesocycleIndex { return .now }
        return block.place < macrocycle.mesocycleIndex ? .done : .later
    }

    /// How much of a block is done, from 0 to 1. `progress` is that of the block under way.
    func fraction(of block: Block, progress: MesocycleSchedule.Progress?) -> Double {
        switch state(of: block) {
        case .done: return 1
        case .later: return 0
        case .now:
            let workouts = progress?.cycles.joined().filter { !$0.isRest } ?? []
            return workouts.isEmpty ? 0 : Double(workouts.count { !$0.isOpenWorkout }) / Double(workouts.count)
        }
    }

    /// What stands beside that count.
    static func toGoUnit(_ count: Int) -> String {
        count == 1 ? String(localized: "workout to go") : String(localized: "workouts to go")
    }

    /// The workouts left to the end of the program.
    func workoutsToGo(progress: MesocycleSchedule.Progress?) -> Int {
        let now = progress?.cycles.joined().count(where: \.isOpenWorkout) ?? 0
        return blocks.filter { state(of: $0) == .later }.reduce(now) { $0 + $1.rounds * $1.workoutsARound }
    }
}
