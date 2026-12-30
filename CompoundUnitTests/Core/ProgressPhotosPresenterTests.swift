//
//  ProgressPhotosPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import SwiftUI
@testable import Compound

private enum ProgressPhotoStubError: Error { case failed }

/// Records every upload's path, size ceiling and quality, and every delete, so the Storage side of
/// adding and removing a photo is observable.
private actor RecordingProgressPhotoUploadService: ImageUploadService {
    struct Upload: Sendable {
        let path: String
        let maxDimension: CGFloat
        let quality: CGFloat
    }

    private(set) var uploads: [Upload] = []
    private(set) var deletedPaths: [String] = []
    private let uploadError: Error?
    let url = URL(string: "https://example.com/progress.jpg")!

    init(uploadError: Error? = nil) {
        self.uploadError = uploadError
    }

    func uploadImage(image: PlatformImage, path: String, maxDimension: CGFloat, quality: CGFloat) async throws -> URL {
        uploads.append(Upload(path: path, maxDimension: maxDimension, quality: quality))
        if let uploadError { throw uploadError }
        return url
    }

    func deleteImage(path: String) async throws {
        deletedPaths.append(path)
    }
}

/// The progress photos grid: adding through the real manager and a recording upload service,
/// deleting the document and its image, and choosing the two photos to compare.
@MainActor
struct ProgressPhotosPresenterTests {

    // MARK: Doubles

    private final class Interactor: SpyGlobalInteractor, ProgressPhotosInteractor {
        let manager: ProgressPhotoManager
        var currentUser: UserModel?

        init(manager: ProgressPhotoManager) {
            self.manager = manager
        }

        var progressPhotos: [ProgressPhotoModel] { manager.photos }
        func startListeningForProgressPhotos() async { await manager.startListening(userId: "me") }
        func addProgressPhoto(image: PlatformImage, pose: ProgressPhotoModel.Pose) async throws {
            try await manager.addPhoto(image: image, userId: "me", pose: pose)
        }
        func deleteProgressPhoto(_ photo: ProgressPhotoModel) async throws {
            try await manager.deletePhoto(photo)
        }
    }

    private final class Router: ProgressPhotosRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var compared: [ProgressPhotoCompareDelegate] = []
        private(set) var alertTitles: [String] = []
        func showDevSettingsView() { }
        func showProgressPhotoCompareView(delegate: ProgressPhotoCompareDelegate) { compared.append(delegate) }
        func showAlert(error: Error) { alertTitles.append("Error") }
        func showAlert(title: String, error: Error) { alertTitles.append(title) }
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { alertTitles.append(title) }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    private struct Screen {
        let presenter: ProgressPhotosPresenter
        let router: Router
        let service: RecordingProgressPhotoUploadService
    }

    private func makeScreen(
        photos: [ProgressPhotoModel] = [],
        service: RecordingProgressPhotoUploadService = RecordingProgressPhotoUploadService()
    ) async -> Screen {
        let manager = ProgressPhotoManager(
            syncEngine: TestManagers.collectionEngine(photos, key: "progress-photos"),
            imageUploadManager: ImageUploadManager(service: service)
        )
        let router = Router()
        let presenter = ProgressPhotosPresenter(interactor: Interactor(manager: manager), router: router)
        await presenter.onViewAppear()
        return Screen(presenter: presenter, router: router, service: service)
    }

    private func photo(
        _ id: String,
        daysAgo: Double,
        author: String = "me",
        pose: ProgressPhotoModel.Pose = .front,
        weightKg: Double? = nil
    ) -> ProgressPhotoModel {
        ProgressPhotoModel(id: id, authorId: author, date: Date().addingTimeInterval(-daysAgo * 86_400), pose: pose, weightKg: weightKg)
    }

    private var image: UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { _ in }
    }

    // MARK: Add

    @Test("Test Adding Uploads At 1600pt JPEG 0.8 To The Owner's Path And Saves The Photo")
    func testAddUploadsAndSaves() async {
        let screen = await makeScreen()

        screen.presenter.onImagePicked(image)
        #expect(screen.presenter.isPoseDialogPresented)

        await screen.presenter.onPoseSelected(.side)

        let uploads = await screen.service.uploads
        #expect(uploads.count == 1)
        let upload = uploads.first
        #expect(upload?.path.hasPrefix("users/me/progress_photos/") == true)
        #expect(upload?.path.hasSuffix(".jpg") == true)
        #expect(upload?.maxDimension == 1600)
        #expect(upload?.quality == 0.8)
        #expect(screen.presenter.pendingImage == nil)
        #expect(!screen.presenter.isUploading)

        let saved = await TestManagers.eventually { screen.presenter.photos.count == 1 }
        #expect(saved)
        let photo = screen.presenter.photos.first
        #expect(photo?.pose == .side)
        #expect(photo?.authorId == "me")
        #expect(photo?.storagePath == upload?.path)
        #expect(photo?.imageUrl == "https://example.com/progress.jpg")
        #expect(screen.router.alertTitles.isEmpty)
    }

    @Test("Test A Failed Upload Alerts And Saves Nothing")
    func testFailedUploadAlerts() async {
        let screen = await makeScreen(service: RecordingProgressPhotoUploadService(uploadError: ProgressPhotoStubError.failed))

        screen.presenter.onImagePicked(image)
        await screen.presenter.onPoseSelected(.front)

        // The alert says what failed, where it used to be titled "Error".
        #expect(screen.router.alertTitles == ["Unable to Add Photo"])
        #expect(screen.presenter.photos.isEmpty)
    }

    /// The camera is opened for a pose, so its photo saves once the cover has gone, with no
    /// question about which pose it is.
    @Test("Test A Camera Photo Saves With The Pose Chosen Before The Shutter")
    func testCameraPhotoSavesWithChosenPose() async {
        let screen = await makeScreen()

        screen.presenter.onCameraPressed(pose: .back)
        #expect(screen.presenter.isCameraPresented)
        screen.presenter.onCameraImagePicked(image)
        #expect(await screen.service.uploads.isEmpty, "nothing uploads while the cover is still up")
        await screen.presenter.onCameraDismissed()

        #expect(!screen.presenter.isPoseDialogPresented)
        #expect(screen.presenter.pendingImage == nil)
        #expect(await screen.service.uploads.count == 1)
        let saved = await TestManagers.eventually { screen.presenter.photos.first?.pose == .back }
        #expect(saved)
    }

    @Test("Test A Cancelled Camera Saves And Asks Nothing")
    func testCancelledCameraSavesNothing() async {
        let screen = await makeScreen()

        screen.presenter.onCameraPressed(pose: .front)
        await screen.presenter.onCameraDismissed()

        #expect(!screen.presenter.isPoseDialogPresented)
        #expect(await screen.service.uploads.isEmpty)
        #expect(screen.presenter.cameraPose == nil)
    }

    // MARK: Delete

    @Test("Test Deleting Removes The Document, And Its Image")
    func testDeleteRemovesDocumentAndImage() async {
        let older = photo("old", daysAgo: 10)
        let newer = photo("new", daysAgo: 1)
        let screen = await makeScreen(photos: [older, newer, photo("theirs", daysAgo: 2, author: "someone")])
        #expect(await TestManagers.eventually { screen.presenter.photos.count == 2 }, "another author's photo is hidden")

        screen.presenter.onDeletePressed(newer)
        #expect(screen.presenter.photoPendingDelete == newer)

        await screen.presenter.onDeleteConfirmed()

        #expect(screen.presenter.photoPendingDelete == nil)
        #expect(screen.presenter.pair == nil, "one photo has nothing to stand beside")
        #expect(await screen.service.deletedPaths == ["users/me/progress_photos/new.jpg"])
        #expect(await TestManagers.eventually { screen.presenter.photos.map(\.id) == ["old"] })
    }

    // MARK: Compare

    private func shownIds(_ screen: Screen) -> [String] {
        screen.presenter.pair.map { [$0.before.id, $0.after.id] } ?? []
    }

    @Test("Test The First And The Latest Show Until One Is Tapped, Then The Last Two Tapped")
    func testPairFollowsTheTaps() async {
        let photos = [photo("a", daysAgo: 40), photo("b", daysAgo: 30), photo("c", daysAgo: 20), photo("d", daysAgo: 1)]
        let screen = await makeScreen(photos: photos)
        #expect(await TestManagers.eventually { screen.presenter.photos.count == 4 })
        #expect(shownIds(screen) == ["a", "d"])

        screen.presenter.onPhotoPressed(photos[1])
        #expect(shownIds(screen) == ["b", "d"], "a first tap keeps the latest beside it")

        screen.presenter.onPhotoPressed(photos[2])
        #expect(shownIds(screen) == ["b", "c"], "the older first, whichever was tapped first")

        screen.presenter.onPhotoPressed(photos[2])
        #expect(shownIds(screen) == ["b", "c"], "a photo already showing stays")
    }

    @Test("Test Only Photos Of One Pose Are Compared")
    func testPoseKeepsToItself() async {
        let screen = await makeScreen(photos: [
            photo("front-1", daysAgo: 30), photo("front-2", daysAgo: 2),
            photo("side-1", daysAgo: 30, pose: .side), photo("side-2", daysAgo: 1, pose: .side)
        ])
        #expect(await TestManagers.eventually { screen.presenter.photos.count == 4 })
        #expect(screen.presenter.pose == .side, "the pose of the latest photo")
        #expect(shownIds(screen) == ["side-1", "side-2"])

        screen.presenter.onPosePicked(.front)
        #expect(shownIds(screen) == ["front-1", "front-2"])

        screen.presenter.onPosePicked(.back)
        #expect(screen.presenter.pair == nil)
    }

    @Test("Test Compare Opens The Two On The Stage")
    func testCompareOpensThePair() async {
        let screen = await makeScreen(photos: [photo("old", daysAgo: 30)])
        #expect(await TestManagers.eventually { screen.presenter.photos.count == 1 })
        screen.presenter.onComparePressed()
        #expect(screen.router.compared.isEmpty, "one photo has nothing to stand beside")

        let two = await makeScreen(photos: [photo("new", daysAgo: 1), photo("old", daysAgo: 30)])
        #expect(await TestManagers.eventually { two.presenter.photos.count == 2 })
        two.presenter.onComparePressed()
        #expect(two.router.compared.first?.pair.before.id == "old")
        #expect(two.router.compared.first?.pair.after.id == "new")
    }

    @Test("Test The Weight Between Two Photos Needs Both Of Them")
    func testWeightChangeNeedsBoth() {
        let figures = ProgressFigures(weightUnit: .kilograms, lengthUnit: .centimeters, loadUnit: { _ in .kilograms })
        let old = photo("old", daysAgo: 42, weightKg: 84.6)
        let weighed = PhotoPair(before: old, after: photo("new", daysAgo: 0, weightKg: 82.6), figures: figures)
        #expect(weighed.weightChange == figures.change(-2, .bodyWeight))

        let unweighed = PhotoPair(before: old, after: photo("new", daysAgo: 0), figures: figures)
        #expect(unweighed.weightChange == nil)
        #expect(!unweighed.span.isEmpty)
    }

    @Test("Test A Photo That Can't Be Loaded Is Not Shared")
    func testShareWithoutPictures() async throws {
        let screen = await makeScreen(photos: [photo("new", daysAgo: 1), photo("old", daysAgo: 30)])
        #expect(await TestManagers.eventually { screen.presenter.photos.count == 2 })
        await screen.presenter.onSharePressed(try #require(screen.presenter.pair))
        #expect(screen.router.alertTitles == ["Unable to Load Photo"])
    }
}
