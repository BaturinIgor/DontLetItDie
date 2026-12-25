import { DurableObject } from 'cloudflare:workers';
import { sendPush, verifyTransaction, type PushEnv } from './apple';
import { badgesFor, DAY, DUTY_EVERY, DUTY_REST, EGGS, FREE_OUTFITS, freeOutfit, GOLDEN_LEAVES, HOLD, HOUR, REVIVE_GIFT, poolSize, POOL_EXTRA, isParty, isReal, LEAVES_PACK, LEAVES_PRODUCT, CANDLE_PRODUCT, leavesFor, MIN, NAME_PRODUCT, NAMES, nextPoll, optionsFor, OUTFIT_PRODUCT, PAID_OUTFITS, PARTY_COUNTRIES, POLL_KINDS, POLL_LENGTH, type PollKind, PRESS_EVERY, REVIVE_PRODUCTS, REVIVE_WINDOW, NURSERY_BANK, NURSERY_BIRTH, nurseryAdd, rankFor, stageFor, validName, windowFor, INVITE_LEAVES, INVITES_A_DAY } from './rules';

export interface Env extends PushEnv {
  WORLD: DurableObjectNamespace<World>;
  ADMIN_KEY?: string; TEST_CLOCK?: string; ROOT_SHA256?: string; NURSERY?: string; PANIC?: string;
  JOIN_LIMIT?: { limit(o: { key: string }): Promise<{ success: boolean }> };
  ASSETS?: { fetch(r: Request): Promise<Response> };
}
type Creature = { n: number; name: string; born: number; died: number | null; saves: number; revived: number; last_country: string | null; last_at: number | null; last_left: number | null; win: number; deadline: number; revive_until: number | null; hold_by: string | null; hold_until: number | null };
type User = { id: string; country: string; last_press: number; saves: number; best: number | null; credits: number; push: string | null; sandbox: number; tz: number; duty_until: number; duty_press: number; last_duty: number; streak: number };
type Poll = { id: number; kind: PollKind; options: string; since: number; until: number; result: string | null };
type Result = { status: number; body: unknown };
const ok = (body: unknown): Result => ({ status: 200, body });
const no = (status: number, error: string): Result => ({ status, body: { error } });

/** The one and only world. Every rule that must not race lives here, on a single thread. */
export class World extends DurableObject<Env> {
  private sql = this.ctx.storage.sql;
  private shift = 0;
  /** The world of sandbox purchases. The real one refuses them. */
  private test = false;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS creature(n INTEGER PRIMARY KEY, name TEXT, born INTEGER, died INTEGER, saves INTEGER DEFAULT 0, revived INTEGER DEFAULT 0,
        last_country TEXT, last_at INTEGER, last_left INTEGER, win INTEGER, deadline INTEGER, revive_until INTEGER, hold_by TEXT, hold_until INTEGER);
      CREATE TABLE IF NOT EXISTS user(id TEXT PRIMARY KEY, hash TEXT, country TEXT, last_press INTEGER DEFAULT 0, saves INTEGER DEFAULT 0, best REAL, credits INTEGER DEFAULT 0,
        push TEXT, sandbox INTEGER DEFAULT 0, tz INTEGER DEFAULT 0, duty_until INTEGER DEFAULT 0, duty_press INTEGER DEFAULT 0, last_duty INTEGER DEFAULT 0, streak INTEGER DEFAULT 0);
      CREATE INDEX IF NOT EXISTS user_press ON user(last_press);
      CREATE INDEX IF NOT EXISTS user_duty ON user(last_duty) WHERE push IS NOT NULL;
      CREATE TABLE IF NOT EXISTS press(id INTEGER PRIMARY KEY, n INTEGER, user TEXT, at INTEGER, left INTEGER, frac REAL, country TEXT, kind TEXT);
      CREATE INDEX IF NOT EXISTS press_n ON press(n, user);
      CREATE INDEX IF NOT EXISTS press_at ON press(at);
      CREATE INDEX IF NOT EXISTS press_user ON press(user, n);
      CREATE TABLE IF NOT EXISTS badge(user TEXT, key TEXT, at INTEGER, PRIMARY KEY(user, key)) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS badge_count(key TEXT PRIMARY KEY, c INTEGER) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS held(n INTEGER, user TEXT, died INTEGER, PRIMARY KEY(n, user, died));
      CREATE TABLE IF NOT EXISTS tx(id TEXT PRIMARY KEY, user TEXT, product TEXT, at INTEGER);
      CREATE TABLE IF NOT EXISTS invite(friend TEXT PRIMARY KEY, user TEXT, at INTEGER) WITHOUT ROWID;
      CREATE INDEX IF NOT EXISTS invite_user ON invite(user, at);
      CREATE TABLE IF NOT EXISTS ref(code TEXT PRIMARY KEY, user TEXT) WITHOUT ROWID;
      CREATE INDEX IF NOT EXISTS ref_user ON ref(user);
      CREATE TABLE IF NOT EXISTS life(id INTEGER PRIMARY KEY, user TEXT, tier INTEGER, full INTEGER);
      CREATE TABLE IF NOT EXISTS owed(id INTEGER PRIMARY KEY, user TEXT, product TEXT);
      CREATE TABLE IF NOT EXISTS name(id INTEGER PRIMARY KEY, user TEXT, name TEXT, status TEXT, at INTEGER);
      CREATE TABLE IF NOT EXISTS wear(id INTEGER PRIMARY KEY, user TEXT, country TEXT, key TEXT, since INTEGER, until INTEGER);
      CREATE INDEX IF NOT EXISTS wear_until ON wear(until);
      CREATE TABLE IF NOT EXISTS leaf(user TEXT PRIMARY KEY, n INTEGER) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS poll(id INTEGER PRIMARY KEY, kind TEXT, options TEXT, country TEXT, since INTEGER, until INTEGER, result TEXT);
      CREATE TABLE IF NOT EXISTS vote(poll INTEGER, user TEXT, choice TEXT, PRIMARY KEY(poll, user)) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS poll_count(poll INTEGER, choice TEXT, c INTEGER, PRIMARY KEY(poll, choice)) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS choice(k TEXT PRIMARY KEY, v TEXT, until INTEGER) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS pool(kind TEXT PRIMARY KEY, n INTEGER) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS card(user TEXT, n INTEGER, no INTEGER, saves INTEGER, golden INTEGER DEFAULT 0, PRIMARY KEY(user, n)) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS edition(n INTEGER PRIMARY KEY, c INTEGER, first TEXT, last TEXT, top TEXT);
      CREATE TABLE IF NOT EXISTS tally(n INTEGER, country TEXT, c INTEGER, PRIMARY KEY(n, country)) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS chip(n INTEGER, user TEXT, PRIMARY KEY(n, user)) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS flower(n INTEGER, user TEXT, day INTEGER, PRIMARY KEY(n, user, day)) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS bloom(n INTEGER PRIMARY KEY, c INTEGER);
      CREATE TABLE IF NOT EXISTS candle(n INTEGER PRIMARY KEY, c INTEGER, country TEXT);
      CREATE TABLE IF NOT EXISTS panic(day INTEGER PRIMARY KEY, at INTEGER, done INTEGER DEFAULT 0);
      CREATE TABLE IF NOT EXISTS golden(day INTEGER PRIMARY KEY, at INTEGER, user TEXT, country TEXT, found INTEGER);
      CREATE TABLE IF NOT EXISTS outbox(id INTEGER PRIMARY KEY, user TEXT, kind TEXT, args TEXT, expires INTEGER);
      CREATE TABLE IF NOT EXISTS meta(k TEXT PRIMARY KEY, v INTEGER);`);
    this.shift = this.one<{ v: number }>(`SELECT v FROM meta WHERE k='shift'`)?.v ?? 0;
  }

  private one<T>(q: string, ...a: SqlStorageValue[]): T | undefined { return this.sql.exec(q, ...a).toArray()[0] as T | undefined; }
  private all<T>(q: string, ...a: SqlStorageValue[]): T[] { return this.sql.exec(q, ...a).toArray() as T[]; }
  private now() { return Date.now() + this.shift; }
  private current() { return this.one<Creature>(`SELECT * FROM creature ORDER BY n DESC LIMIT 1`)!; }
  /** Counting reads one row per player, so the answer is kept for a minute. */
  private counted = { at: -Infinity, c: 0 };
  private players(now: number) {
    if (Math.abs(now - this.counted.at) > MIN) this.counted = { at: now, c: this.one<{ c: number }>(`SELECT COUNT(*) c FROM user WHERE last_press > ?`, now - DAY)!.c };
    return this.counted.c;
  }

  /** Presses in the quietest hour of the last day: what the window is set by once the crowd is large (see rules). Kept for half an hour. */
  private hushed = { at: -Infinity, c: 0 };
  private quiet(now: number) {
    if (this.players(now) < 500) return 0;
    if (Math.abs(now - this.hushed.at) > 30 * MIN) {
      const r = this.one<{ c: number; hours: number }>(`SELECT MIN(c) c, COUNT(*) hours FROM (SELECT COUNT(*) c FROM press WHERE at > ? AND at < ? GROUP BY CAST((at - ?) / ? AS INTEGER))`, now - DAY, now, now - DAY, HOUR)!;
      this.hushed = { at: now, c: r.hours >= 24 ? r.c : 0 };
    }
    return this.hushed.c;
  }
  /** Whether so few people play that the creature is in the nursery (see rules). Off unless NURSERY is set. */
  private nursery(now: number) { const n = Number(this.env.NURSERY ?? 0); return n > 0 && this.players(now) < n; }

  private hatch(at: number) {
    const last = this.one<{ n: number; name: string }>(`SELECT n, name FROM creature ORDER BY n DESC LIMIT 1`);
    const paid = this.one<{ id: number; name: string; user: string | null }>(`SELECT * FROM name WHERE status='approved' ORDER BY user IS NULL, id LIMIT 1`);
    let name = paid?.name;
    if (paid) this.sql.exec(`UPDATE name SET status='used' WHERE id=?`, paid.id);
    if (!name) name = last ? NAMES.filter(x => x !== last.name)[Math.floor(Math.random() * (NAMES.length - 1))] : NAMES[0];
    if (paid?.user) this.queue(paid.user, 'named', [name], at + DAY);
    const win = this.nursery(at) ? NURSERY_BIRTH : windowFor(this.players(at), this.quiet(at));
    this.sql.exec(`INSERT INTO creature(n, name, born, win, deadline) VALUES(?,?,?,?,?)`, (last?.n ?? 0) + 1, name, at, win, at + win);
  }

  private leaves(user: string, add = 0): number {
    if (add) this.sql.exec(`INSERT INTO leaf VALUES(?,?) ON CONFLICT(user) DO UPDATE SET n=n+excluded.n`, user, add);
    return this.one<{ n: number }>(`SELECT n FROM leaf WHERE user=?`, user)?.n ?? 0;
  }
  private poll() { return this.one<Poll>(`SELECT * FROM poll ORDER BY id DESC LIMIT 1`); }
  private counts(p: Poll): Record<string, number> {
    const c = Object.fromEntries(this.all<{ choice: string; c: number }>(`SELECT choice, c FROM poll_count WHERE poll=?`, p.id).map(x => [x.choice, x.c]));
    return Object.fromEntries((JSON.parse(p.options) as string[]).map(o => [o, c[o] ?? 0]));
  }
  private total() { return this.one<{ v: number }>(`SELECT v FROM meta WHERE k='total'`)?.v ?? 0; }
  private danger(now: number) { return !!this.one(`SELECT 1 FROM choice WHERE k='danger' AND until > ?`, now); }
  private pool() { return Object.fromEntries(this.all<{ kind: PollKind; n: number }>(`SELECT * FROM pool`).map(p => [p.kind, p.n])) as Partial<Record<PollKind, number>>; }
  private startPoll(last: PollKind | null, at: number) {
    const kind = nextPoll(this.pool(), last);
    this.sql.exec(`DELETE FROM pool WHERE kind=?`, kind);
    this.sql.exec(`INSERT INTO poll(kind, options, since, until) VALUES(?,?,?,?)`, kind, JSON.stringify(optionsFor(kind, this.total(), this.current().name)), at, at + POLL_LENGTH);
  }
  /** Ends a finished vote, lets its result happen and asks the next question. */
  private settlePolls(now: number) {
    const p = this.poll();
    if (p && p.result === null && p.until <= now) {
      const counts = this.counts(p), best = Math.max(...Object.values(counts));
      const winner = best > 0 ? Object.keys(counts).find(o => counts[o] === best)! : 'none';
      this.sql.exec(`UPDATE poll SET result=? WHERE id=?`, winner, p.id);
      const set = (until: number) => this.sql.exec(`INSERT OR REPLACE INTO choice VALUES(?,?,?)`, p.kind, winner, until);
      if (p.kind === 'outfit' && winner !== 'none') set(p.until + DAY);
      if (p.kind === 'danger' && winner === 'yes') set(p.until + HOUR);
      if (p.kind === 'name' && winner !== 'none') this.sql.exec(`INSERT INTO name(user, name, status, at) VALUES(NULL,?,'approved',?)`, winner, p.until);
    }
    if (!p) { if (this.total() >= 10) this.startPoll(null, now); } else if (now >= p.until) this.startPoll(p.kind, now);
  }

  /** Today's golden moment. The time is drawn when the day begins and never leaves the server. */
  private golden(now: number) {
    const day = Math.floor(now / DAY);
    const g = () => this.one<{ day: number; at: number; country: string | null; found: number | null }>(`SELECT * FROM golden WHERE day=?`, day);
    if (!g()) this.sql.exec(`INSERT INTO golden(day, at) VALUES(?,?)`, day, now + Math.floor(Math.random() * ((day + 1) * DAY - now)));
    return g()!;
  }
  /**
   * The minute of danger: once a day, at a moment nobody knows, the battery fails and a minute is left, however much
   * was saved up. Without it a creature of a small crowd lives for days and nothing ever happens. Off unless PANIC is set: it is the number of players a day from which it happens.
   * The moment is drawn between 15:00 and 21:00 UTC, when most of the world is awake.
   */
  private panic(now: number) {
    if (!this.env.PANIC) return null;
    const day = Math.floor(now / DAY);
    const p = () => this.one<{ day: number; at: number; done: number }>(`SELECT * FROM panic WHERE day=?`, day);
    if (!p()) {
      const at = day * DAY + 15 * HOUR + Math.floor(Math.random() * 6 * HOUR);
      this.sql.exec(`INSERT INTO panic(day, at, done) VALUES(?,?,?)`, day, at, at <= now ? 1 : 0); // a day that is joined late has none
    }
    return p()!;
  }
  /** Whether the minute of danger is running: it began, and nobody has pressed since. */
  private panicking(c: Creature, now: number) {
    const p = this.panic(now);
    return !!p && p.done === 1 && c.died === null && now < p.at + MIN + 5000 && now >= p.at && (c.last_at ?? 0) < p.at && c.deadline - now <= MIN;
  }
  /** When today's minute of danger comes, while it is still ahead and the crowd is large enough for it to happen. Announced, so that people can be there. */
  private dangerAt(c: Creature, now: number) {
    const p = this.panic(now);
    return p && !p.done && p.at > now && c.died === null && this.players(now) >= Number(this.env.PANIC) ? p.at : null;
  }
  private strike(now: number) {
    const p = this.panic(now), c = this.current();
    if (!p || p.done || now < p.at) return;
    this.sql.exec(`UPDATE panic SET done=1, at=? WHERE day=?`, now, p.day);
    // A small crowd cannot answer within a minute, and the creature would die of this every day (see docs/growth.md).
    if (c.died !== null || c.deadline - now <= MIN || this.players(now) < Number(this.env.PANIC)) return;
    this.sql.exec(`UPDATE creature SET win=?, deadline=? WHERE n=?`, MIN, now + MIN, c.n);
    this.sql.exec(`INSERT INTO outbox(user, kind, args, expires) SELECT id, 'panic', ?, ? FROM user WHERE push IS NOT NULL AND (((? / 60000 + tz) % 1440 + 1440) % 1440) BETWEEN 480 AND 1380 LIMIT 5000`, JSON.stringify([c.name]), now + 5 * MIN, now); // nobody is woken at night
  }
  /** Saves by country for one creature. Kept for half a minute, because it reads a row per country. */
  private race = { n: 0, at: -Infinity, rows: [] as { country: string; saves: number }[] };
  private countries(n: number, now: number) {
    if (this.race.n !== n || Math.abs(now - this.race.at) > MIN / 2) this.race = { n, at: now, rows: this.all(`SELECT country, c saves FROM tally WHERE n=? ORDER BY c DESC, country`, n) };
    return this.race.rows;
  }

  private award(user: string, keys: string[]) {
    for (const key of keys) {
      if (this.one(`SELECT 1 FROM badge WHERE user=? AND key=?`, user, key)) continue;
      this.sql.exec(`INSERT INTO badge VALUES(?,?,?)`, user, key, this.now());
      this.sql.exec(`INSERT INTO badge_count VALUES(?,1) ON CONFLICT(key) DO UPDATE SET c=c+1`, key);
    }
  }

  /** Brings the world up to the present. Safe to call at any time. */
  private tick(): Creature {
    const now = this.now();
    if (!this.one(`SELECT n FROM creature LIMIT 1`)) this.hatch(now);
    for (let i = 0; i < 1000; i++) {
      const c = this.current();
      if (c.died === null) {
        if (now < c.deadline) break;
        this.sql.exec(`UPDATE creature SET died=deadline, revive_until=deadline+?, hold_by=NULL, hold_until=NULL WHERE n=?`, REVIVE_WINDOW, c.n);
        const last = this.one<{ user: string | null }>(`SELECT user FROM press WHERE n=? ORDER BY id DESC LIMIT 1`, c.n)?.user;
        this.sql.exec(`UPDATE edition SET top=(SELECT country FROM tally WHERE n=edition.n ORDER BY c DESC, country LIMIT 1) WHERE n=?`, c.n);
        if (last && this.one(`SELECT 1 FROM user WHERE id=?`, last)) this.award(last, ['lastone']);
        this.sql.exec(`INSERT INTO outbox(user, kind, args, expires) SELECT DISTINCT p.user, 'death', ?, ? FROM press p JOIN user u ON u.id=p.user WHERE p.n=? AND u.push IS NOT NULL LIMIT 5000`, JSON.stringify([c.name]), c.deadline + REVIVE_WINDOW, c.n);
      } else {
        const end = Math.max(c.revive_until!, c.hold_until ?? 0);
        if (now < end) break;
        this.sql.exec(`INSERT INTO life(user, tier, full) SELECT user, 0, 0 FROM chip WHERE n=?`, c.n); // a collection that fell short
        this.sql.exec(`DELETE FROM chip`);
        this.hatch(end);
      }
    }
    this.strike(now);
    this.settlePolls(now);
    this.golden(now);
    return this.current();
  }

  private async plan() {
    const c = this.current(), now = this.now();
    const life = c.died === null ? c.deadline : Math.max(c.revive_until!, c.hold_until ?? 0);
    const mail = this.one(`SELECT id FROM outbox LIMIT 1`) ? now + 1000 : Infinity;
    const p = this.panic(now), fail = p && !p.done ? p.at : Infinity;
    const at = Math.max(Date.now() + 50, Math.min(life, mail, fail, now + DUTY_EVERY) - this.shift);
    // Every change of the alarm is a paid write. One that rings a little early is harmless, so only a sooner one replaces it.
    const set = await this.ctx.storage.getAlarm();
    if (set === null || at < set) await this.ctx.storage.setAlarm(at);
  }

  async alarm() {
    const c = this.tick();
    if (c.died === null) this.assignDuty();
    await this.plan();
    await this.flush();
  }

  /** Puts one random person in charge, so that not everybody assumes that somebody else will press. */
  private assignDuty() {
    const now = this.now(), c = this.current();
    if (this.one(`SELECT id FROM user WHERE duty_until > ? LIMIT 1`, now)) return;
    const u = this.one<User>(`SELECT * FROM user WHERE push IS NOT NULL AND last_duty < ? AND (((? / 60000 + tz) % 1440 + 1440) % 1440) BETWEEN 600 AND 1260 ORDER BY RANDOM() LIMIT 1`, now - DUTY_REST, now);
    if (!u) return;
    const until = now + Math.min(HOUR, Math.max(10 * MIN, c.win));
    this.sql.exec(`UPDATE user SET duty_until=?, duty_press=1, last_duty=? WHERE id=?`, until, now, u.id);
    this.queue(u.id, 'duty', [c.name], until);
  }

  private queue(user: string, kind: string, args: string[], expires: number) {
    this.sql.exec(`INSERT INTO outbox(user, kind, args, expires) VALUES(?,?,?,?)`, user, kind, JSON.stringify(args), expires);
  }

  private async flush() {
    const batch = this.all<{ id: number; user: string; kind: string; args: string; expires: number }>(`SELECT * FROM outbox ORDER BY (kind IN ('duty','panic')) DESC, id LIMIT 40`);
    if (!batch.length) return;
    this.sql.exec(`DELETE FROM outbox WHERE id IN (${batch.map(b => b.id).join(',')})`);
    await Promise.all(batch.map(async b => {
      const u = this.one<User>(`SELECT * FROM user WHERE id=?`, b.user), left = b.expires - this.now();
      if (!u?.push || left <= 0) return;
      const args = JSON.parse(b.args);
      const aps = { alert: { 'title-loc-key': `push.${b.kind}.title`, 'title-loc-args': args, 'loc-key': `push.${b.kind}.body`, 'loc-args': args }, sound: 'default' };
      try { if (!(await sendPush(this.env, u.push, !!u.sandbox, aps, left))) this.sql.exec(`UPDATE user SET push=NULL WHERE id=? AND push=?`, u.id, u.push); }
      catch (e) { console.warn('push error', String(e)); }
    }));
  }

  private view(c: Creature) {
    const now = this.now(), total = this.total(), poll = this.poll();
    const worn = this.one<{ key: string; country: string; until: number }>(`SELECT key, country, until FROM wear WHERE until > ? ORDER BY until LIMIT 1`, now);
    const free = this.one<{ v: string }>(`SELECT v FROM choice WHERE k='outfit' AND until > ?`, now)?.v ?? freeOutfit(total, now), goal = FREE_OUTFITS.find(([n]) => total < n);
    return {
      now, n: c.n, name: c.name, born: c.born, died: c.died, stage: stageFor((c.died ?? now) - c.born), window: c.win, deadline: c.deadline,
      saves: c.saves, revived: c.revived, party: c.died === null && (this.one<{ v: number }>(`SELECT v FROM meta WHERE k='party'`)?.v ?? 0) > now, players: this.players(now), keepers: this.one<{ c: number }>(`SELECT c FROM edition WHERE n=?`, c.n)?.c ?? 0, dangerAt: this.dangerAt(c, now),
      last: c.last_at ? { country: c.last_country, at: c.last_at, left: c.last_left } : null,
      revive: c.died === null ? null : { until: Math.max(c.revive_until!, c.hold_until ?? 0), product: this.product(c), held: (c.hold_until ?? 0) > now, need: poolSize(c.revived), have: this.chips(c) },
      outfit: worn ? { key: worn.key, country: worn.country, until: worn.until } : free ? { key: free, country: null, until: null } : null,
      danger: this.danger(now), panic: this.panicking(c, now), golden: (g => ({ found: g.found, country: g.country }))(this.golden(now)), countries: this.countries(c.n, now).slice(0, 5), pool: this.pool(),
      poll: poll ? { id: poll.id, kind: poll.kind, options: JSON.parse(poll.options), counts: this.counts(poll), until: poll.until, result: poll.result } : null,
      total, goal: goal?.[0] ?? null, wardrobeFree: this.one<{ m: number | null }>(`SELECT MAX(until) m FROM wear WHERE until > ?`, now)?.m ?? null,
      feed: this.all(`SELECT id, country, at, left, kind FROM press WHERE n=? ORDER BY id DESC LIMIT 8`, c.n),
    };
  }
  /** The short code in a person's own link. Whoever presses for the first time through it counts as their friend. */
  private ref(user: string) {
    const have = this.one<{ code: string }>(`SELECT code FROM ref WHERE user=?`, user);
    if (have) return have.code;
    const code = [...crypto.getRandomValues(new Uint8Array(7))].map(b => 'abcdefghjkmnpqrstuvwxyz23456789'[b % 31]).join('');
    this.sql.exec(`INSERT INTO ref VALUES(?,?)`, code, user);
    return code;
  }
  /** A friend's first press pays the one who called them: leaves, a badge and word of it. Capped per day, so farming accounts is not worth it. */
  private invited(code: unknown, friend: string, country: string, left: number, name: string) {
    if (typeof code !== 'string' || code.length > 16) return;
    const by = this.one<{ user: string }>(`SELECT user FROM ref WHERE code=?`, code)?.user, now = this.now();
    if (!by || by === friend || !this.one(`SELECT 1 FROM user WHERE id=?`, by)) return;
    if (this.one<{ c: number }>(`SELECT COUNT(*) c FROM invite WHERE user=? AND at > ?`, by, now - DAY)!.c >= INVITES_A_DAY) return;
    this.sql.exec(`INSERT OR IGNORE INTO invite VALUES(?,?,?)`, friend, by, now);
    this.leaves(by, INVITE_LEAVES);
    this.award(by, ['recruiter']);
    this.queue(by, 'friend', [name, country, String(Math.max(1, Math.round(left / 1000)))], now + HOUR);
  }
  /** The price step of the next revival. A collection is made of the cheapest lives, so there it is the first step. */
  private tier(c: Creature) { return poolSize(c.revived) > 1 ? 0 : Math.min(c.revived, REVIVE_PRODUCTS.length - 1); }
  private product(c: Creature) { return REVIVE_PRODUCTS[this.tier(c)]; }
  private chips(c: Creature) { return poolSize(c.revived) > 1 ? this.one<{ c: number }>(`SELECT COUNT(*) c FROM chip WHERE n=?`, c.n)!.c : 0; }
  /** Lives the person could use right now, or all they keep while it is alive. */
  private lives(user: string) {
    const c = this.one<Creature>(`SELECT * FROM creature ORDER BY n DESC LIMIT 1`);
    return this.one<{ c: number }>(`SELECT COUNT(*) c FROM life WHERE user=? AND (full=1 OR tier>=?)`, user, c && c.died !== null ? this.tier(c) : 0)!.c;
  }
  private owed(user: string, product: string) { return this.one<{ c: number }>(`SELECT COUNT(*) c FROM owed WHERE user=? AND product=?`, user, product)!.c; }
  private spend(user: string, product: string) {
    const o = this.one<{ id: number }>(`SELECT id FROM owed WHERE user=? AND product=? LIMIT 1`, user, product);
    if (o) this.sql.exec(`DELETE FROM owed WHERE id=?`, o.id);
    return !!o;
  }

  private mine(u: User) {
    const now = this.now(), names = this.all(`SELECT name, status FROM name WHERE user=? ORDER BY id DESC LIMIT 5`, u.id);
    const duty = u.duty_until > now;
    const pressers = Math.max(1, this.one<{ v: number }>(`SELECT v FROM meta WHERE k='pressers'`)?.v ?? 0);
    return {
      nextPress: u.last_press + PRESS_EVERY, canPress: now >= u.last_press + PRESS_EVERY || (duty && !!u.duty_press) || this.panicking(this.current(), now),
      dutyUntil: duty ? u.duty_until : null, dutyDone: duty && !u.duty_press,
      here: this.one<{ saves: number }>(`SELECT saves FROM card WHERE user=? AND n=?`, u.id, this.current().n)?.saves ?? 0,
      saves: u.saves, best: u.best === null ? null : rankFor(u.best), streak: now - u.last_press < 2 * DAY ? u.streak : 0, ref: this.ref(u.id), friends: this.one<{ c: number }>(`SELECT COUNT(*) c FROM invite WHERE user=?`, u.id)!.c, credits: this.lives(u.id), owedName: this.owed(u.id, NAME_PRODUCT), owedOutfit: this.owed(u.id, OUTFIT_PRODUCT), names, leaves: this.leaves(u.id),
      cards: this.one<{ c: number }>(`SELECT COUNT(*) c FROM card WHERE user=?`, u.id)!.c, place: this.place(u.country, now), voted: this.one<{ choice: string }>(`SELECT choice FROM vote WHERE poll=? AND user=?`, this.poll()?.id ?? 0, u.id)?.choice ?? null,
      badges: this.all(`SELECT key, at FROM badge WHERE user=? ORDER BY at DESC`, u.id),
      shares: Object.fromEntries(this.all<{ key: string; c: number }>(`SELECT * FROM badge_count`).map(b => [b.key, Math.min(1, b.c / pressers)])),
    };
  }

  private place(country: string, now: number) {
    const rows = this.countries(this.current().n, now), i = rows.findIndex(r => r.country === country);
    return i < 0 ? null : { country, place: i + 1, saves: rows[i].saves };
  }

  private async user(auth: string | null): Promise<User | undefined> {
    const [id, secret] = (auth ?? '').replace('Bearer ', '').split('.');
    if (!id || !secret) return;
    const u = this.one<User & { hash: string }>(`SELECT * FROM user WHERE id=?`, id);
    return u && u.hash === (await sha(secret)) ? u : undefined;
  }

  async handle(method: string, path: string, auth: string | null, country: string, body: any, test = false): Promise<Result> {
    try {
      this.test = test;
      const r = await this.route(method, path, auth, country, body);
      await this.plan();
      return r;
    } catch (e) {
      console.error(method, path, String(e));
      return no(500, 'internal');
    }
  }

  private async route(method: string, path: string, auth: string | null, country: string, b: any): Promise<Result> {
    if (path.startsWith('/admin/')) return this.admin(method, path, auth, b);
    let c = this.tick();
    if (path === '/v1/state') return ok(this.view(c));
    if (path.startsWith('/v1/graves')) {
      const before = Number(b?.before) || 1e9;
      return ok({ graves: this.all(`SELECT c.n, name, born, died, saves, revived, last_country country, last_left "left", e.top, e.first, COALESCE(e.c, 0) people, COALESCE(f.c, 0) flowers, COALESCE(k.c, 0) candles, k.country lit FROM creature c LEFT JOIN edition e ON e.n=c.n LEFT JOIN bloom f ON f.n=c.n LEFT JOIN candle k ON k.n=c.n WHERE died IS NOT NULL AND c.n < ? AND c.n < ? ORDER BY c.n DESC LIMIT 50`, c.n, before) });
    }
    if (path === '/v1/join' && method === 'POST') {
      const id = crypto.randomUUID(), secret = crypto.randomUUID() + crypto.randomUUID();
      this.sql.exec(`INSERT INTO user(id, hash, country) VALUES(?,?,?)`, id, await sha(secret), country);
      return ok({ token: `${id}.${secret}` });
    }
    // Everything below verifies before it changes anything; awaits come first so that the change itself can't interleave.
    let u = await this.user(auth);
    if (!u) return no(401, 'unauthorized');
    const id = u.id;
    const fresh = () => this.one<User>(`SELECT * FROM user WHERE id=?`, id)!;
    const reply = (extra = {}) => ok({ state: this.view(this.tick()), me: this.mine(fresh()), ...extra });

    switch (`${method} ${path}`) {
      case 'GET /v1/me':
        if (c.died !== null && this.tick().died !== null) this.award(id, ['witness']);
        return reply();
      case 'GET /v1/cards':
        // A card is final when its creature is gone for good. Until then it still grows.
        return ok({ cards: this.all<{ n: number; last: string | null }>(`SELECT k.n, c.name, k.no, e.c edition, k.saves, k.golden, e.last, c.born, c.died FROM card k JOIN creature c ON c.n=k.n JOIN edition e ON e.n=k.n WHERE k.user=? ORDER BY k.n DESC LIMIT 200`, id)
          .map(k => ({ ...k, last: k.last === id && k.n < c.n, gone: k.n < c.n })) });
      case 'DELETE /v1/me':
        this.sql.exec(`UPDATE badge_count SET c=c-1 WHERE key IN (SELECT key FROM badge WHERE user=?)`, id);
        if (fresh().saves > 0) this.sql.exec(`UPDATE meta SET v=v-1 WHERE k='pressers'`);
        this.sql.exec(`UPDATE edition SET last=NULL WHERE n IN (SELECT n FROM card WHERE user=?) AND last=?`, id, id);
        for (const t of ['press', 'tx', 'name', 'wear', 'golden']) this.sql.exec(`UPDATE ${t} SET user=NULL WHERE user=?`, id);
        this.sql.exec(`DELETE FROM invite WHERE friend=? OR user=?`, id, id);
        for (const t of ['held', 'outbox', 'badge', 'leaf', 'vote', 'card', 'life', 'owed', 'ref', 'flower', 'chip']) this.sql.exec(`DELETE FROM ${t} WHERE user=?`, id);
        this.sql.exec(`DELETE FROM user WHERE id=?`, id);
        return ok({});
      case 'POST /v1/push': {
        const token = typeof b?.token === 'string' && /^[0-9a-f]{32,400}$/i.test(b.token) ? b.token : null;
        const tz = Math.max(-840, Math.min(840, Math.trunc(Number(b?.tz) || 0)));
        if (token) this.sql.exec(`UPDATE user SET push=NULL WHERE push=?`, token);
        this.sql.exec(`UPDATE user SET push=?, tz=?, sandbox=? WHERE id=?`, token, tz, b?.sandbox ? 1 : 0, id);
        return reply();
      }
      case 'POST /v1/test/drain': {
        // Only in the test world: lets a tester, or Apple's reviewer, see a death and try a revival without waiting.
        if (!this.test) return no(404, 'none');
        c = this.tick();
        if (c.died === null) this.sql.exec(`UPDATE creature SET deadline=? WHERE n=?`, this.now() + 8000, c.n);
        await this.plan();
        return reply();
      }
      case 'POST /v1/press': {
        c = this.tick(); u = fresh();
        const now = this.now();
        if (c.died !== null) return no(409, 'dead');
        if (b?.n !== undefined && b.n !== c.n) return no(409, 'changed');
        const daily = now >= u.last_press + PRESS_EVERY, panic = this.panicking(c, now);
        if (!daily && !panic && !(u.duty_until > now && u.duty_press)) return no(429, 'used'); // in the minute of danger everyone has a press
        const left = c.deadline - now, frac = left / c.win;
        if (daily) this.sql.exec(`UPDATE user SET streak=CASE WHEN ? - last_press < ? THEN streak+1 ELSE 1 END, last_press=? WHERE id=?`, now, 2 * DAY, now, id);
        const duty = u.duty_until > now && !!u.duty_press, firstOfCreature = c.saves === 0, stage = stageFor(now - c.born);
        if (u.saves === 0) { this.sql.exec(`INSERT INTO meta VALUES('pressers',1) ON CONFLICT(k) DO UPDATE SET v=v+1`); this.invited(b?.ref, id, country, left, c.name); }
        if (u.duty_until > now) this.sql.exec(`UPDATE user SET duty_press=0 WHERE id=?`, id);
        this.sql.exec(`UPDATE user SET saves=saves+1, best=MIN(COALESCE(best,1), ?), country=? WHERE id=?`, frac, country, id);
        this.reset(c, id, country, left, frac, 'press');
        const g = this.golden(now), golden = g.found === null && now >= g.at;
        if (golden) this.sql.exec(`UPDATE golden SET user=?, country=?, found=? WHERE day=?`, id, country, now, g.day);
        this.collect(c.n, id, country, golden);
        const leaves = leavesFor(fresh().streak, duty, this.danger(now) || panic) + (golden ? GOLDEN_LEAVES : 0);
        this.leaves(id, leaves);
        const tz = typeof b?.tz === 'number' && Math.abs(b.tz) <= 840 ? b.tz : null;
        const creatures = this.one<{ c: number }>(`SELECT COUNT(*) c FROM (SELECT n FROM card WHERE user=? LIMIT 3)`, id)!.c;
        const row = this.all<{ country: string; user: string }>(`SELECT country, user FROM press WHERE n=? AND kind='press' ORDER BY id DESC LIMIT ?`, c.n, PARTY_COUNTRIES);
        if (isParty(row.map(r => r.country))) {
          this.sql.exec(`INSERT OR REPLACE INTO meta VALUES('party', ?)`, now + HOUR);
          for (const r of row) if (this.one(`SELECT 1 FROM user WHERE id=?`, r.user)) this.award(r.user, ['party']);
        }
        this.award(id, badgesFor({ left, frac, streak: fresh().streak, stage, firstOfCreature, creatures, duty, localHour: tz === null ? null : new Date(now + tz * MIN).getUTCHours() }));
        if (golden) this.award(id, ['golden']);
        return reply({ left, leaves, golden, rank: rankFor(frac) });
      }
      case 'POST /v1/egg':
        if (!EGGS.includes(b?.key)) return no(400, 'egg');
        this.award(id, [b.key]);
        return reply();
      case 'POST /v1/revive/hold': {
        c = this.tick();
        const now = this.now();
        if (c.died === null) return no(409, 'alive');
        if ((c.hold_until ?? 0) > now && c.hold_by !== id) return no(423, 'held');
        // Only the first buyer of each death gets the checkout to themselves. A hold costs nothing,
        // so a chain of them could otherwise keep everyone else from paying until the window closes.
        if (poolSize(c.revived) === 1 && c.hold_by !== id && !this.one(`SELECT 1 FROM held WHERE n=? AND died=?`, c.n, c.died)) {
          this.sql.exec(`INSERT INTO held VALUES(?,?,?)`, c.n, id, c.died);
          this.sql.exec(`UPDATE creature SET hold_by=?, hold_until=? WHERE n=?`, id, now + HOLD, c.n);
        }
        return reply({ product: this.product(c) });
      }
      case 'POST /v1/revive': {
        if (typeof b?.jws === 'string') {
          const t = await this.pay(b.jws, id);
          if (!t) return no(402, 'payment');
          if (!REVIVE_PRODUCTS.includes(t.product)) return no(400, 'product');
          // Paid lives are kept: if somebody was faster, the buyer has the life for next time. A life bought at the
          // price asked at that moment is good for any revival; a cheaper one only for revivals of its own price.
          if (t.isNew) {
            const tier = REVIVE_PRODUCTS.indexOf(t.product), d = this.tick();
            this.sql.exec(`INSERT INTO life(user, tier, full) VALUES(?,?,?)`, id, tier, d.died !== null && tier >= this.tier(d) ? 1 : 0);
          }
        }
        c = this.tick();
        const now = this.now();
        const blocked = (c.hold_until ?? 0) > now && c.hold_by !== id;
        const life = c.died === null ? null : this.one<{ id: number }>(`SELECT id FROM life WHERE user=? AND (full=1 OR tier>=?) ORDER BY full, tier LIMIT 1`, id, this.tier(c));
        if (c.died === null || blocked || !life) return reply({ revived: false });
        const need = poolSize(c.revived);
        if (need > 1) {
          if (this.one(`SELECT 1 FROM chip WHERE n=? AND user=?`, c.n, id)) return reply({ revived: false, joined: true });
          this.sql.exec(`DELETE FROM life WHERE id=?`, life.id);
          this.sql.exec(`INSERT INTO chip VALUES(?,?)`, c.n, id);
          if (this.chips(c) < need) {
            this.sql.exec(`UPDATE creature SET revive_until=MIN(died + ?, revive_until + ?) WHERE n=?`, 2 * REVIVE_WINDOW, POOL_EXTRA, c.n);
            return reply({ revived: false, joined: true });
          }
          for (const r of this.all<{ user: string }>(`SELECT user FROM chip WHERE n=? AND user<>?`, c.n, id)) this.award(r.user, ['necro']);
          this.sql.exec(`DELETE FROM chip`);
        } else this.sql.exec(`DELETE FROM life WHERE id=?`, life.id);
        this.sql.exec(`UPDATE creature SET died=NULL, revive_until=NULL, hold_by=NULL, hold_until=NULL, revived=revived+1 WHERE n=?`, c.n);
        this.sql.exec(`DELETE FROM outbox WHERE kind='death'`);
        this.reset(c, id, country, 0, 0, 'revive');
        this.award(id, ['necro']);
        return reply({ revived: true });
      }
      case 'POST /v1/flower': {
        // One flower a person, a grave and a day. Everybody sees the count, which is the point of leaving one.
        const n = Number(b?.n), now = this.now();
        if (!this.one(`SELECT 1 FROM creature WHERE n=? AND died IS NOT NULL AND n < ?`, n, c.n)) return no(404, 'grave');
        if (!this.one(`SELECT 1 FROM flower WHERE n=? AND user=? AND day=?`, n, id, Math.floor(now / DAY))) {
          this.sql.exec(`INSERT INTO flower VALUES(?,?,?)`, n, id, Math.floor(now / DAY));
          this.sql.exec(`INSERT INTO bloom VALUES(?,1) ON CONFLICT(n) DO UPDATE SET c=c+1`, n);
          this.sql.exec(`DELETE FROM flower WHERE day < ?`, Math.floor(now / DAY) - 1);
        }
        return reply({ flowers: this.one<{ c: number }>(`SELECT c FROM bloom WHERE n=?`, n)!.c });
      }
      case 'POST /v1/candle': {
        // A paid candle burns on a grave for everyone to see. It is paid for before it is placed, so it always lands
        // somewhere: on the newest grave if the chosen one is not there.
        const t = typeof b?.jws === 'string' ? await this.pay(b.jws, id) : null;
        if (!t || t.product !== CANDLE_PRODUCT) return no(402, 'payment');
        const grave = this.one<{ n: number }>(`SELECT n FROM creature WHERE n=? AND died IS NOT NULL AND n < ?`, Number(b?.n), c.n)
          ?? this.one<{ n: number }>(`SELECT n FROM creature WHERE died IS NOT NULL AND n < ? ORDER BY n DESC LIMIT 1`, c.n);
        if (!grave) return no(404, 'grave');
        if (t.isNew) this.sql.exec(`INSERT INTO candle VALUES(?,1,?) ON CONFLICT(n) DO UPDATE SET c=c+1, country=excluded.country`, grave.n, country);
        return reply({ candles: this.one<{ c: number }>(`SELECT c FROM candle WHERE n=?`, grave.n)?.c ?? 0 });
      }
      case 'POST /v1/poll': {
        if (!POLL_KINDS.includes(b?.kind)) return no(400, 'poll');
        this.tick();
        const n = Number(b.leaves);
        if (!Number.isInteger(n) || n < 1 || n > 1000) return no(400, 'amount');
        if (this.leaves(id) < n) return no(402, 'leaves');
        this.leaves(id, -n);
        this.sql.exec(`INSERT INTO pool VALUES(?,?) ON CONFLICT(kind) DO UPDATE SET n=n+excluded.n`, b.kind, n);
        return reply();
      }
      case 'POST /v1/vote': {
        this.tick();
        const p = this.poll();
        if (!p || p.id !== b?.poll || p.until <= this.now()) return no(409, 'closed');
        if (!(JSON.parse(p.options) as string[]).includes(b.choice)) return no(400, 'choice');
        if (this.one(`SELECT 1 FROM vote WHERE poll=? AND user=?`, p.id, id)) return no(409, 'voted');
        // Only players decide, otherwise fresh accounts could flood a vote.
        if (fresh().saves < 1) return no(403, 'press first');
        this.sql.exec(`INSERT INTO vote VALUES(?,?,?)`, p.id, id, b.choice);
        this.sql.exec(`INSERT INTO poll_count VALUES(?,?,1) ON CONFLICT(poll, choice) DO UPDATE SET c=c+1`, p.id, b.choice);
        return reply();
      }
      case 'POST /v1/leaves': {
        const t = typeof b?.jws === 'string' ? await this.pay(b.jws, id) : null;
        if (!t || t.product !== LEAVES_PRODUCT) return no(402, 'payment');
        if (t.isNew) this.leaves(id, LEAVES_PACK);
        return reply();
      }
      case 'POST /v1/outfit': {
        // The purchase is kept first and spent second, so it survives a lost choice (a reinstall, another phone).
        if (typeof b?.jws === 'string') {
          const t = await this.pay(b.jws, id);
          if (!t || t.product !== OUTFIT_PRODUCT) return no(402, 'payment');
          if (t.isNew) this.sql.exec(`INSERT INTO owed(user, product) VALUES(?,?)`, id, OUTFIT_PRODUCT);
          if (!PAID_OUTFITS.includes(b?.key)) return reply({ kept: true });
        } else if (!PAID_OUTFITS.includes(b?.key)) return no(400, 'outfit');
        if (this.spend(id, OUTFIT_PRODUCT)) {
          const now = this.now(), since = Math.max(now, this.one<{ m: number | null }>(`SELECT MAX(until) m FROM wear`)?.m ?? 0);
          this.sql.exec(`INSERT INTO wear(user, country, key, since, until) VALUES(?,?,?,?,?)`, id, country, b.key, since, since + DAY);
        } else if (typeof b?.jws !== 'string') return no(402, 'payment');
        return reply();
      }
      case 'POST /v1/name': {
        const name = validName(String(b?.name ?? ''));
        if (typeof b?.jws === 'string') {
          const t = await this.pay(b.jws, id);
          if (!t || t.product !== NAME_PRODUCT) return no(402, 'payment');
          if (t.isNew) this.sql.exec(`INSERT INTO owed(user, product) VALUES(?,?)`, id, NAME_PRODUCT);
          if (!name) return reply({ kept: true });
        }
        if (!name) return no(400, 'name');
        const rejected = this.one<{ id: number }>(`SELECT id FROM name WHERE user=? AND status='rejected' ORDER BY id LIMIT 1`, id);
        if (this.spend(id, NAME_PRODUCT)) this.sql.exec(`INSERT INTO name(user, name, status, at) VALUES(?,?,'pending',?)`, id, name, this.now());
        else if (rejected) this.sql.exec(`UPDATE name SET name=?, status='pending' WHERE id=?`, name, rejected.id);
        else if (typeof b?.jws !== 'string') return no(402, 'payment');
        return reply();
      }
    }
    return no(404, 'not found');
  }

  /** Everyone who saved a creature gets a numbered card of it. Whoever saves it last holds the only one with the last hope. */
  private collect(n: number, user: string, country: string, golden: boolean) {
    const isNew = !this.one(`SELECT 1 FROM card WHERE user=? AND n=?`, user, n);
    this.sql.exec(`INSERT INTO edition(n, c, first, last) VALUES(?,1,?,?) ON CONFLICT(n) DO UPDATE SET c=c+?, last=excluded.last`, n, country, user, isNew ? 1 : 0);
    if (isNew) this.sql.exec(`INSERT INTO card SELECT ?, n, c, 1, ? FROM edition WHERE n=?`, user, golden ? 1 : 0, n);
    else this.sql.exec(`UPDATE card SET saves=saves+1, golden=MAX(golden, ?) WHERE user=? AND n=?`, golden ? 1 : 0, user, n);
    if (isReal(country)) this.sql.exec(`INSERT INTO tally VALUES(?,?,1) ON CONFLICT(n, country) DO UPDATE SET c=c+1`, n, country);
  }

  private reset(c: Creature, user: string, country: string, left: number, frac: number, kind: string) {
    const now = this.now();
    this.sql.exec(`INSERT INTO press(n, user, at, left, frac, country, kind) VALUES(?,?,?,?,?,?,?)`, c.n, user, now, left, frac, country, kind);
    if (kind === 'press') this.sql.exec(`INSERT INTO meta VALUES('total',1) ON CONFLICT(k) DO UPDATE SET v=v+1`);
    const half = this.danger(now) ? 2 : 1;
    const win = this.nursery(now)
      ? Math.min(NURSERY_BANK, Math.max(c.deadline, now) - now + Math.round(nurseryAdd(this.players(now)) / half))
      : Math.round(windowFor(this.players(now), this.quiet(now)) / half);
    // Somebody paid for a revival: the creature is safe for an hour whatever the window is, and a press in that hour does not cut it short.
    const until = kind === 'revive' ? now + Math.max(win, REVIVE_GIFT) : Math.max(now + win, c.died === null && !this.panicking(c, now) ? Math.min(c.deadline, now + REVIVE_GIFT) : 0);
    this.sql.exec(`UPDATE creature SET saves=saves+1, last_country=?, last_at=?, last_left=?, win=?, deadline=? WHERE n=?`, country, now, left, win, until, c.n);
  }

  /** Records a verified purchase once. A repeat of the same transaction by the same person is accepted but gives nothing new. */
  private async pay(jws: string, user: string): Promise<{ product: string; isNew: boolean } | null> {
    let t;
    try { t = await verifyTransaction(jws, this.env.BUNDLE_ID, this.env.ROOT_SHA256); } catch (e) { console.warn('purchase refused', String(e)); return null; }
    const product = t.productId.replace(`${this.env.BUNDLE_ID}.`, '');
    if (!this.test && t.environment && t.environment !== 'Production') { console.warn('sandbox purchase in the real world'); return null; }
    const seen = this.one<{ user: string | null }>(`SELECT user FROM tx WHERE id=?`, t.transactionId);
    // A purchase whose account was deleted has nobody to go to: accept it, give nothing, let the phone close it.
    if (seen) return seen.user === user || seen.user === null ? { product, isNew: false } : null;
    if (![...REVIVE_PRODUCTS, NAME_PRODUCT, OUTFIT_PRODUCT, LEAVES_PRODUCT, CANDLE_PRODUCT].includes(product)) return null;
    this.sql.exec(`INSERT INTO tx VALUES(?,?,?,?)`, t.transactionId, user, product, this.now());
    return { product, isNew: true };
  }

  private async admin(method: string, path: string, auth: string | null, b: any): Promise<Result> {
    if (!this.env.ADMIN_KEY || (await sha(auth ?? '')) !== (await sha(`Bearer ${this.env.ADMIN_KEY}`))) return no(401, 'unauthorized');
    if (path === '/admin/total' && this.env.TEST_CLOCK === '1') { this.sql.exec(`INSERT OR REPLACE INTO meta VALUES('total', ?)`, b.v); return ok({}); }
    if (path === '/admin/clock' && this.env.TEST_CLOCK === '1') {
      this.shift += Number(b.add); this.sql.exec(`INSERT OR REPLACE INTO meta VALUES('shift', ?)`, this.shift);
      if (b.duty) { this.tick(); this.assignDuty(); }
      this.tick(); return ok({});
    }
    if (method === 'GET' && path === '/admin/names') return ok({ names: this.all(`SELECT id, name, status, at FROM name WHERE status='pending' ORDER BY id`) });
    const m = path.match(/^\/admin\/names\/(\d+)$/);
    if (method === 'POST' && m) {
      const row = this.one<{ user: string | null; name: string }>(`SELECT * FROM name WHERE id=? AND status='pending'`, +m[1]);
      if (!row) return no(404, 'not found');
      this.sql.exec(`UPDATE name SET status=? WHERE id=?`, b?.ok ? 'approved' : 'rejected', +m[1]);
      if (row.user && !b?.ok) this.queue(row.user, 'rejected', [row.name], this.now() + 7 * DAY);
      return ok({});
    }
    return no(404, 'not found');
  }
}

async function sha(s: string) {
  return [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s)))].map(x => x.toString(16).padStart(2, '0')).join('');
}
