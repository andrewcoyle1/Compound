import { clock, timeAgo } from './format';

it('gives a time with no AM or PM', () => {
  expect(clock(new Date(2026, 11, 27, 6, 5))).toBe('6:05');
  expect(clock(new Date(2026, 11, 27, 17, 30))).toBe('5:30');
});

describe('timeAgo', () => {
  const now = new Date(2026, 11, 27, 9, 0);
  const text = (at: Date) => timeAgo(at, now);
  it('counts minutes, then hours, then calendar days', () => {
    expect(text(new Date(2026, 11, 27, 8, 55))).toBe('5 minutes ago');
    expect(text(new Date(2026, 11, 27, 6, 30))).toBe('2 hours ago');
    expect(text(new Date(2026, 11, 26, 8, 0))).toBe('yesterday');
    // Less than two whole days, but two midnights ago.
    expect(text(new Date(2026, 11, 25, 20, 0))).toBe('2 days ago');
  });
  it('goes on to weeks, months and years', () => {
    expect(text(new Date(2026, 11, 13, 9, 0))).toBe('2 weeks ago');
    expect(text(new Date(2026, 9, 1, 9, 0))).toBe('2 months ago');
    expect(text(new Date(2025, 11, 1, 9, 0))).toBe('last year');
  });
  it('takes a clock that is behind as now', () => expect(text(new Date(2026, 11, 27, 9, 5))).toBe(text(now)));
});
