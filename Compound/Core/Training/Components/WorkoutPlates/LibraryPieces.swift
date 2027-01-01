//
//  LibraryPieces.swift
//  Compound
//
//  What the Programs, Workouts and Exercises libraries share.
//

import SwiftUI

/// A few picks that may not fit across: they scroll. The picked one is black.
struct PickRow<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s) {
                ForEach(options, id: \.self) { option in
                    Button(title(option)) { selection = option }
                        .buttonStyle(PickStyle(isPicked: option == selection))
                        .accessibilityAddTraits(option == selection ? .isSelected : [])
                }
            }
            .padding(.horizontal, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Spacing.l)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// The search field in a library's foot, where the thumb is.
struct SearchFoot: View {
    let prompt: String
    @Binding var text: String

    @FocusState private var isTyping: Bool
    @Environment(\.foldedFootHeight) private var foldedHeight

    var body: some View {
        HStack(spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Image(systemName: Symbol.search)
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                    .accessibilityHidden(true)
                TextField(prompt, text: $text)
                    .plateFont(.body)
                    .focused($isTyping)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
            }
            .padding(.horizontal, Spacing.l)
            .frame(maxWidth: .infinity, minHeight: foldedHeight ?? PlateMetrics.action)
            // Folded, the row beside the tab is the field.
            .background(foldedHeight == nil ? Color.quietFill : .clear, in: .capsule)
            .contentShape(.capsule)
            .onTapGesture { isTyping = true }
            if isTyping || !text.isEmpty {
                Button("Stop Searching", systemImage: Symbol.close) {
                    text = ""
                    isTyping = false
                }
                .buttonStyle(.plateRound)
                .insetWhenFolded()
            }
        }
    }
}

/// A workout or a plan in a library: its name, up to three of its drawings, one figure and a line.
struct LibraryPlate: View {
    let title: String
    let images: [String]
    let figure: String
    let detail: String
    let action: () -> Void

    private static let art: CGFloat = 56

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: title).plateFont(.plateTitle).lineLimit(2).multilineTextAlignment(.leading)
                HStack(spacing: Spacing.xxs) {
                    ForEach(images, id: \.self) { ExerciseArt(imageName: $0).frame(maxWidth: .infinity) }
                }
                .frame(height: Self.art)
                Spacer(minLength: 0)
                Text(verbatim: figure).plateFont(.figureSmall)
                Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary).lineLimit(2).multilineTextAlignment(.leading)
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// The dashed place for one more.
struct NewPlate: View {
    let title: String
    var symbol: String = Symbol.add
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.s) {
                Image(systemName: symbol).plateFont(.title)
                Text(verbatim: title).plateFont(.detailStrong).multilineTextAlignment(.center)
            }
            .foregroundStyle(.inkSecondary)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity)
            .plateSurface(.missing)
        }
        .buttonStyle(.platePress)
    }
}

/// A heading between a library's groups.
struct LibraryHeading: View {
    let title: String
    var count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: title).plateFont(.title).accessibilityAddTraits(.isHeader)
            Spacer()
            if let count { Text(count, format: .number).plateFont(.detail).foregroundStyle(.inkSecondary) }
        }
        .padding(.top, Spacing.s)
    }
}

extension WorkoutTemplateModel {
    /// The drawings of its first three exercises that have one.
    var artNames: [String] { Self.artNames(of: exercises) }

    static func artNames(of exercises: [WorkoutTemplateExercise]) -> [String] {
        var names: [String] = []
        for exercise in exercises {
            guard let name = Constants.exerciseImageName(for: exercise.exercise), !names.contains(name) else { continue }
            names.append(name)
            if names.count == 3 { break }
        }
        return names
    }
}
