//
//  GymProfileManager.swift
//  Compound
//
//  Created by Andrew Coyle on 21/01/2026.
//

import Foundation

struct GymVisit: Codable, Sendable {
    let gymId: String
    let day: Date
}

@Observable
@MainActor
class GymProfileManager {
    
    private let gymProfileSyncEngine: CollectionSyncEngine<GymProfileModel>
        
    var gymProfiles: [GymProfileModel] {
        gymProfileSyncEngine.currentCollection
    }

    var activeWorkoutGymProfile: GymProfileModel?

    /// Where the user said they are training today, on this iPhone only.
    private var visit: GymVisit?
    private let userDefaults: UserDefaults
    static let visitKey = "gym_of_the_day"

    init(gymProfileSyncEngine: CollectionSyncEngine<GymProfileModel>, userDefaults: UserDefaults = .standard) {
        self.gymProfileSyncEngine = gymProfileSyncEngine
        self.userDefaults = userDefaults
        visit = userDefaults.data(forKey: Self.visitKey).flatMap { try? JSONDecoder().decode(GymVisit.self, from: $0) }
    }

    /// The gym picked for today; nil on any other day, or once it is deleted.
    var todaysGymProfile: GymProfileModel? {
        guard let visit, Calendar.current.isDateInToday(visit.day) else { return nil }
        return gymProfiles.first { $0.id == visit.gymId }
    }

    /// Nil goes back to the usual gym.
    func setTodaysGym(_ gymId: String?) {
        visit = gymId.map { GymVisit(gymId: $0, day: Date()) }
        userDefaults.set(visit.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.visitKey)
    }
    
    func signIn() async {
        await gymProfileSyncEngine.startListening()
    }
    
    func signOut() {
        gymProfileSyncEngine.stopListening()
        // Held here rather than in the sync engine, so stopping the listener does not clear it.
        // Left set, it is the previous account's gym, and the next sign-in reads it as the
        // current user's own.
        activeWorkoutGymProfile = nil
        setTodaysGym(nil)
    }

    // MARK: WRITE
    
    func saveGymProfile(profile: GymProfileModel, image: PlatformImage?) async throws {
        var profile = profile
        if let image {
            let path = "users/\(profile.authorId)/gymProfiles/\(profile.id)"
            let url = try await FirebaseImageUploadService().uploadImage(image: image, path: path)
            profile.updateImageUrl(imageUrl: url.absoluteString)
        }
        try await gymProfileSyncEngine.saveDocument(profile)
    }
        
    // MARK: READ
    
    func getGymProfile(gymProfileId: String) async throws -> GymProfileModel {
        try await gymProfileSyncEngine.getDocumentAsync(id: gymProfileId)
    }
    
    // MARK: DELETE
        
    func deleteGymProfile(_ profileId: String) async throws {
        try await gymProfileSyncEngine.deleteDocument(id: profileId)
        // A workout in progress filters exercises on the active gym's equipment. Leaving a
        // deleted gym selected keeps filtering on equipment that no longer exists.
        if activeWorkoutGymProfile?.id == profileId {
            activeWorkoutGymProfile = nil
        }
    }
    
    func deleteAllGymProfiles() async throws {
        for profile in gymProfiles {
            try await deleteGymProfile(profile.id)
        }
    }

}

extension CoreInteractor {
    
    // MARK: GymProfileManager
    
    var gymProfiles: [GymProfileModel] {
        gymProfileManager.gymProfiles
    }

    /// The catalogue plus the user's own machines, for choosing an exercise's equipment and for
    /// naming what an exercise uses.
    var allEquipmentTypes: [AnyEquipment] {
        GymProfileModel.equipmentTypes(including: gymProfiles)
    }

    var favouriteGymProfile: GymProfileModel? {
        guard let favouriteGymProfileId = currentUser?.submittedFavouriteGymProfileId else { return nil }
        return gymProfiles.first { model in
            model.id == favouriteGymProfileId
        }
    }

    var workoutGymProfile: GymProfileModel? {
        gymProfileManager.activeWorkoutGymProfile ?? gymProfileManager.todaysGymProfile ?? favouriteGymProfile
    }

    func setActiveWorkoutGymProfile(_ profile: GymProfileModel?) {
        gymProfileManager.activeWorkoutGymProfile = profile
    }

    /// The workout's gym, changed from inside the workout. It becomes the workout's gym before the
    /// save returns, because the synced copy only updates when the listener next emits and the
    /// keyboard reads the gym straight away.
    /// A failed save puts the workout back on the gym it had, so the keyboard does not step on
    /// equipment the gym was never saved with.
    func saveWorkoutGymProfile(_ profile: GymProfileModel) async throws {
        let previous = gymProfileManager.activeWorkoutGymProfile
        gymProfileManager.activeWorkoutGymProfile = profile
        do {
            try await gymProfileManager.saveGymProfile(profile: profile, image: nil)
        } catch {
            if gymProfileManager.activeWorkoutGymProfile?.id == profile.id {
                gymProfileManager.activeWorkoutGymProfile = previous
            }
            throw error
        }
    }

    func getGymProfile(gymProfileId: String) async throws -> GymProfileModel {
        try await gymProfileManager.getGymProfile(gymProfileId: gymProfileId)
    }

    /// An edit to the workout's own gym, made from Gym Settings inside the workout, reaches the
    /// keyboard straight away, as `saveWorkoutGymProfile` does.
    func saveGymProfile(profile: GymProfileModel, image: PlatformImage?) async throws {
        if gymProfileManager.activeWorkoutGymProfile?.id == profile.id {
            gymProfileManager.activeWorkoutGymProfile = profile
        }
        try await gymProfileManager.saveGymProfile(profile: profile, image: image)
    }

    func deleteGymProfile(_ profileId: String) async throws {
        try await gymProfileManager.deleteGymProfile(profileId)
        if currentUser?.submittedFavouriteGymProfileId == profileId {
            try await updateFavouriteGymProfileId(profileId: nil)
        }
    }

}
