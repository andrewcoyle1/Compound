import SwiftUI
import PhotosUI

@Observable
@MainActor
class ProgressPhotosPresenter {

    private let interactor: ProgressPhotosInteractor
    private let router: ProgressPhotosRouter

    /// In the order they were tapped; at most two. Until two are tapped the first and the latest show.
    private(set) var selectedIds: [String] = []
    /// Nil until one is picked: the pose of the latest photo shows.
    private var pickedPose: ProgressPhotoModel.Pose?
    private(set) var isUploading = false
    private(set) var pendingImage: PlatformImage?
    var isCameraPresented = false
    var isLibraryPresented = false
    var isPoseDialogPresented = false
    var libraryItem: PhotosPickerItem?
    var photoPendingDelete: ProgressPhotoModel?

    init(interactor: ProgressPhotosInteractor, router: ProgressPhotosRouter) {
        self.interactor = interactor
        self.router = router
    }

    var photos: [ProgressPhotoModel] {
        interactor.progressPhotos
    }

    var figures: ProgressFigures {
        ProgressFigures(
            weightUnit: interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms,
            lengthUnit: interactor.currentUser?.submittedLengthUnitPreference ?? .centimeters,
            loadUnit: { _ in .kilograms }
        )
    }

    var pose: ProgressPhotoModel.Pose {
        pickedPose ?? photos.max { $0.date < $1.date }?.pose ?? .front
    }

    /// The pose's photos, newest first.
    var posePhotos: [ProgressPhotoModel] {
        photos.filter { $0.pose == pose }.sorted { $0.date > $1.date }
    }

    /// The two on the stage, the older first whichever order they were tapped in.
    var pair: PhotoPair? {
        let shown = posePhotos
        guard shown.count > 1, let latest = shown.first, let first = shown.last else { return nil }
        let picked = selectedIds.compactMap { id in shown.first { $0.id == id } }
        let two = (picked.count == 2 ? picked : [first, latest]).sorted { $0.date < $1.date }
        return PhotoPair(before: two[0], after: two[1], figures: figures)
    }

    func isSelected(_ photo: ProgressPhotoModel) -> Bool {
        guard let pair else { return false }
        return pair.before.id == photo.id || pair.after.id == photo.id
    }

    func onPosePicked(_ pose: ProgressPhotoModel.Pose) {
        guard pose != self.pose else { return }
        pickedPose = pose
        selectedIds = []
    }

    // MARK: Lifecycle

    func onViewAppear() async {
        interactor.trackScreenEvent(event: Event.onAppear)
        await interactor.startListeningForProgressPhotos()
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    // MARK: Add

    /// The pose the camera was opened for. Chosen before the shutter, so a camera photo saves as
    /// soon as the camera closes; only a library photo is asked which pose it is.
    private(set) var cameraPose: ProgressPhotoModel.Pose?

    func onCameraPressed(pose: ProgressPhotoModel.Pose) {
        cameraPose = pose
        isCameraPresented = true
    }

    func onLibraryPressed() {
        isLibraryPresented = true
    }

    func onLibraryItemChanged() async {
        guard let item = libraryItem else { return }
        libraryItem = nil
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = PlatformImage(data: data) else {
                throw AppError("That photo could not be loaded.")
            }
            onImagePicked(image)
        } catch {
            interactor.trackEvent(event: Event.loadLibraryPhotoFail(error: error))
            router.showAlert(title: String(localized: "Unable to Load Photo"), error: error)
        }
    }

    /// The pose is asked for once the image is in hand.
    func onImagePicked(_ image: PlatformImage) {
        pendingImage = image
        isPoseDialogPresented = true
    }

    /// The camera hands its image over while its cover is still up, so the upload waits for the
    /// cover to go and the progress overlay is not hidden behind it.
    func onCameraImagePicked(_ image: PlatformImage) {
        pendingImage = image
    }

    func onCameraDismissed() async {
        let pose = cameraPose
        cameraPose = nil
        guard pendingImage != nil else { return }
        if let pose {
            await onPoseSelected(pose)
        } else {
            isPoseDialogPresented = true
        }
    }

    func onPoseCancelled() {
        pendingImage = nil
    }

    func onPoseSelected(_ pose: ProgressPhotoModel.Pose) async {
        guard let image = pendingImage else { return }
        pendingImage = nil
        isUploading = true
        defer { isUploading = false }
        interactor.trackEvent(event: Event.addStart(pose: pose))
        do {
            try await interactor.addProgressPhoto(image: image, pose: pose)
            interactor.trackEvent(event: Event.addSuccess(pose: pose))
            interactor.playHaptic(option: .success)
            // The new photo is the one to look at.
            pickedPose = pose
            selectedIds = []
        } catch {
            interactor.trackEvent(event: Event.addFail(error: error))
            router.showAlert(title: String(localized: "Unable to Add Photo"), error: error)
        }
    }

    // MARK: Select and compare

    /// The photo takes the place of the one tapped longest ago, so the two showing are always the
    /// latest two tapped. The first tap keeps the latest photo, to set that day beside now.
    func onPhotoPressed(_ photo: ProgressPhotoModel) {
        guard let pair, !isSelected(photo) else { return }
        let shown = [pair.before.id, pair.after.id]
        let kept = selectedIds.last { shown.contains($0) } ?? pair.after.id
        selectedIds = [kept, photo.id]
    }

    func onComparePressed() {
        guard let pair else { return }
        interactor.trackEvent(event: Event.compare)
        router.showProgressPhotoCompareView(
            delegate: ProgressPhotoCompareDelegate(pair: pair, onShare: { [weak self] in await self?.onSharePressed(pair) })
        )
    }

    func onSharePressed(_ pair: PhotoPair) async {
        interactor.trackEvent(event: Event.share)
        guard let picture = await PhotoPairCard.render(pair) else {
            router.showSimpleAlert(
                title: String(localized: "Unable to Load Photo"),
                subtitle: String(localized: "Check your connection and try again.")
            )
            return
        }
        router.showShareSheet(items: [picture])
    }

    // MARK: Delete

    func onDeletePressed(_ photo: ProgressPhotoModel) {
        photoPendingDelete = photo
    }

    func onDeleteConfirmed() async {
        guard let photo = photoPendingDelete else { return }
        photoPendingDelete = nil
        selectedIds.removeAll { $0 == photo.id }
        interactor.trackEvent(event: Event.deleteStart)
        do {
            try await interactor.deleteProgressPhoto(photo)
            interactor.trackEvent(event: Event.deleteSuccess)
        } catch {
            interactor.trackEvent(event: Event.deleteFail(error: error))
            router.showAlert(title: String(localized: "Unable to Delete Photo"), error: error)
        }
    }
}

extension ProgressPhotosPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case loadLibraryPhotoFail(error: Error)
        case addStart(pose: ProgressPhotoModel.Pose)
        case addSuccess(pose: ProgressPhotoModel.Pose)
        case addFail(error: Error)
        case compare
        case share
        case deleteStart
        case deleteSuccess
        case deleteFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:      return "ProgressPhotosView_Appear"
            case .onDisappear:   return "ProgressPhotosView_Disappear"
            case .loadLibraryPhotoFail: return "ProgressPhotosView_LoadLibraryPhoto_Fail"
            case .addStart:      return "ProgressPhotosView_Add_Start"
            case .addSuccess:    return "ProgressPhotosView_Add_Success"
            case .addFail:       return "ProgressPhotosView_Add_Fail"
            case .compare:       return "ProgressPhotosView_Compare"
            case .share:         return "ProgressPhotosView_Share"
            case .deleteStart:   return "ProgressPhotosView_Delete_Start"
            case .deleteSuccess: return "ProgressPhotosView_Delete_Success"
            case .deleteFail:    return "ProgressPhotosView_Delete_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .addStart(let pose), .addSuccess(let pose):
                return ["pose": pose.rawValue]
            case .addFail(let error), .deleteFail(let error), .loadLibraryPhotoFail(let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .addFail, .deleteFail, .loadLibraryPhotoFail: return .severe
            default:                    return .analytic
            }
        }
    }
}
