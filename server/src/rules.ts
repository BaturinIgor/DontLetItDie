/** Game rules without storage or clock, so they can be read and tested on their own. */
export const MIN = 60_000, HOUR = 60 * MIN, DAY = 24 * HOUR;
/** One press a day. 20 h instead of 24 lets people keep a daily habit without the time creeping later. */
export const PRESS_EVERY = 20 * HOUR;
export const REVIVE_WINDOW = 10 * MIN;
export const HOLD = 3 * MIN;
export const DUTY_EVERY = 10 * MIN;
export const DUTY_REST = 3 * DAY;
export const REVIVE_PRODUCTS = [1, 2, 3, 4].map(i => `revive.${i}`);
export const NAME_PRODUCT = 'name.1';

/**
 * How long the creature survives without a press.
 * With N presses a day arriving at random, a gap longer than W happens about N·e^(-N·W/day) times a day.
 * We want that to be 0.2 (one death every five days or so), hence W = ln(5N)·day/N.
 */
export function windowFor(playersPerDay: number): number {
  const n = Math.max(20, playersPerDay);
  return Math.round(Math.min(6 * HOUR, Math.max(MIN, (Math.log(5 * n) * DAY) / n)));
}

export type Rank = 'overprotective' | 'responsible' | 'calm' | 'coldblood' | 'legend';
export function rankFor(fractionLeft: number): Rank {
  if (fractionLeft > 0.75) return 'overprotective';
  if (fractionLeft > 0.5) return 'responsible';
  if (fractionLeft > 0.2) return 'calm';
  if (fractionLeft > 0.07) return 'coldblood';
  return 'legend';
}

/** 0 newborn, 1 after a day, 2 after a week, 3 after a month, 4 after 100 days. */
export function stageFor(age: number): number {
  return [DAY, 7 * DAY, 30 * DAY, 100 * DAY].filter(x => age >= x).length;
}

export const NAMES = ['Kevin', 'Brenda', 'Gordon', 'Mr. Soup', 'Dumpling', 'Greg', 'Beans', 'Tiny Steve', 'Pudding', 'Doris', 'Gary', 'Lord Potato', 'Susan', 'Nugget', 'Barry', 'Pickle', 'Linda', 'Waffles', 'Todd', 'Turnip'];

/** First filter only. A person still approves every paid name before the world sees it. */
export function validName(raw: string): string | null {
  const s = raw.trim().replace(/\s+/g, ' ');
  return /^[\p{L}\p{M}][\p{L}\p{M} .'-]{1,11}$/u.test(s) ? s : null;
}
