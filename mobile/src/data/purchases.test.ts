import { isPremium, memoryPurchases, periodOf, planIds } from './purchases';

it('takes the user for a subscriber until the store has answered', () => {
  expect(isPremium({ isActive: false, isKnown: false })).toBe(true);
  expect(isPremium({ isActive: false, isKnown: true })).toBe(false);
  expect(isPremium({ isActive: true, isKnown: true })).toBe(true);
});

it('reads the unit of a period', () => {
  expect(['P1Y', 'P3M', 'P1W', 'P1D', '', null].map(periodOf)).toEqual(['year', 'month', 'week', 'day', undefined, undefined]);
});

it('sells the development products everywhere but production', () => {
  expect(planIds(false)).toEqual(['com.andrewcoyle.compound.dev.yearly', 'com.andrewcoyle.compound.dev.monthly']);
  expect(planIds(true)).toEqual(['com.andrewcoyle.compound.yearly', 'com.andrewcoyle.compound.monthly']);
});

it('tells its listeners of a purchase, and forgets it on signing out', async () => {
  const purchases = memoryPurchases({ isActive: false });
  const heard = jest.fn();
  const stop = purchases.watch(heard);
  await purchases.logIn('me');
  const [plan] = await purchases.plans(planIds(false));
  expect(await purchases.restore()).toBe(false);
  expect(await purchases.buy(plan!)).toBe(true);
  await purchases.logOut();
  expect(heard.mock.calls).toEqual([[{ isActive: false, isKnown: true }], [{ isActive: true, isKnown: true }], [{ isActive: false, isKnown: false }]]);
  stop();
  await purchases.logIn('me');
  expect(heard).toHaveBeenCalledTimes(3);
});
