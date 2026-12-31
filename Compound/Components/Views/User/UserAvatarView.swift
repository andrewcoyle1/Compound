//
//  UserAvatarView.swift
//  Compound
//
//  One picture of a person, shared by every screen that shows people.
//

import SwiftUI

/// A person's picture, falling back to the system person glyph.
struct UserAvatarView: View {

    let imageUrl: String?
    var size: CGFloat = ControlSize.row

    var body: some View {
        ZStack {
            Image(systemName: "person.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.inkSecondary)

            if let imageUrl {
                ImageLoaderView(urlString: imageUrl, clipShape: AnyShape(Circle()))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        // The name beside it already says who this is; the picture adds nothing to VoiceOver.
        .accessibilityHidden(true)
    }
}

#Preview {
    UserAvatarView(imageUrl: nil)
}
