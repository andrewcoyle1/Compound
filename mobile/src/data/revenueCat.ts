import RevenueCat, { type CustomerInfo, PURCHASES_ERROR_CODE, type PurchasesStoreProduct } from 'react-native-purchases';

import { type PurchaseFailure, PurchaseRefused, type Purchases, periodOf, subscriptionHolder } from './purchases';

const failures: Partial<Record<PURCHASES_ERROR_CODE, PurchaseFailure>> = {
  [PURCHASES_ERROR_CODE.PURCHASE_CANCELLED_ERROR]: 'cancelled',
  [PURCHASES_ERROR_CODE.PAYMENT_PENDING_ERROR]: 'pending',
  [PURCHASES_ERROR_CODE.PRODUCT_ALREADY_PURCHASED_ERROR]: 'owned',
};
const codeOf = (error: unknown) => (error as { code?: PURCHASES_ERROR_CODE }).code;

/** RevenueCat, started with the platform's public SDK key. Any active entitlement counts, whatever its name. */
export function revenueCatPurchases(apiKey: string, signedInAs: string | undefined): Purchases {
  const holder = subscriptionHolder({ isActive: false, isKnown: false });
  /** Whose store account it is. What the store says of an anonymous one says nothing of the user. */
  let uid = signedInAs;
  const products = new Map<string, PurchasesStoreProduct>();

  const heard = ({ entitlements }: CustomerInfo) => {
    const isActive = Object.keys(entitlements.active).length > 0;
    holder.set({ isActive, isKnown: uid !== undefined });
    return isActive;
  };
  RevenueCat.configure({ apiKey, appUserID: signedInAs });
  RevenueCat.addCustomerInfoUpdateListener(heard);

  return {
    hasStore: true,
    subscription: holder.subscription,
    watch: holder.watch,
    async logIn(user) {
      const { customerInfo } = await RevenueCat.logIn(user);
      uid = user;
      heard(customerInfo);
      // The user's id is all it is told. Null has it delete any address it holds.
      await RevenueCat.setEmail(null);
    },
    async logOut() {
      uid = undefined;
      holder.set({ isActive: false, isKnown: false });
      try {
        await RevenueCat.logOut();
      } catch (error) {
        // Nobody to log out.
        if (codeOf(error) !== PURCHASES_ERROR_CODE.LOG_OUT_ANONYMOUS_USER_ERROR) throw error;
      }
    },
    async plans(ids) {
      for (const product of await RevenueCat.getProducts([...ids])) products.set(product.identifier, product);
      return ids.flatMap((id) => {
        const product = products.get(id);
        return product ? { id, title: product.title, about: product.description, price: product.priceString, period: periodOf(product.subscriptionPeriod) } : [];
      });
    },
    async buy({ id }) {
      const product = products.get(id);
      if (!product) throw new PurchaseRefused('failed');
      try {
        return heard((await RevenueCat.purchaseStoreProduct(product)).customerInfo);
      } catch (error) {
        throw new PurchaseRefused(failures[codeOf(error) ?? PURCHASES_ERROR_CODE.UNKNOWN_ERROR] ?? 'failed', error);
      }
    },
    restore: async () => heard(await RevenueCat.restorePurchases()),
    sync: async () => heard((await RevenueCat.syncPurchasesForResult()).customerInfo),
  };
}
