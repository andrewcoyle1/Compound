import ExpoModulesCore
import ExpoUI
import StoreKit
import SwiftUI

final class StorePlansProps: UIBaseViewProps {
  @Field var ids: [String] = []
  @Field var title: String = ""
  @Field var subtitle: String = ""
  var onStart = EventDispatcher()
  var onEnd = EventDispatcher()
}

/// The App Store's own subscription screen (`StoreKitPaywallView` at tag `swift-final`).
struct StorePlansView: ExpoSwiftUI.View {
  @ObservedObject var props: StorePlansProps

  var body: some View {
    // It asks for the plans once, so it waits for them.
    if !props.ids.isEmpty {
      SubscriptionStoreView(productIDs: props.ids) {
        VStack(spacing: 8) {
          Text(props.title).font(.largeTitle.bold())
          Text(props.subtitle).font(.subheadline)
        }
        .foregroundStyle(Color(uiColor: .systemBackground))
        .multilineTextAlignment(.center)
        .padding()
        .containerBackground(Color(uiColor: .label).gradient, for: .subscriptionStore)
      }
      // The sheet has its own way out, and restoring goes through RevenueCat.
      .storeButton(.hidden, for: .cancellation, .restorePurchases)
      .subscriptionStoreControlStyle(.prominentPicker)
      .onInAppPurchaseStart { product in
        props.onStart(["id": product.id])
      }
      .onInAppPurchaseCompletion { product, result in
        props.onEnd(ended(product, result))
      }
    }
  }

  /// A purchase isn't finished here: RevenueCat finishes it once its server knows.
  private func ended(_ product: Product, _ result: Result<Product.PurchaseResult, any Error>) -> [String: Any] {
    switch result {
    case .success(.success(.verified)):
      ["id": product.id, "ending": "bought"]
    case .success(.success(.unverified(_, let error))):
      ["id": product.id, "ending": "failed", "reason": error.localizedDescription]
    case .success(.pending):
      ["id": product.id, "ending": "pending"]
    case .success(.userCancelled):
      ["id": product.id, "ending": "cancelled"]
    case .success:
      ["id": product.id, "ending": "failed", "reason": "Unknown result"]
    case .failure(let error):
      ["id": product.id, "ending": "failed", "reason": error.localizedDescription]
    }
  }
}
