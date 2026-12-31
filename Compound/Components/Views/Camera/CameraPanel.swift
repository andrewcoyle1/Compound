//
//  CameraPanel.swift
//  Compound
//
//  A camera where the keyboard would be, with the screen it is for still in view above it.
//

import SwiftUI

/// How tall the camera is, and where a pull on it leads.
enum CameraPanelStop: Equatable {
    case low
    case tall
    case closed

    /// Its share of the screen between its bars.
    private static let lowShare: CGFloat = 0.4
    /// What the card's row over the camera takes at the usual text size.
    static let row: CGFloat = 108
    /// Below this its buttons would run into each other.
    private static let least: CGFloat = 200
    /// How far a pull has to be headed before it counts.
    private static let reach: CGFloat = 90

    /// Where it settles after a pull headed `pulled` points up, or down when that is negative.
    func after(pulled: CGFloat) -> CameraPanelStop {
        guard abs(pulled) >= Self.reach else { return self }
        switch self {
        case .low: return pulled > 0 ? .tall : .closed
        case .tall: return pulled > 0 ? .tall : .low
        case .closed: return .closed
        }
    }

    /// Its height on a screen this long, under a row this tall, while it is pulled `pulled` points up.
    func height(in length: CGFloat, under row: CGFloat = Self.row, pulled: CGFloat = 0) -> CGFloat {
        let low = max(Self.least, length * Self.lowShare)
        let tall = max(low, length - row)
        let resting = self == .tall ? tall : low
        return min(tall, max(Self.least / 2, resting + pulled))
    }
}

/// The camera in a screen's foot card, under whatever that card says. Pull it up for more room, or down to
/// close it. It is laid out for `footCard`, whose sides and bottom it reaches past.
struct CameraPanel<Feed: View, MenuItems: View, Control: View>: View {
    let onClose: () -> Void
    let onLibrary: () -> Void
    /// The camera's picture, edge to edge.
    @ViewBuilder let feed: Feed
    /// Behind the ellipsis.
    @ViewBuilder let menu: MenuItems
    /// In the middle at the foot: a shutter, or what to point at.
    @ViewBuilder let control: Control

    @State private var stop: CameraPanelStop = .low
    @State private var pulled: CGFloat = 0

    var body: some View {
        feed
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .overlay(alignment: .bottom) { control.padding(.bottom, CameraMetrics.edge) }
            .overlay(alignment: .bottomLeading) {
                Button("Choose a Photo", systemImage: Symbol.photo, action: onLibrary)
                    .padding(CameraMetrics.edge)
            }
            .overlay(alignment: .topLeading) {
                Button("Close the Camera", systemImage: Symbol.close, action: onClose)
                    .padding(CameraMetrics.edge)
            }
            .overlay(alignment: .topTrailing) {
                Menu { menu } label: { Label("More", systemImage: Symbol.more) }
                    .padding(CameraMetrics.edge)
            }
            .overlay(alignment: .top) { grabber }
            .buttonStyle(CameraButtonStyle())
            .menuStyle(.button)
            // Over the camera's picture everything is as it is in the dark.
            .environment(\.colorScheme, .dark)
            .modifier(CameraPanelFrame(stop: stop, pulled: pulled))
            .gesture(pull)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Camera")
            .accessibilityAction(.escape, onClose)
    }

    private var grabber: some View {
        Capsule()
            .fill(.white.opacity(0.9))
            .frame(width: CameraMetrics.grabber.width, height: CameraMetrics.grabber.height)
            .padding(.top, Spacing.s)
            .padding(.horizontal, Spacing.xl)
            .padding(.bottom, Spacing.l)
            .contentShape(.rect)
            .accessibilityElement()
            .accessibilityLabel("Camera size")
            .accessibilityValue(stop == .tall ? Text("Tall") : Text("Short"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: settle(at: .tall)
                case .decrement: settle(at: .low)
                @unknown default: break
                }
            }
    }

    private var pull: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { pulled = -$0.translation.height }
            .onEnded { settle(at: stop.after(pulled: -$0.predictedEndTranslation.height)) }
    }

    private func settle(at next: CameraPanelStop) {
        withReducedMotionAnimation(.plate) {
            pulled = 0
            if next != .closed { stop = next }
        }
        if next == .closed { onClose() }
    }
}

/// What takes the camera's place when there is nothing to see through it: why, and what to do instead.
struct CameraNotice<Content: View>: View {
    let title: Text
    let explanation: Text
    let onClose: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                HStack(alignment: .top, spacing: Spacing.s) {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        title.plateFont(.title).accessibilityAddTraits(.isHeader)
                        explanation.plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Close the Camera", systemImage: Symbol.close, action: onClose)
                        .buttonStyle(.plateRoundOnCanvas)
                }
                content
            }
            .padding(Spacing.l)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .modifier(CameraPanelFrame(stop: .low, pulled: 0))
    }
}

enum CameraMetrics {
    /// From the card's edges, and the screen's.
    static let inset: CGFloat = Spacing.s
    /// From the picture's edges to what is on it.
    static let edge: CGFloat = Spacing.m
    static let topRadius: CGFloat = PlateMetrics.footRadius
    /// Rounder below, where it follows the screen's own corners.
    static let bottomRadius: CGFloat = 46
    static let grabber = CGSize(width: 40, height: 5)
    static let shutter: CGFloat = 70
}

/// Out past the card's own padding, and down past the safe area to just above the screen's edge.
private struct CameraPanelFrame: ViewModifier {
    let stop: CameraPanelStop
    let pulled: CGFloat

    /// Large text makes the row over the camera taller.
    @ScaledMetric(relativeTo: .title2) private var row = CameraPanelStop.row

    func body(content: Content) -> some View {
        Color.clear
            .containerRelativeFrame(.vertical) { length, _ in stop.height(in: length, under: row, pulled: pulled) }
            .overlay {
                content
                    .clipShape(.rect(
                        topLeadingRadius: CameraMetrics.topRadius,
                        bottomLeadingRadius: CameraMetrics.bottomRadius,
                        bottomTrailingRadius: CameraMetrics.bottomRadius,
                        topTrailingRadius: CameraMetrics.topRadius,
                        style: .continuous
                    ))
                    .padding(.bottom, CameraMetrics.inset)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
            .padding(.horizontal, CameraMetrics.inset - PlateMetrics.footPadding)
            .padding(.bottom, -Spacing.m)
    }
}

/// A round button over the camera's picture, which can be any color.
struct CameraButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .plateFont(.action)
            .foregroundStyle(.white)
            .frame(width: PlateMetrics.target, height: PlateMetrics.target)
            .background(.black.opacity(0.55), in: .circle)
            .contentShape(.circle)
            .opacity(configuration.isPressed ? 0.6 : 1)
            // The circle can't grow over the picture, so holding it shows it large.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityShowsLargeContentViewer { configuration.label }
    }
}

/// A few words over the camera's picture.
struct CameraPill<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: Spacing.s) { content }
            .plateFont(.detailStrong)
            .foregroundStyle(.white)
            .padding(.horizontal, Spacing.l)
            .frame(minHeight: PlateMetrics.target)
            .background(.black.opacity(0.55), in: .capsule)
            // Clear of the photo library's button.
            .padding(.horizontal, PlateMetrics.target + CameraMetrics.edge + Spacing.s)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// Four corners round what the camera should be pointed at.
struct CameraBrackets: View {
    let size: CGSize

    @State private var isIn = false

    var body: some View {
        Corners()
            .stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            .frame(maxWidth: size.width, maxHeight: size.height)
            .scaleEffect(isIn ? 1 : 1.15)
            .opacity(isIn ? 1 : 0)
            .onAppear { withReducedMotionAnimation(.settle) { isIn = true } }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private struct Corners: Shape {
        func path(in rect: CGRect) -> Path {
            let radius: CGFloat = 16
            let arm: CGFloat = 28
            var path = Path()
            for corner in [(rect.minX, rect.minY, 1.0, 1.0), (rect.maxX, rect.minY, -1, 1), (rect.maxX, rect.maxY, -1, -1), (rect.minX, rect.maxY, 1, -1)] {
                let (edgeX, edgeY, right, down) = corner
                path.move(to: CGPoint(x: edgeX, y: edgeY + arm * down))
                path.addLine(to: CGPoint(x: edgeX, y: edgeY + radius * down))
                path.addQuadCurve(to: CGPoint(x: edgeX + radius * right, y: edgeY), control: CGPoint(x: edgeX, y: edgeY))
                path.addLine(to: CGPoint(x: edgeX + arm * right, y: edgeY))
            }
            return path
        }
    }
}

// MARK: - Without a camera

extension EnvironmentValues {
    /// Draws something to point at in place of the camera, for previews and screenshots: a simulator has none.
    @Entry var showsSampleCamera = false
}

/// What the camera would see.
struct SampleScene: View {
    enum Subject { case barcode, label, meal }

    let subject: Subject

    var body: some View {
        ZStack {
            Color(uiColor: .systemBrown)
            switch subject {
            case .barcode:
                Image(systemName: "barcode")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.black)
                    .padding(Spacing.l)
                    .background(.white, in: .rect(cornerRadius: Radius.s, style: .continuous))
                    .frame(maxWidth: 200)
            case .label:
                VStack(alignment: .leading, spacing: Spacing.s) {
                    ForEach([1.0, 0.7, 0.85, 0.6, 0.75], id: \.self) { share in
                        Capsule().fill(.black.opacity(0.7)).frame(width: 150 * share, height: 8)
                    }
                }
                .padding(Spacing.l)
                .background(.white, in: .rect(cornerRadius: Radius.s, style: .continuous))
            case .meal:
                Circle()
                    .fill(.white)
                    .overlay { FoodArt(name: "", picked: .chickenBreast, size: 110) }
                    .padding(Spacing.xxl)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct CameraPanelPreview: View {
    var body: some View {
        ScrollView { Text(verbatim: "The screen above").padding() }
            .frame(maxWidth: .infinity)
            .background(Color.canvas)
            .footCard {
                CameraPanel(onClose: { }, onLibrary: { }, feed: {
                    SampleScene(subject: .barcode).overlay { CameraBrackets(size: CGSize(width: 230, height: 140)) }
                }, menu: {
                    Button("Type It In", systemImage: Symbol.keypad) { }
                }, control: {
                    CameraPill { Text("Point at a barcode") }
                })
            }
    }
}

#Preview("Light") { CameraPanelPreview().preferredColorScheme(.light) }
#Preview("Dark") { CameraPanelPreview().preferredColorScheme(.dark) }
#Preview("Accessibility size") { CameraPanelPreview().dynamicTypeSize(.accessibility3) }
#Preview("Notice") {
    Color.canvas.footCard {
        CameraNotice(title: Text("New to Us"), explanation: Text("Do this once, and next time it scans."), onClose: { }, content: {
            SheetTile(title: "Type It In", symbol: Symbol.keypad) { }
        })
    }
}
