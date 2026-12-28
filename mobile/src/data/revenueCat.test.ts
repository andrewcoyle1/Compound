import RevenueCat from 'react-native-purchases';

import type { Plan } from './purchases';
import { revenueCatPurchases } from './revenueCat';

jest.mock('react-native-purchases', () => ({
  __esModule: true,
  default: {
    configure: jest.fn(), addCustomerInfoUpdateListener: jest.fn(), logIn: jest.fn(), logOut: jest.fn(), setEmail: jest.fn(), getProducts: jest.fn(), purchaseStoreProduct: jest.fn(), restorePurchases: jest.fn(), syncPurchasesForResult: jest.fn(),
  },
  PURCHASES_ERROR_CODE: { UNKNOWN_ERROR: '0', PURCHASE_CANCELLED_ERROR: '1', PRODUCT_ALREADY_PURCHASED_ERROR: '6', PAYMENT_PENDING_ERROR: '20', LOG_OUT_ANONYMOUS_USER_ERROR: '22' },
}));
const store = RevenueCat as jest.Mocked<typeof RevenueCat>;
const customer = (isActive: boolean) => ({ entitlements: { active: isActive ? { pro: {} } : {} } }) as never;
const product = { identifier: 'monthly', title: 'Pro Monthly', description: 'All of it', priceString: '£4.99', subscriptionPeriod: 'P1M' };
const plan: Plan = { id: 'monthly', title: 'Pro Monthly', about: 'All of it', price: '£4.99', period: 'month' };

beforeEach(() => {
  jest.resetAllMocks();
  store.getProducts.mockResolvedValue([product] as never);
});

it('knows nothing of the user while the store account is anonymous', async () => {
  const purchases = revenueCatPurchases('key', undefined);
  const listener = store.addCustomerInfoUpdateListener.mock.calls[0]![0];
  listener(customer(false));
  expect(purchases.subscription()).toEqual({ isActive: false, isKnown: false });
  store.logIn.mockResolvedValue({ customerInfo: customer(true), created: false });
  await purchases.logIn('me', 'me@example.com');
  expect(purchases.subscription()).toEqual({ isActive: true, isKnown: true });
  expect(store.setEmail).toHaveBeenCalledWith('me@example.com');
});

it('forgets the user before asking to sign out, and lets an anonymous account be', async () => {
  const purchases = revenueCatPurchases('key', 'me');
  store.addCustomerInfoUpdateListener.mock.calls[0]![0](customer(true));
  store.logOut.mockRejectedValue({ code: '22' });
  const leaving = purchases.logOut();
  expect(purchases.subscription()).toEqual({ isActive: false, isKnown: false });
  await leaving;
});

it('offers the plans the store has, in the order asked', async () => {
  expect(await revenueCatPurchases('key', 'me').plans(['yearly', 'monthly'])).toEqual([plan]);
});

it.each([
  ['1', 'cancelled'],
  ['20', 'pending'],
  ['6', 'owned'],
  ['2', 'failed'],
])('takes error %s for %s', async (code, failure) => {
  const purchases = revenueCatPurchases('key', 'me');
  await purchases.plans(['monthly']);
  store.purchaseStoreProduct.mockRejectedValue({ code });
  await expect(purchases.buy(plan)).rejects.toMatchObject({ failure });
});

it('says whether buying or restoring gave a subscription', async () => {
  const purchases = revenueCatPurchases('key', 'me');
  await expect(purchases.buy(plan)).rejects.toMatchObject({ failure: 'failed' });
  await purchases.plans(['monthly']);
  store.purchaseStoreProduct.mockResolvedValue({ customerInfo: customer(true) } as never);
  store.restorePurchases.mockResolvedValue(customer(false));
  expect(await purchases.buy(plan)).toBe(true);
  expect(await purchases.restore()).toBe(false);
  store.syncPurchasesForResult.mockResolvedValue({ customerInfo: customer(true) });
  expect(await purchases.sync()).toBe(true);
  expect(purchases.subscription()).toEqual({ isActive: true, isKnown: true });
});
