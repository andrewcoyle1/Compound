import { needsSubscription } from './premium';

const user = { isPremium: false, isActive: false, hasJustSignedIn: false };

it('holds someone without a subscription while setting up, or just signed in', () => {
  expect(needsSubscription(user, true)).toBe(true);
  expect(needsSubscription({ ...user, hasJustSignedIn: true }, false)).toBe(true);
});

it('leaves everyone else be', () => {
  expect(needsSubscription(user, false)).toBe(false);
  expect(needsSubscription({ ...user, isPremium: true, hasJustSignedIn: true }, true)).toBe(false);
});
