import ExpoModulesCore
import SwiftUI

struct ShareCardStat: Record {
  @Field var label = ""
  @Field var value = ""
}

struct ShareCardHighlight: Record {
  @Field var text = ""
  @Field var symbol = ""
  /// A system color's name.
  @Field var tint = ""
}

/// What a share card prints, worded by `shareCard.ts`.
struct ShareCard: Record {
  @Field var isStory = true
  @Field var name: String?
  @Field var avatarUrl: String?
  @Field var title = ""
  @Field var date = ""
  @Field var takeaway: String?
  @Field var stats: [ShareCardStat] = []
  @Field var highlights: [ShareCardHighlight] = []

  /// Draws it and answers the picture's file, 1080 pixels wide.
  @MainActor
  func render() async throws -> URL {
    // The renderer draws once and waits for nothing.
    let renderer = ImageRenderer(content: ShareCardView(card: self, avatar: await loadAvatar()))
    renderer.scale = 3
    guard let picture = renderer.uiImage?.pngData() else { throw ShareCardNotDrawn() }
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(isStory ? "Compound Story.png" : "Compound.png")
    try picture.write(to: file, options: .atomic)
    return file
  }

  /// One that can't be fetched soon is left out, and the initial is shown.
  private func loadAvatar() async -> UIImage? {
    guard let url = avatarUrl.flatMap(URL.init(string:)), url.scheme?.hasPrefix("http") == true else { return nil }
    guard let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 5)) else { return nil }
    return UIImage(data: data)
  }
}

final class ShareCardNotDrawn: Exception, @unchecked Sendable {
  override var reason: String { "The share card could not be drawn" }
}

/// A finished workout or week as a picture for a story or a square post.
private struct ShareCardView: View {
  let card: ShareCard
  let avatar: UIImage?

  private var isStory: Bool { card.isStory }

  var body: some View {
    VStack(alignment: .leading, spacing: isStory ? 20 : 10) {
      appMark
      Spacer(minLength: 0)
      if card.name != nil || avatar != nil { author }
      VStack(alignment: .leading, spacing: 4) {
        Text(card.title)
          .font(.system(size: isStory ? 34 : 24, weight: .bold))
          .lineLimit(2)
          .minimumScaleFactor(0.8)
          .fixedSize(horizontal: false, vertical: true)
        Text(card.date).font(.subheadline).foregroundStyle(.white.opacity(0.75))
      }
      if let takeaway = card.takeaway {
        Text(takeaway).font(.headline).fixedSize(horizontal: false, vertical: true)
      }
      HStack(alignment: .top, spacing: isStory ? 24 : 16) {
        ForEach(Array(card.stats.enumerated()), id: \.offset) { _, stat in
          VStack(alignment: .leading, spacing: 2) {
            Text(stat.label.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
            Text(stat.value)
              .font(.system(size: isStory ? 24 : 18, weight: .bold, design: .rounded))
              .minimumScaleFactor(0.7)
          }
          .lineLimit(1)
        }
      }
      if !card.highlights.isEmpty {
        FlowLayout(spacing: 6) {
          ForEach(Array(card.highlights.enumerated()), id: \.offset) { _, highlight in capsule(highlight) }
        }
      }
    }
    .padding(isStory ? 28 : 20)
    // A story's reply bar lies over the bottom of the picture.
    .padding(.bottom, isStory ? 72 : 0)
    .frame(width: 360, height: isStory ? 640 : 360, alignment: .topLeading)
    .background(LinearGradient(colors: [Color(white: 0.32), Color(white: 0.14), .black], startPoint: .topLeading, endPoint: .bottomTrailing))
    .foregroundStyle(.white)
    .environment(\.colorScheme, .dark)
    .dynamicTypeSize(.large)
  }

  private var appMark: some View {
    HStack(spacing: 8) {
      if let icon = Bundle.compoundViews("CompoundViewsImages")?.url(forResource: "share-card-mark", withExtension: "png").flatMap({ UIImage(contentsOfFile: $0.path) }) {
        Image(uiImage: icon).resizable().scaledToFit().frame(width: 24, height: 24).clipShape(.rect(cornerRadius: 6))
      }
      Text(verbatim: "Compound").font(.subheadline.weight(.semibold))
    }
  }

  private var author: some View {
    let size: CGFloat = isStory ? 44 : 32
    return HStack(spacing: 10) {
      Group {
        if let avatar {
          Image(uiImage: avatar).resizable().scaledToFill()
        } else {
          Circle().fill(.white.opacity(0.2)).overlay(Text(String((card.name ?? "").prefix(1))).font(.headline))
        }
      }
      .frame(width: size, height: size)
      .clipShape(.circle)
      .overlay(Circle().stroke(.white.opacity(0.6), lineWidth: 1.5))
      if let name = card.name {
        Text(name).font(isStory ? .headline : .subheadline.weight(.semibold)).lineLimit(1)
      }
    }
  }

  private func capsule(_ highlight: ShareCardHighlight) -> some View {
    HStack(spacing: 4) {
      Image(systemName: highlight.symbol).foregroundStyle(tint(highlight.tint))
      Text(highlight.text)
    }
    .font(.caption.weight(.semibold))
    .lineLimit(1)
    .padding(.horizontal, 10)
    .padding(.vertical, 5)
    .background(.white.opacity(0.15), in: .capsule)
  }

  private func tint(_ name: String) -> Color {
    switch name {
    case "yellow": .yellow
    case "orange": .orange
    default: .blue
    }
  }
}
