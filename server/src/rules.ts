/** Game rules without storage or clock, so they can be read and tested on their own. */
export const MIN = 60_000, HOUR = 60 * MIN, DAY = 24 * HOUR;
/** One press a day. 20 h instead of 24 lets people keep a daily habit without the time creeping later. */
export const PRESS_EVERY = 20 * HOUR;
export const REVIVE_WINDOW = 10 * MIN;
export const HOLD = 3 * MIN;
/** What a paid revival buys at the least: an hour in which the creature cannot die, however short the window has become. */
export const REVIVE_GIFT = 60 * MIN;
export const DUTY_EVERY = 10 * MIN;
export const DUTY_REST = 3 * DAY;
export const REVIVE_PRODUCTS = [1, 2, 3, 4].map(i => `revive.${i}`);
/**
 * The first two revivals of a creature are bought by one person. From the third on nobody pays that much alone,
 * so the world collects: this many people each put in the cheapest life, and the last of them brings it back.
 * Every one who joins adds a minute to the time left, up to twice the usual window. Lives of a collection that
 * falls short go back to their owners.
 */
export function poolSize(revived: number): number { return revived < 2 ? 1 : revived === 2 ? 5 : 10; }
export const POOL_EXTRA = MIN;
export const NAME_PRODUCT = 'name.1';
export const OUTFIT_PRODUCT = 'outfit.1';
/** Bought by one person, worn for a day, seen by everyone. */
export const PAID_OUTFITS = ['tophat', 'cowboy', 'chef'];
/** Unlocked by everybody's presses of all time. */
export const FREE_OUTFITS: [number, string][] = [[100, 'bow'], [1_000, 'shades'], [10_000, 'pirate'], [100_000, 'astro'], [1_000_000, 'gold']];
/** Without a paid outfit the unlocked ones take turns, one a day. */
export function freeOutfit(total: number, now: number): string | null {
  const open = FREE_OUTFITS.filter(([n]) => total >= n);
  return open.length ? open[Math.floor(now / DAY) % open.length][1] : null;
}

/**
 * How long the creature survives without a press.
 * With N presses a day arriving at random, a gap longer than W happens about N·e^(-N·W/day) times a day.
 * We want that to be 0.2 (one death every five days or so), hence W = ln(5N)·day/N.
 *
 * People sleep, so presses do not arrive evenly, and the larger the crowd the more that matters: with the formula
 * above a crowd of fifty thousand loses the creature five times a day in its quiet hours, and with a floor of a
 * minute it never loses it at all. So once the quietest hour of the last day has enough presses to measure
 * (quietPerHour), the window is set for that hour instead: W = ln(5q)·hour/q. In server/growth.py this gives a death
 * every two or three days from a hundred players a day to half a million. Below five seconds a press cannot be fair.
 */
export const WINDOW_FLOOR = 5000, QUIET_ENOUGH = 10;
export function windowFor(playersPerDay: number, quietPerHour = 0): number {
  const n = Math.max(20, playersPerDay);
  const even = Math.min(6 * HOUR, (Math.log(5 * n) * DAY) / n);
  if (quietPerHour < QUIET_ENOUGH) return Math.round(Math.max(MIN, even));
  const quiet = (Math.log(5 * quietPerHour) * HOUR) / quietPerHour;
  return Math.round(Math.max(WINDOW_FLOOR, even > MIN ? Math.min(even, quiet) : quiet));
}

/**
 * The nursery: while fewer people than this press in a day, the creature is not reset to a short timer.
 * It is born with a day in hand, every press adds time on top of what is left, and it can bank up to a week.
 * Each press adds 36 hours shared between the day's players, so a handful of people who each press daily keep it alive.
 */
export const NURSERY_BIRTH = DAY, NURSERY_BANK = 7 * DAY;
export function nurseryAdd(playersPerDay: number): number {
  return Math.round(Math.min(36 * HOUR, Math.max(HOUR, (36 * HOUR) / Math.max(1, playersPerDay))));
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

/** What one press earns. The texts and rarities live in the app, the decision lives here. */
export function badgesFor(p: { left: number; frac: number; streak: number; stage: number; firstOfCreature: boolean; creatures: number; duty: boolean; localHour: number | null }): string[] {
  const out = ['first'];
  const add = (yes: boolean, key: string) => { if (yes) out.push(key); };
  add(p.streak >= 3, 'streak3'); add(p.streak >= 7, 'streak7'); add(p.streak >= 30, 'streak30'); add(p.streak >= 100, 'streak100');
  add(p.duty, 'duty'); add(p.creatures >= 3, 'three');
  add(p.stage >= 2, 'week'); add(p.stage >= 3, 'month'); add(p.stage >= 4, 'hundred');
  const rank = rankFor(p.frac);
  add(rank === 'coldblood' || rank === 'legend', 'coldblood'); add(rank === 'legend', 'legend'); add(p.left < 1000, 'second');
  add(p.frac > 0.99, 'needless'); add(Math.ceil(p.left / 1000) === 13, 'thirteen'); add(p.firstOfCreature, 'newborn');
  add(p.localHour !== null && p.localHour >= 2 && p.localHour < 5, 'night');
  return out;
}

/** Easter eggs that happen on the phone. The server takes the app's word for these. */
export const EGGS = ['poke', 'dizzy', 'upside', 'respect', 'sos'];
/** Presses from this many different countries in a row put a party hat on the creature, for everyone. */
export const PARTY_COUNTRIES = 7;
export function isParty(countries: (string | null)[]): boolean {
  const real = countries.filter(c => c && c !== 'XX' && c !== 'T1');
  return real.length === PARTY_COUNTRIES && new Set(real).size === PARTY_COUNTRIES;
}

export const LEAVES_PRODUCT = 'leaves.20', LEAVES_PACK = 20;
export const CANDLE_PRODUCT = 'candle.1';
/** One vote a day for the whole world, however many people play. */
export const POLL_LENGTH = DAY;
export type PollKind = 'outfit' | 'name' | 'danger';
export const POLL_KINDS: PollKind[] = ['outfit', 'name', 'danger'];
/** The question with the most leaves goes next. The one that was just asked has to wait a day. */
export function nextPoll(pool: Partial<Record<PollKind, number>>, last: PollKind | null): PollKind {
  const open = POLL_KINDS.filter(k => k !== last), start = last ? POLL_KINDS.indexOf(last) + 1 : 0;
  const order = POLL_KINDS.map((_, i) => POLL_KINDS[(start + i) % POLL_KINDS.length]).filter(k => open.includes(k));
  return order.reduce((a, b) => (pool[b] ?? 0) > (pool[a] ?? 0) ? b : a);
}
/** The first press after a secret moment of the day wins it. There is one a day for the whole world. */
export const GOLDEN_LEAVES = 10;
export const isReal = (country: string | null) => !!country && country !== 'XX' && country !== 'T1';
export function leavesFor(streak: number, duty: boolean, danger: boolean): number {
  return ((duty ? 3 : 0) + (streak >= 7 ? 2 : 1)) * (danger ? 2 : 1);
}
const some = <T>(from: T[], n: number): T[] => from.map(x => [Math.random(), x] as const).sort((a, b) => a[0] - b[0]).slice(0, n).map(x => x[1]);
export function optionsFor(kind: PollKind, total: number, current: string): string[] {
  if (kind === 'danger') return ['yes', 'no'];
  if (kind === 'name') return some(NAMES.filter(n => n !== current), 3);
  return some([...PAID_OUTFITS, ...FREE_OUTFITS.filter(([n]) => total >= n).map(o => o[1])], 3);
}

export const NAMES = ['Kevin', 'Brenda', 'Gordon', 'Mr. Soup', 'Dumpling', 'Greg', 'Beans', 'Tiny Steve', 'Pudding', 'Doris', 'Gary', 'Lord Potato', 'Susan', 'Nugget', 'Barry', 'Pickle', 'Linda', 'Waffles', 'Todd', 'Turnip'];

/** First filter only. A person still approves every paid name before the world sees it. */
export function validName(raw: string): string | null {
  const s = raw.trim().replace(/\s+/g, ' ');
  return /^[\p{L}\p{M}][\p{L}\p{M} .'-]{1,11}$/u.test(s) ? s : null;
}

const REGIONS = new Intl.DisplayNames(['en'], { type: 'region' });
const clock = (ms: number) => {
  const s = Math.max(0, Math.floor(ms / 1000)), h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60);
  return h >= 48 ? `${Math.floor(h / 24)} days` : h ? `${h} h ${m} min` : m ? `${m} min ${s % 60} s` : `${s} seconds`;
};

/** What a shared link says, from the state of the world at this moment. */
export function headline(w: { name: string; n: number; now: number; died: number | null; deadline: number; window: number; last: { country: string | null } | null }) {
  let where = '';
  try { if (w.last?.country && /^[A-Z]{2}$/.test(w.last.country) && w.last.country !== 'XX') where = REGIONS.of(w.last.country) ?? ''; } catch { /* an unknown code */ }
  if (w.died !== null) {
    const ago = w.now - w.died;
    return { pose: 'dead', title: `${w.name} #${w.n} died ${ago < 90_000 ? 'just now' : clock(ago) + ' ago'}.`, text: where ? `Last press: ${where}. Everyone else assumed someone would.` : 'Nobody pressed. Not one of us.' };
  }
  const left = w.deadline - w.now, f = left / Math.max(1, w.window);
  return { pose: f < 0.2 ? 'critical' : f < 0.5 ? 'low' : 'fine', title: `${w.name} has ${clock(left)} left.`, text: `One ${w.name} for the whole world. If nobody presses in time, he dies. ${where ? `Last press: ${where}.` : 'Nobody has pressed yet.'}` };
}


/** What calling a friend pays, and how many friends a day count. */
export const INVITE_LEAVES = 3, INVITES_A_DAY = 10;
