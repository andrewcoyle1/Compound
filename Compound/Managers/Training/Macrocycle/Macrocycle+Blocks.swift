//
//  Macrocycle+Blocks.swift
//  Compound
//
//  A program's blocks moved, added and taken out. Pure. What is done and the block under way stay where they
//  are: moving one of those would count an undone block as done.
//

import Foundation

extension Macrocycle {

    /// Followed, or done and waiting for what comes next.
    var isFollowed: Bool { status == .active || status == .completed }

    /// The blocks in it. An easy round belongs to the one it came after.
    var blockIds: [String] { mesocycleIds.filter { !Mesocycle.isEasyRound($0) } }

    /// A program of one block, which share a name.
    var isSingle: Bool { blockIds.count == 1 }

    /// The first place a block may leave or take.
    private var firstFreePlace: Int { isFollowed ? mesocycleIndex + 1 : 0 }

    func canMoveBlock(from place: Int, to target: Int) -> Bool {
        place != target && min(place, target) >= firstFreePlace
            && mesocycleIds.indices.contains(place) && mesocycleIds.indices.contains(target)
    }

    func movingBlock(from place: Int, to target: Int) -> Macrocycle {
        guard canMoveBlock(from: place, to: target) else { return self }
        var places = Array(mesocycleIds.indices)
        places.insert(places.remove(at: place), at: target)
        return keeping(places: places)
    }

    /// Every block but the one under way, and never the last that is left.
    func canTakeOutBlock(at place: Int) -> Bool {
        guard mesocycleIds.indices.contains(place), !(isFollowed && place == mesocycleIndex) else { return false }
        return blockIds.count > 1 || Mesocycle.isEasyRound(mesocycleIds[place])
    }

    func takingOutBlock(at place: Int, now: Date = Date()) -> Macrocycle {
        guard canTakeOutBlock(at: place) else { return self }
        var program = keeping(places: mesocycleIds.indices.filter { $0 != place })
        // Put away at the block that left: whatever is there now starts from its first round.
        if place == mesocycleIndex {
            program.mesocycleIndex = min(place, program.mesocycleIds.count - 1)
            program.mesocycleStartedAt = now
            program.startMicrocycleIndex = nil
        }
        return program
    }

    /// One more, after the rest. A program that was done has something to come again.
    func addingBlock(_ mesocycleId: String) -> Macrocycle {
        var program = self
        program.mesocycleIds.append(mesocycleId)
        if status == .completed { program.status = .active }
        return program
    }

    /// Ready to be started over at one of its blocks, and where that one is then. Easy rounds belonged to the
    /// time before.
    func readyToStart(at place: Int) -> (program: Macrocycle, place: Int) {
        var program = self
        program.mesocycleIds = blockIds
        return (program, mesocycleIds.prefix(max(place, 0)).count { !Mesocycle.isEasyRound($0) })
    }

    /// The blocks at `places`, in that order. Its own place and the skipped workouts go with their blocks.
    private func keeping(places: [Int]) -> Macrocycle {
        var program = self
        program.mesocycleIds = places.map { mesocycleIds[$0] }
        program.mesocycleIndex = places.firstIndex(of: mesocycleIndex) ?? mesocycleIndex
        program.skips = skips.compactMap { skip in
            guard let place = places.firstIndex(of: skip.mesocycleIndex) else { return nil }
            return CycleSkip(
                mesocycleIndex: place, cycleIndex: skip.cycleIndex, position: skip.position, templateId: skip.templateId, date: skip.date
            )
        }
        return program
    }
}
