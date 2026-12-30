import SwiftUI

/// The chips that narrow a list of exercises: what gym, what kind, what equipment.
struct ExerciseFilterBar: View {
    @Bindable var presenter: ExerciseListBuilderPresenter

    /// Each chip is a `Menu` of inline toggles rather than a pushed picker screen: nine chips would
    /// otherwise mean nine screens, and a filter you set and unset repeatedly wants to stay put
    /// while you do it. A chip tints and counts itself when its dimension is narrowing the list.
    var body: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: Spacing.s) {
                HStack {
                    resetChip

                    gymChip

                    multiSelectChip(
                        "Type",
                        systemImage: "signpost.right",
                        options: ExerciseType.allCases,
                        name: \.name,
                        selection: $presenter.filters.types
                    )

                    multiSelectChip(
                        "Laterality",
                        systemImage: "arrowshape.left.arrowshape.right",
                        options: Laterality.allCases,
                        name: \.name,
                        selection: $presenter.filters.lateralities
                    )

                    multiSelectChip(
                        "Resistance",
                        systemImage: Symbol.equipment,
                        options: EquipmentKind.allCases,
                        name: \.sectionTitle,
                        selection: $presenter.filters.resistanceKinds
                    )

                    multiSelectChip(
                        "Support",
                        systemImage: "chair",
                        options: EquipmentKind.allCases,
                        name: \.sectionTitle,
                        selection: $presenter.filters.supportKinds
                    )

                    ratingChip(
                        "Range of Motion",
                        systemImage: "arrow.up.and.down",
                        minimum: $presenter.filters.minimumRangeOfMotion
                    )

                    ratingChip(
                        "Stability",
                        systemImage: "camera.metering.center.weighted.average",
                        minimum: $presenter.filters.minimumStability
                    )

                    libraryChip
                        .padding(.trailing)
                }
            }
        }
        .scrollIndicators(.hidden)
        // The reset chip used to carry the leading inset, and it is hidden until a filter is active.
        .contentMargins(.horizontal, Spacing.l, for: .scrollContent)
    }

    /// Only offered when something is actually filtered — a reset that resets nothing reads as a
    /// broken button.
    @ViewBuilder
    private var resetChip: some View {
        if presenter.filters.isActive {
            Image(systemName: "arrow.counterclockwise")
                .frame(minWidth: ControlSize.row, minHeight: ControlSize.row)
                .glassEffect(.regular.interactive())
                .anyButton {
                    presenter.onResetFiltersPressed()
                }
                .accessibilityLabel("Clear filters")
        }
    }

    private var gymChip: some View {
        Menu {
            Picker("Gym", selection: $presenter.filters.gymProfileId) {
                Text("Any Equipment").tag(nil as String?)
                ForEach(presenter.gymProfiles) { profile in
                    Text(profile.name).tag(profile.id as String?)
                }
            }
        } label: {
            chipLabel(
                presenter.gymFilterLabel,
                systemImage: Symbol.gym,
                isActive: presenter.filters.gymProfileId != nil
            )
        }
        .onChange(of: presenter.filters.gymProfileId) { _, _ in
            presenter.onFilterChanged("gym")
        }
    }

    private var libraryChip: some View {
        Menu {
            Picker("Library", selection: $presenter.filters.library) {
                ForEach(ExerciseFilters.LibraryScope.allCases) { scope in
                    Text(scope.name).tag(scope)
                }
            }
        } label: {
            chipLabel(
                presenter.filters.library == .all ? "Library" : presenter.filters.library.name,
                systemImage: Symbol.library,
                isActive: presenter.filters.library != .all
            )
        }
        .onChange(of: presenter.filters.library) { _, _ in
            presenter.onFilterChanged("library")
        }
    }

    /// A chip over any `Hashable & Identifiable` option set, so Type, Laterality, Resistance and
    /// Support are one implementation instead of four near-copies.
    private func multiSelectChip<Option: Hashable & Identifiable>(
        _ title: String,
        systemImage: String,
        options: [Option],
        name: KeyPath<Option, String>,
        selection: Binding<Set<Option>>
    ) -> some View {
        // Toggles, and the menu stays open between picks: several can be chosen in one visit.
        Menu {
            ForEach(options) { option in
                Toggle(option[keyPath: name], isOn: Binding(
                    get: { selection.wrappedValue.contains(option) },
                    set: { isOn in
                        if isOn {
                            selection.wrappedValue.insert(option)
                        } else {
                            selection.wrappedValue.remove(option)
                        }
                        presenter.onFilterChanged(title)
                    }
                ))
            }
        } label: {
            chipLabel(
                title,
                systemImage: systemImage,
                isActive: !selection.wrappedValue.isEmpty,
                count: selection.wrappedValue.count
            )
        }
        .menuActionDismissBehavior(.disabled)
    }

    /// Range of motion and stability are 0...5 ratings, so the chip offers a floor rather than an
    /// exact value.
    private func ratingChip(
        _ title: String,
        systemImage: String,
        minimum: Binding<Int?>
    ) -> some View {
        Menu {
            Picker(title, selection: minimum) {
                Text("Any").tag(nil as Int?)
                ForEach(1...5, id: \.self) { rating in
                    Text("\(rating)+").tag(rating as Int?)
                }
            }
        } label: {
            chipLabel(
                minimum.wrappedValue.map { "\(title) \($0)+" } ?? title,
                systemImage: systemImage,
                isActive: minimum.wrappedValue != nil
            )
        }
        .onChange(of: minimum.wrappedValue) { _, _ in
            presenter.onFilterChanged(title)
        }
    }

    private func chipLabel(
        _ title: String,
        systemImage: String,
        isActive: Bool,
        count: Int = 0
    ) -> some View {
        BarChip(title: title, systemImage: systemImage, isActive: isActive, count: count)
    }
}
