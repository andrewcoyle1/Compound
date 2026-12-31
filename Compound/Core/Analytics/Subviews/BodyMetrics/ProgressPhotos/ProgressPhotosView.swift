//
//  ProgressPhotosView.swift
//  Compound
//

import SwiftUI
import PhotosUI

/// Two photos of one pose with a finger to wipe between them, and the rest of that pose under them.
struct ProgressPhotosView: View {

    @State var presenter: ProgressPhotosPresenter
    @State private var split = 0.5
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var hasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    var body: some View {
        ScrollView {
            Group {
                if presenter.photos.isEmpty { empty } else { photos }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas)
        .navigationTitle("Progress Photos")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .footCard(phase: presenter.pair == nil) { foot }
        .task { await presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .modifier(PhotoTaking(presenter: presenter))
    }

    // MARK: - Photos

    private var photos: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            stage.settles(0)
            SegmentPills(
                options: ProgressPhotoModel.Pose.allCases,
                selection: Binding(get: { presenter.pose }, set: { presenter.onPosePicked($0) }),
                title: \.name
            )
            .settles(1)
            if presenter.posePhotos.count > 1 || presenter.isUploading { strip.settles(2) }
        }
        .reducedMotionAnimation(.plate, value: presenter.photos)
        .reducedMotionAnimation(.plate, value: presenter.pose)
    }

    @ViewBuilder
    private var stage: some View {
        if let pair = presenter.pair {
            PhotoWipe(pair: pair, split: $split)
                .onTapGesture { presenter.onComparePressed() }
                .accessibilityAction(named: "Compare") { presenter.onComparePressed() }
                .contextMenu { deleteButtons }
        } else if let photo = presenter.posePhotos.first {
            PhotoTile(photo: photo, ratio: 1)
                .overlay(alignment: .bottomLeading) {
                    PhotoTag(weight: PhotoPair.weight(of: photo, figures: presenter.figures), day: PhotoPair.day(of: photo))
                        .padding(Spacing.m)
                }
                .clipShape(.rect(cornerRadius: Radius.xl, style: .continuous))
                .contextMenu { deleteButtons }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(PhotoPair.spoken(photo, figures: presenter.figures))
                .accessibilityAction(named: "Delete") { presenter.onDeletePressed(photo) }
            ProgressNote(
                title: String(localized: "One more and you can compare"),
                detail: String(localized: "Take it in the same place and the same light.")
            )
        } else {
            posePlate(presenter.pose, ratio: 1)
        }
    }

    private var strip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s) {
                if presenter.isUploading {
                    MarkLoader()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .plateSurface(.missing)
                        .aspectRatio(3 / 5, contentMode: .fit)
                        .accessibilityLabel("Saving your photo")
                }
                ForEach(presenter.posePhotos) { photo in
                    Button { presenter.onPhotoPressed(photo) } label: { face(photo) }
                        .buttonStyle(.platePress)
                        .contextMenu {
                            Button("Delete", systemImage: Symbol.delete, role: .destructive) { presenter.onDeletePressed(photo) }
                        }
                        .accessibilityLabel(PhotoPair.spoken(photo, figures: presenter.figures))
                        .accessibilityAddTraits(presenter.isSelected(photo) ? .isSelected : [])
                        .accessibilityAction(named: "Delete") { presenter.onDeletePressed(photo) }
                }
            }
            .frame(height: ChartHeight.regular)
            .padding(.horizontal, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Spacing.l)
        .sensoryFeedback(.selection, trigger: presenter.selectedIds)
    }

    private func face(_ photo: ProgressPhotoModel) -> some View {
        PhotoTile(photo: photo, ratio: 3 / 5)
            .overlay(alignment: .bottom) { PhotoTag(day: PhotoPair.day(of: photo)).padding(Spacing.xs) }
            .clipShape(.rect(cornerRadius: Radius.l, style: .continuous))
            .overlay {
                if presenter.isSelected(photo) {
                    RoundedRectangle(cornerRadius: Radius.l, style: .continuous).strokeBorder(.tint, lineWidth: PlateMetrics.line)
                }
            }
    }

    // MARK: - None yet

    private var empty: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            StageTitle(
                title: String(localized: "See It Change"),
                lines: [String(localized: "One photo now gives you something to look back at.")],
                isShort: true
            )
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout(spacing: Spacing.s))
            layout {
                ForEach(Array(ProgressPhotoModel.Pose.allCases.enumerated()), id: \.element) { index, pose in
                    posePlate(pose, ratio: dynamicTypeSize.isAccessibilitySize ? 2 : 9 / 20).settles(index)
                }
            }
            ProgressNote(symbol: "lock", title: whoSees)
                .settles(3)
        }
    }

    private var whoSees: String {
        CoachAccess.isReleased
            ? String(localized: "Only you can see these. Followers and the coach never do.") : String(localized: "Only you see these.")
    }

    /// A pose with nothing in it yet. A tap takes it, or chooses it where there is no camera.
    private func posePlate(_ pose: ProgressPhotoModel.Pose, ratio: CGFloat) -> some View {
        Button { take(pose) } label: {
            VStack(spacing: Spacing.m) {
                if presenter.isUploading {
                    MarkLoader()
                } else {
                    Image(systemName: pose.symbol).iconSize(.large).accessibilityHidden(true)
                }
                Text(verbatim: pose.name).plateFont(.plateTitle)
            }
            .foregroundStyle(.inkSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aspectRatio(ratio, contentMode: .fit)
            .plateSurface(.missing)
        }
        .buttonStyle(.platePress)
        .disabled(presenter.isUploading)
        .accessibilityLabel(pose.photoTitle)
        .accessibilityHint(hasCamera ? Text("Take a Photo") : Text("Choose from Library"))
    }

    // MARK: - Foot and toolbar

    private var foot: some View {
        let pair = presenter.pair
        let count = presenter.photos.count
        return FootFigure(
            figure: pair.map { $0.weightChange ?? $0.span } ?? count.formatted(),
            unit: pair?.weightChange == nil ? nil : pair?.weightUnit,
            detail: pair != nil
                ? String(localized: "between these two photos")
                : count == 1 ? String(localized: "photo") : String(localized: "photos")
        ) {
            if presenter.photos.isEmpty && hasCamera {
                Button("Choose from Library", systemImage: Symbol.photo) { presenter.onLibraryPressed() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plateRoundOnCanvas)
            }
            Button { take(presenter.pose) } label: {
                Label(hasCamera ? "Take a Photo" : "Choose a Photo", systemImage: hasCamera ? Symbol.camera : Symbol.photo)
            }
            .buttonStyle(.platePrimary)
        }
        .disabled(presenter.isUploading)
    }

    /// The pose is known before the shutter, so a camera photo saves with no question afterwards.
    private func take(_ pose: ProgressPhotoModel.Pose) {
        if hasCamera { presenter.onCameraPressed(pose: pose) } else { presenter.onLibraryPressed() }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if !presenter.photos.isEmpty {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if presenter.pair != nil {
                        Button("Compare", systemImage: Symbol.splitSides) { presenter.onComparePressed() }
                    }
                    Button("Choose from Library", systemImage: Symbol.photo) { presenter.onLibraryPressed() }
                        .disabled(presenter.isUploading)
                    Section { deleteButtons }
                } label: {
                    Image(systemName: Symbol.more)
                }
                .accessibilityLabel("More")
            }
        }
    }

    /// Of the photos on the stage, by their dates.
    @ViewBuilder
    private var deleteButtons: some View {
        let shown = presenter.pair.map { [$0.before, $0.after] } ?? Array(presenter.posePhotos.prefix(1))
        ForEach(shown) { photo in
            Button("Delete \(PhotoPair.day(of: photo))", systemImage: Symbol.delete, role: .destructive) {
                presenter.onDeletePressed(photo)
            }
        }
    }
}

/// The library, the camera and the two questions, away from the screen's own drawing.
private struct PhotoTaking: ViewModifier {
    @Bindable var presenter: ProgressPhotosPresenter

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $presenter.isLibraryPresented, selection: $presenter.libraryItem, matching: .images)
            .onChange(of: presenter.libraryItem) {
                Task { await presenter.onLibraryItemChanged() }
            }
            .fullScreenCover(
                isPresented: $presenter.isCameraPresented,
                onDismiss: { Task { await presenter.onCameraDismissed() } },
                content: {
                    ProgressPhotoCameraPicker { presenter.onCameraImagePicked($0) }
                        .ignoresSafeArea()
                }
            )
            .confirmationDialog("Which pose is this?", isPresented: $presenter.isPoseDialogPresented, titleVisibility: .visible) {
                ForEach(ProgressPhotoModel.Pose.allCases, id: \.self) { pose in
                    Button(pose.name) {
                        Task { await presenter.onPoseSelected(pose) }
                    }
                }
                Button("Cancel", role: .cancel) { presenter.onPoseCancelled() }
            }
            .confirmationDialog(
                "Delete this photo?",
                isPresented: Binding(
                    get: { presenter.photoPendingDelete != nil },
                    set: { if !$0 { presenter.photoPendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    Task { await presenter.onDeleteConfirmed() }
                }
            }
    }
}

extension CoreBuilder {

    func progressPhotosView(router: AnyRouter) -> some View {
        ProgressPhotosView(
            presenter: ProgressPhotosPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
        )
    }
}

extension CoreRouter {

    func showProgressPhotosView() {
        router.showScreen(.push) { router in
            builder.progressPhotosView(router: router)
        }
    }
}

#Preview("Two photos") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.progressPhotosView(router: router)
    }
}
