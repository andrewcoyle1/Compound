import SwiftUI

/// The SwiftUI app's accent: the label color, black on light and white on dark.
extension ShapeStyle where Self == Color {
    static var accent: Color { Color(uiColor: .label) }
}

extension ColorScheme {
    /// What a label on an accent fill is drawn in.
    var inverseLabel: Color { self == .dark ? .black : .white }
}
