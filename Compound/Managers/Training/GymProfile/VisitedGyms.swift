//
//  VisitedGyms.swift
//  Compound
//
//  A gym trained at once: what is there, picked from a few things, and forgotten again after a week.
//

import Foundation

/// What can be seen at a glance in a gym that isn't one's own.
enum VisitKit: String, CaseIterable, Identifiable {
    case dumbbells, bench, barbell, cable, machines, pullUpBar, kettlebells, bands

    var id: String { rawValue }

    var name: String {
        switch self {
        case .dumbbells: return String(localized: "Dumbbells")
        case .bench: return String(localized: "Bench")
        case .barbell: return String(localized: "Barbell")
        case .cable: return String(localized: "A Cable")
        case .machines: return String(localized: "Machines")
        case .pullUpBar: return String(localized: "Pull-Up Bar")
        case .kettlebells: return String(localized: "Kettlebells")
        case .bands: return String(localized: "Bands")
        }
    }

    /// The equipment it stands for, by the catalogue's names. A barbell comes with its rack and plates.
    fileprivate func includes(_ ref: EquipmentRef) -> Bool {
        switch self {
        case .dumbbells: return ref.equipmentId == "dumbbells"
        case .bench: return ["adjustable_bench", "flat_bench", "seated_bench", "hip_thrust_bench"].contains(ref.equipmentId)
        case .barbell:
            return ["barbell", "weight_plates", "power_rack", "squat_stand", "flat_bench_press_station", "incline_bench_press_station"]
                .contains(ref.equipmentId)
        case .cable: return ref.kind == .cableMachine
        case .machines: return ref.kind == .pinLoadedMachine
        case .pullUpBar: return ["pull_up_bar", "multi-grip_pull-up_bar"].contains(ref.equipmentId)
        case .kettlebells: return ref.equipmentId == "kettlebells"
        case .bands: return ref.kind == .bands
        }
    }
}

extension GymProfileModel {

    /// Only what `kit` covers, switched on.
    func having(_ kit: Set<VisitKit>) -> GymProfileModel {
        func fitted<Item: GymEquipmentItem>(_ items: [Item]) -> [Item] {
            items.map { item in
                var item = item
                item.isActive = kit.contains { $0.includes(item.equipmentRef) }
                return item
            }
        }
        var gym = self
        gym.freeWeights = fitted(freeWeights)
        gym.loadableBars = fitted(loadableBars)
        gym.fixedWeightBars = fitted(fixedWeightBars)
        gym.bands = fitted(bands)
        gym.bodyWeights = fitted(bodyWeights)
        gym.supportEquipment = fitted(supportEquipment)
        gym.accessoryEquipment = fitted(accessoryEquipment)
        gym.loadableAccessoryEquipment = fitted(loadableAccessoryEquipment)
        gym.cableMachines = fitted(cableMachines)
        gym.pinLoadedMachines = fitted(pinLoadedMachines)
        gym.plateLoadedMachines = fitted(plateLoadedMachines)
        return gym
    }
}

/// The gyms to forget, and when. Kept on this phone.
@MainActor
struct VisitedGyms {
    /// Compound's own choice.
    static let daysKept = 7

    let userId: String
    var defaults: UserDefaults = .standard

    private var key: String { "visited_gyms_\(userId)" }

    private var all: [String: Date] {
        get { defaults.dictionary(forKey: key) as? [String: Date] ?? [:] }
        nonmutating set { defaults.set(newValue, forKey: key) }
    }

    func add(_ gymId: String, now: Date = Date()) {
        all[gymId] = now.addingTimeInterval(Double(Self.daysKept) * 86_400)
    }

    /// It is one of their own after all.
    func keep(_ gymId: String) { all[gymId] = nil }

    func over(now: Date = Date()) -> [String] { all.filter { $0.value <= now }.map(\.key).sorted() }
}

extension CoreInteractor {

    /// Trains there today, with what stands in for the exercises it can't do.
    func startVisit(_ gym: GymProfileModel, standIns: [StandIn], isForgotten: Bool) async throws {
        try await saveGymProfile(profile: gym, image: nil)
        if isForgotten, let userId { VisitedGyms(userId: userId).add(gym.id) }
        keepStandIns(standIns)
        setTodaysGym(gym.id)
    }

    /// The gyms whose week is over go. The workouts done there stay. One that became the usual gym, or is
    /// being trained at, isn't touched.
    func forgetVisitedGyms() async {
        guard let userId else { return }
        let visited = VisitedGyms(userId: userId)
        for gymId in visited.over() {
            if favouriteGymProfile?.id == gymId {
                visited.keep(gymId)
                continue
            }
            guard workoutGymProfile?.id != gymId else { continue }
            guard gymProfiles.contains(where: { $0.id == gymId }) else { continue }
            do {
                try await deleteGymProfile(gymId)
                visited.keep(gymId)
            } catch {
                // Tried again the next time the app opens.
                continue
            }
        }
    }
}
