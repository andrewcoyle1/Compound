//
//  TrayTiles.swift
//  Compound
//
//  What there is to pick with one tap in the meal logger: whole meals eaten before, and foods.
//

import SwiftUI

enum TrayMetrics {
    static let mealWidth: CGFloat = 264
    static let mark: CGFloat = 32
    static let photo: CGFloat = 200
    /// Between one food of a usual meal going on and the next.
    static let deal = 0.09
}

/// A whole meal eaten before, put on the plate with one tap.
struct UsualMealPlate: View {
    let meal: Tray.UsualMeal
    let isOn: Bool
    var showsCalories = true
    var showsMacros = true
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let names = Tray.Names(meal.items)
        let total = meal.items.reduce(NutrientMap()) { $0 + $1.nutrients }
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(alignment: .top, spacing: Spacing.s) {
                    Text(verbatim: names.title)
                        .plateFont(.plateTitle)
                        .plateLines(2)
                        .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                    Spacer(minLength: 0)
                    mark
                }
                Spacer(minLength: 0)
                if showsCalories {
                    Figure((total[.calories] ?? 0).formatted(.number.precision(.fractionLength(0))), unit: "kcal", font: .figure)
                }
                if showsMacros {
                    let shares = MealDay.energyShares(
                        protein: total[.protein] ?? 0,
                        carbs: total[.carbs] ?? 0,
                        fat: total[.fatTotal] ?? 0
                    )
                    if shares.count == 3 { EnergyBar(shares: shares) }
                }
                Text(verbatim: (names.rest + [String(localized: "\(meal.times) times")]).joined(separator: " · "))
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .plateLines(1)
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(width: TrayMetrics.mealWidth, alignment: .topLeading)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(isRinged: isOn)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    /// A plus that turns into a check.
    private var mark: some View {
        Image(systemName: isOn ? Symbol.selected : Symbol.add)
            .plateFont(.detailStrong)
            .contentTransition(.symbolEffect(.replace))
            .foregroundStyle(isOn ? Color.onAccent : .inkPrimary)
            // Its circle keeps its size, so it does too.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(width: TrayMetrics.mark, height: TrayMetrics.mark)
            .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.quietFill), in: .circle)
            .reducedMotionAnimation(.plate, value: isOn)
            .accessibilityHidden(true)
    }
}

/// A food to put on the plate. While it is on, it is outlined and its amount is changed right there.
struct FoodTile: View {
    /// As it is on the plate, or would be.
    let item: MealItemModel
    let isOn: Bool
    /// How long it waits to be outlined, when it is one of a meal's.
    var delay: Double = 0
    var showsCalories = true
    var showsAmount = true
    var showsPicture = true
    /// The drawing picked for it, when it isn't to be found by its name.
    var picture: FoodPicture?
    /// A recipe's picture, or `nil` for a food.
    var recipe: RecipePicture?
    let onToggle: () -> Void
    let onNudge: (_ isUp: Bool) -> Void
    /// With where its amount is on the screen, for the foot to raise it from.
    let onEdit: (CGPoint) -> Void

    @State private var amountCenter = CGPoint.zero

    private var calories: String { Format.kcal(item.calories ?? 0) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Radius.xl, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onToggle) { label }
                .buttonStyle(.platePress)
                .accessibilityLabel(Text(verbatim: item.displayName))
                .accessibilityValue(Text(verbatim: [item.formattedAmount, showsCalories ? calories : nil].compactMap { $0 }.joined(separator: ", ")))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            if isOn { amount.transition(.opacity) }
        }
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface()
        .overlay {
            shape
                .strokeBorder(.tint, lineWidth: PlateMetrics.ring)
                .opacity(isOn ? 1 : 0)
                .allowsHitTesting(false)
        }
        .reducedMotionAnimation(.plate.delay(delay), value: isOn)
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack(alignment: .top, spacing: Spacing.xs) {
                Text(verbatim: item.displayName).plateFont(.detailStrong).plateLines(isOn ? 1 : 2)
                Spacer(minLength: 0)
                if !isOn {
                    Image(systemName: Symbol.add).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                }
            }
            if !isOn {
                Spacer(minLength: 0)
                if showsPicture { FoodArt(name: item.displayName, picked: picture, recipe: recipe) }
                Spacer(minLength: 0)
                if showsAmount {
                    Text(verbatim: item.formattedAmount).plateFont(.note).foregroundStyle(.inkSecondary)
                }
            }
            if showsCalories {
                Text(verbatim: calories)
                    .plateFont(.note)
                    .monospacedDigit()
                    .foregroundStyle(.inkSecondary)
                    .contentTransition(.numericText())
                    .reducedMotionAnimation(.plate, value: calories)
            }
        }
        .multilineTextAlignment(.leading)
        .plateLines(1)
        .padding([.horizontal, .top], PlateMetrics.padding)
        .padding(.bottom, isOn ? 0 : PlateMetrics.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(.rect)
    }

    private var amount: some View {
        HStack(spacing: 0) {
            nudge(Symbol.decrease, label: Text("Less \(item.displayName)")) { onNudge(false) }
            Button { onEdit(amountCenter) } label: {
                Text(verbatim: item.formattedAmount)
                    .plateFont(.figureMini)
                    .contentTransition(.numericText())
                    .reducedMotionAnimation(.plate, value: item.formattedAmount)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .onGeometryChange(for: CGPoint.self) { proxy in
                        let frame = proxy.frame(in: .global)
                        return CGPoint(x: frame.midX, y: frame.midY)
                    } action: { amountCenter = $0 }
                    .frame(maxWidth: .infinity, minHeight: PlateMetrics.target)
                    .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .accessibilityLabel(Text("Change the amount of \(item.displayName)"))
            .accessibilityValue(Text(verbatim: item.formattedAmount))
            nudge(Symbol.add, label: Text("More \(item.displayName)")) { onNudge(true) }
        }
        .padding([.horizontal, .bottom], Spacing.xs)
    }

    private func nudge(_ symbol: String, label: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .plateFont(.detailStrong)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: PlateMetrics.stepCircle, height: PlateMetrics.stepCircle)
                .background(.quietFill, in: .circle)
                .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .accessibilityLabel(label)
    }
}

// MARK: - The amount's way up

extension View {
    /// Comes up from a point on the screen to its own place, as a tile's amount does to the foot.
    func rises(from point: CGPoint?) -> some View {
        modifier(RisingModifier(start: point))
    }
}

private struct RisingModifier: ViewModifier {
    let start: CGPoint?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offset: CGSize?

    func body(content: Content) -> some View {
        content
            .offset(offset ?? .zero)
            // Until it is known where it starts it isn't shown, so it never jumps.
            .opacity(offset == nil && start != nil && !reduceMotion ? 0.01 : 1)
            .onGeometryChange(for: CGPoint.self) { proxy in
                let frame = proxy.frame(in: .global)
                return CGPoint(x: frame.midX, y: frame.midY)
            } action: { center in
                guard offset == nil, let start, !reduceMotion else { return }
                offset = CGSize(width: start.x - center.x, height: start.y - center.y)
            }
            // Once it is drawn where it starts: both in one update would leave nothing to move from.
            .onChange(of: offset) { before, _ in
                guard before == nil else { return }
                withReducedMotionAnimation(.plate) { offset = .zero }
            }
    }
}

#Preview {
    ScrollView {
        PlateGrid {
            FoodTile(item: .mock, isOn: false, onToggle: { }, onNudge: { _ in }, onEdit: { _ in })
            FoodTile(item: .mock, isOn: true, onToggle: { }, onNudge: { _ in }, onEdit: { _ in })
        }
        UsualMealPlate(meal: Tray.UsualMeal(id: "meal", items: MealItemModel.mocks, times: 3), isOn: false) { }
            .fixedSize(horizontal: false, vertical: true)
    }
    .padding(PlateMetrics.gap)
    .background(.canvas)
}
