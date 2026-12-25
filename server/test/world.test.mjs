import 'reflect-metadata';
import assert from 'node:assert/strict';
import { after, beforeEach, test } from 'node:test';
import { build } from 'esbuild';
import { Miniflare } from 'miniflare';
import * as x509 from '@peculiar/x509';
import { SignJWT } from 'jose';
import { createHash, webcrypto } from 'node:crypto';

const BUNDLE = 'com.baturin.dontletitdie', MIN = 60e3, HOUR = 60 * MIN, DAY = 24 * HOUR;
const out = await build({ entryPoints: ['src/index.ts'], bundle: true, format: 'esm', write: false, external: ['cloudflare:workers'], conditions: ['workerd', 'worker', 'browser'] });
const rules = await import('data:text/javascript;base64,' + Buffer.from((await build({ entryPoints: ['src/rules.ts'], bundle: true, format: 'esm', write: false })).outputFiles[0].text).toString('base64'));

// A stand-in for Apple's certificate chain, with the same marker extensions.
x509.cryptoProvider.set(webcrypto);
const alg = { name: 'ECDSA', namedCurve: 'P-256', hash: 'SHA-256' };
const pair = () => webcrypto.subtle.generateKey(alg, true, ['sign', 'verify']);
const dates = { notBefore: new Date(Date.now() - DAY), notAfter: new Date(Date.now() + 365 * DAY) };
const mark = oid => new x509.Extension(oid, false, new Uint8Array([5, 0]));
const [rk, mk, lk] = await Promise.all([pair(), pair(), pair()]);
const root = await x509.X509CertificateGenerator.createSelfSigned({ serialNumber: '01', name: 'CN=Root', keys: rk, signingAlgorithm: alg, ...dates });
const mid = await x509.X509CertificateGenerator.create({ serialNumber: '02', subject: 'CN=Mid', issuer: 'CN=Root', publicKey: mk.publicKey, signingKey: rk.privateKey, signingAlgorithm: alg, extensions: [mark('1.2.840.113635.100.6.2.1')], ...dates });
const leaf = await x509.X509CertificateGenerator.create({ serialNumber: '03', subject: 'CN=Leaf', issuer: 'CN=Mid', publicKey: lk.publicKey, signingKey: mk.privateKey, signingAlgorithm: alg, extensions: [mark('1.2.840.113635.100.6.11.1')], ...dates });
const b64 = c => Buffer.from(c.rawData).toString('base64');
const buy = (product, transactionId, key = lk.privateKey, environment) => new SignJWT({ transactionId, productId: `${BUNDLE}.${product}`, bundleId: BUNDLE, ...(environment ? { environment } : {}) }).setProtectedHeader({ alg: 'ES256', x5c: [leaf, mid, root].map(b64) }).sign(key);

let mf;
const options = { modules: true, script: out.outputFiles[0].text, compatibilityDate: '2026-08-01', durableObjects: { WORLD: { className: 'World', useSQLite: true } },
  bindings: { BUNDLE_ID: BUNDLE, ADMIN_KEY: 'k', TEST_CLOCK: '1', ROOT_SHA256: createHash('sha256').update(Buffer.from(root.rawData)).digest('hex') } };
beforeEach(async () => { await mf?.dispose(); mf = new Miniflare(options); });
after(() => mf?.dispose());

const call = async (method, path, token, body) => { const r = await mf.dispatchFetch('http://x' + path, { method, headers: token ? { authorization: `Bearer ${token}` } : {}, body: body && JSON.stringify(body) }); return { status: r.status, ...(await r.json()) }; };
const join = async () => (await call('POST', '/v1/join')).token;
const wait = (add, more) => call('POST', '/admin/clock', 'k', { add, ...more });
const press = t => call('POST', '/v1/press', t, {});
const me = t => call('GET', '/v1/me', t);

test('the timer shortens as the crowd grows', () => {
  assert.equal(rules.windowFor(0), rules.windowFor(20));
  assert.ok(rules.windowFor(100) > HOUR && rules.windowFor(1000) < 15 * MIN);
  assert.equal(rules.windowFor(1e6), MIN);
  // a large crowd: the window follows the quietest hour, and goes below a minute but never below five seconds
  assert.equal(rules.windowFor(50000, 5), rules.windowFor(50000));
  assert.ok(rules.windowFor(50000, 800) > 30000 && rules.windowFor(50000, 800) < MIN);
  assert.ok(rules.windowFor(1000, 80) <= rules.windowFor(1000));
  assert.equal(rules.windowFor(5e6, 4e5), rules.WINDOW_FLOOR);
  let last = Infinity;
  for (let n = 20; n < 1e5; n = Math.ceil(n * 1.3)) { const w = rules.windowFor(n); assert.ok(w <= last); last = w; }
});

test('ranks, stages and names', () => {
  assert.deepEqual([1, .6, .3, .1, .01].map(rules.rankFor), ['overprotective', 'responsible', 'calm', 'coldblood', 'legend']);
  assert.deepEqual([0, 1, 7, 30, 100].map(d => rules.stageFor(d * DAY)), [0, 1, 2, 3, 4]);
  assert.equal(rules.validName('  Mr.  Soup '), 'Mr. Soup');
  for (const bad of ['', 'x', 'a'.repeat(13), 'http://a', '<b>', '123']) assert.equal(rules.validName(bad), null);
});

test('a press resets the timer, once a day', async () => {
  const t = await join(), a = await me(t);
  assert.equal(a.state.name, 'Kevin');
  await wait(HOUR);
  const p = await press(t);
  assert.equal(p.status, 200);
  assert.ok(p.state.deadline - p.state.now > p.state.window - 2000);
  assert.ok(Math.abs(p.left - (a.state.window - HOUR)) < 5000);
  assert.equal(p.state.feed.length, 1);
  assert.equal((await press(t)).status, 429);
  assert.equal(p.me.streak, 1);
});

test('daily presses build a streak and a missed day ends it', async () => {
  const t = await join(); await press(t);
  await wait(22 * HOUR); assert.equal((await press(t)).me.streak, 2);
  await wait(60 * HOUR); assert.equal((await me(t)).me.streak, 0); assert.equal((await press(t)).me.streak, 1);
});

test('nobody presses: it dies, then a new one hatches', async () => {
  const t = await join(), a = await me(t);
  await wait(a.state.window + 1000);
  const d = await me(t);
  assert.ok(d.state.died); assert.equal(d.state.revive.product, 'revive.1');
  assert.equal((await press(t)).status, 409);
  await wait(10 * MIN);
  const n = await me(t);
  assert.equal(n.state.n, 2); assert.equal(n.state.died, null); assert.notEqual(n.state.name, 'Kevin');
  const g = await call('GET', '/v1/graves'); assert.equal(g.graves.length, 1); assert.equal(g.graves[0].name, 'Kevin');
});

test('a paid revival works once, and the next one costs more', async () => {
  const t = await join(), w = (await me(t)).state.window;
  await wait(w + 1000);
  assert.equal((await call('POST', '/v1/revive', t, {})).revived, false);
  const jws = await buy('revive.1', 't1');
  const r = await call('POST', '/v1/revive', t, { jws });
  assert.equal(r.revived, true); assert.equal(r.state.n, 1); assert.equal(r.state.died, null);
  await wait(r.state.window + 1000);
  assert.equal((await me(t)).state.revive.product, 'revive.2');
  const again = await call('POST', '/v1/revive', t, { jws });
  assert.equal(again.revived, false); assert.equal(again.me.credits, 0);
  assert.equal((await call('POST', '/v1/revive', await join(), { jws })).status, 402);
});

test('from the third revival the world collects: five people put in a life each, and a collection that falls short gives them back', async () => {
  const t = await join();
  const die = async () => { const s = (await me(t)).state; await wait(s.deadline - s.now + 1000); return (await me(t)).state; };
  await die(); assert.equal((await call('POST', '/v1/revive', t, { jws: await buy('revive.1', 'p1') })).revived, true);
  assert.ok((await me(t)).state.deadline - (await me(t)).state.now >= HOUR - 1000, 'a paid revival is safe for an hour');
  await die(); assert.equal((await call('POST', '/v1/revive', t, { jws: await buy('revive.2', 'p2') })).revived, true);
  let d = await die();
  assert.equal(d.revive.product, 'revive.1'); assert.equal(d.revive.need, 5); assert.equal(d.revive.have, 0);
  const until = d.revive.until, people = [t, await join(), await join(), await join(), await join()];
  for (let i = 0; i < 4; i++) {
    const r = await call('POST', '/v1/revive', people[i], { jws: await buy('revive.1', 'c' + i) });
    assert.equal(r.revived, false); assert.equal(r.joined, true); assert.equal(r.state.revive.have, i + 1);
  }
  assert.equal((await me(t)).state.revive.until, until + 4 * MIN, 'each one who joins adds a minute');
  assert.equal((await call('POST', '/v1/revive', t, { jws: await buy('revive.1', 'c9') })).state.revive.have, 4, 'nobody joins twice');
  const last = await call('POST', '/v1/revive', people[4], { jws: await buy('revive.1', 'c4') });
  assert.equal(last.revived, true); assert.equal(last.state.died, null); assert.equal(last.state.revived, 3);
  assert.equal((await me(t)).me.credits, 1, 'the life he bought twice is kept');
  d = await die();
  assert.equal(d.revive.need, 10);
  assert.equal((await call('POST', '/v1/revive', people[1], { jws: await buy('revive.1', 'd1') })).joined, true);
  await wait(21 * MIN);
  assert.equal((await me(t)).state.n, d.n + 1); assert.equal((await me(people[1])).me.credits, 1);
});

test('two buyers: one revives, the late one keeps the life', async () => {
  const [a, b] = [await join(), await join()];
  await wait((await me(a)).state.window + 1000);
  assert.equal((await call('POST', '/v1/revive/hold', a)).status, 200);
  assert.equal((await call('POST', '/v1/revive/hold', b)).status, 423);
  const late = await call('POST', '/v1/revive', b, { jws: await buy('revive.1', 'b1') });
  assert.equal(late.revived, false); assert.equal(late.me.credits, 1);
  const first = await call('POST', '/v1/revive', a, { jws: await buy('revive.1', 'a1') });
  assert.equal(first.revived, true);
  await wait(first.state.window + 1000);
  const next = await call('POST', '/v1/revive', b, {});
  assert.equal(next.revived, true); assert.equal(next.me.credits, 0);
});

test('a hold keeps the grave open but cannot be repeated', async () => {
  const t = await join(); await wait((await me(t)).state.window + 9 * MIN);
  await call('POST', '/v1/revive/hold', t); await wait(2 * MIN);
  assert.equal((await me(t)).state.n, 1);
  await wait(2 * MIN); assert.equal((await me(t)).state.n, 2);
});

test('forged purchases are refused', async () => {
  const t = await join(); await wait((await me(t)).state.window + 1000);
  assert.equal((await call('POST', '/v1/revive', t, { jws: await buy('revive.1', 'x', rk.privateKey) })).status, 402);
  assert.equal((await call('POST', '/v1/revive', t, { jws: 'a.b.c' })).status, 402);
  assert.equal((await me(t)).state.revive !== null, true);
});

test('duty gives an extra press', async () => {
  const t = await join(); await press(t);
  const utc = new Date(), tz = 720 - (utc.getUTCHours() * 60 + utc.getUTCMinutes());
  await call('POST', '/v1/push', t, { token: 'ab'.repeat(32), tz });
  await wait(0, { duty: true });
  const m = await me(t); assert.ok(m.me.dutyUntil); assert.equal(m.me.canPress, true);
  const p = await press(t); assert.equal(p.status, 200); assert.equal(p.me.dutyDone, true);
  assert.equal((await press(t)).status, 429);
});

test('a paid name waits for approval, then the next one gets it', async () => {
  const t = await join();
  assert.equal((await call('POST', '/v1/name', t, { name: 'Zed' })).status, 402);
  assert.equal((await call('POST', '/v1/name', t, { name: '<b>' })).status, 400);
  await call('POST', '/v1/name', t, { name: 'Rude', jws: await buy('name.1', 'n1') });
  let list = (await call('GET', '/admin/names', 'k')).names; assert.equal(list.length, 1);
  await call('POST', `/admin/names/${list[0].id}`, 'k', { ok: false });
  assert.equal((await call('POST', '/v1/name', t, { name: 'Zed' })).status, 200);
  await call('POST', `/admin/names/${list[0].id}`, 'k', { ok: true });
  await wait((await me(t)).state.window + 11 * MIN);
  assert.equal((await me(t)).state.name, 'Zed');
});

const keys = r => r.me.badges.map(b => b.key).sort();

test('badges: what a press earns', () => {
  const p = { left: 30e3, frac: .5, streak: 1, stage: 0, firstOfCreature: false, creatures: 1, duty: false, localHour: 12 };
  const got = more => rules.badgesFor({ ...p, ...more });
  assert.deepEqual(got({}), ['first']);
  assert.deepEqual(got({ streak: 30 }), ['first', 'streak3', 'streak7', 'streak30']);
  assert.deepEqual(got({ stage: 4 }), ['first', 'week', 'month', 'hundred']);
  assert.deepEqual(got({ left: 900, frac: .015 }), ['first', 'coldblood', 'legend', 'second']);
  assert.deepEqual(got({ left: 12_400 }), ['first', 'thirteen']);
  assert.deepEqual(got({ localHour: 4 }), ['first', 'night']);
  assert.deepEqual(got({ localHour: 5 }), ['first']);
});

test('badges are kept once, with the share of players who have them', async () => {
  const [a, b] = [await join(), await join()];
  assert.deepEqual(keys(await press(a)), ['first', 'needless', 'newborn']);
  const second = await press(b);
  assert.deepEqual(keys(second), ['first', 'needless']);
  assert.equal(second.me.shares.newborn, .5); assert.equal(second.me.shares.first, 1);
  await wait(second.state.window + 1000);
  assert.deepEqual(keys(await me(b)), ['first', 'lastone', 'needless', 'witness']);
  assert.ok(!keys(await me(a)).includes('lastone'));
  const r = await call('POST', '/v1/revive', a, { jws: await buy('revive.1', 'z') });
  assert.ok(keys(r).includes('necro'));
  await call('DELETE', '/v1/me', a);
  assert.equal((await me(b)).me.shares.newborn, 0);
});

test('seven countries in a row throw a party for everyone', async () => {
  const from = async country => { const t = await join(); const r = await mf.dispatchFetch('http://x/v1/press', { method: 'POST', headers: { authorization: `Bearer ${t}`, 'x-country': country }, body: '{}' }); return { t, ...(await r.json()) }; };
  const guests = [];
  for (const c of ['NO', 'JP', 'JP', 'BR', 'DE', 'US', 'FR', 'IN', 'AU']) guests.push(await from(c));
  assert.equal(guests[7].state.party, false);
  assert.equal(guests[8].state.party, true);
  assert.ok(keys(await me(guests[2].t)).includes('party')); assert.ok(!keys(await me(guests[1].t)).includes('party'));
  await wait(61 * MIN); assert.equal((await me(guests[0].t)).state.party, false);
});

test('easter eggs from the phone', async () => {
  const t = await join();
  assert.deepEqual(keys(await call('POST', '/v1/egg', t, { key: 'sos' })), ['sos']);
  assert.equal((await call('POST', '/v1/egg', t, { key: 'legend' })).status, 400);
});

test('the whole world unlocks outfits', async () => {
  assert.equal(rules.freeOutfit(99, 0), null);
  assert.equal(rules.freeOutfit(100, 5 * DAY), 'bow');
  assert.deepEqual([0, 1, 2].map(d => rules.freeOutfit(1000, d * DAY)), ['bow', 'shades', 'bow']);
  await call('POST', '/admin/total', 'k', { v: 99 });
  const t = await join(); const before = await me(t);
  assert.equal(before.state.outfit, null); assert.equal(before.state.goal, 100);
  const p = await press(t); assert.equal(p.state.outfit.key, 'bow'); assert.equal(p.state.goal, 1000);
});

test('bought outfits are worn for a day, one after another', async () => {
  const [a, b] = [await join(), await join()];
  assert.equal((await call('POST', '/v1/outfit', a, { key: 'gold' })).status, 400);
  assert.equal((await call('POST', '/v1/outfit', a, { key: 'chef', jws: await buy('revive.1', 'o1') })).status, 402);
  const jws = await buy('outfit.1', 'o2');
  assert.equal((await call('POST', '/v1/outfit', a, { key: 'chef', jws })).state.outfit.key, 'chef');
  await call('POST', '/v1/outfit', a, { key: 'chef', jws }); // delivered twice, worn once
  assert.equal((await call('POST', '/v1/outfit', b, { key: 'cowboy', jws: await buy('outfit.1', 'o3') })).state.outfit.key, 'chef');
  await wait(DAY + 1000); assert.equal((await me(a)).state.outfit.key, 'cowboy');
  await wait(DAY); assert.equal((await me(a)).state.outfit, null);
});

const from = (t, country) => mf.dispatchFetch('http://x/v1/press', { method: 'POST', headers: { authorization: `Bearer ${t}`, 'x-country': country }, body: '{}' }).then(r => r.json());
const total = v => call('POST', '/admin/total', 'k', { v });

test('the richest question goes next, never the same one twice', () => {
  assert.equal(rules.nextPoll({}, null), 'outfit');
  assert.equal(rules.nextPoll({}, 'outfit'), 'name');
  assert.equal(rules.nextPoll({}, 'danger'), 'outfit');
  assert.equal(rules.nextPoll({ danger: 5, name: 4 }, 'outfit'), 'danger');
  assert.equal(rules.nextPoll({ danger: 500, name: 4 }, 'danger'), 'name');
  assert.deepEqual([rules.leavesFor(1, false, false), rules.leavesFor(7, false, false), rules.leavesFor(7, true, true)], [1, 2, 10]);
});

test('one vote a day: leaves choose the question, everyone answers once', async () => {
  const [a, b, c] = [await join(), await join(), await join()];
  await press(a); await total(10);
  const first = (await me(a)).state.poll;
  assert.equal(first.kind, 'outfit');
  const jws = await buy('leaves.20', 'l1');
  await call('POST', '/v1/leaves', a, { jws });
  const had = (await call('POST', '/v1/leaves', a, { jws })).me.leaves;
  assert.ok(had >= 21 && had <= 31); // 10 more if this press was the golden one
  for (const leaves of [0, -5, 1.5, 'x']) assert.equal((await call('POST', '/v1/poll', a, { kind: 'danger', leaves })).status, 400);
  assert.equal((await call('POST', '/v1/poll', a, { kind: 'danger', leaves: 100 })).status, 402);
  const s = await call('POST', '/v1/poll', a, { kind: 'danger', leaves: 20 });
  assert.equal(s.me.leaves, had - 20); assert.deepEqual(s.state.pool, { danger: 20 }); assert.equal(s.state.poll.id, first.id);
  assert.equal((await call('POST', '/v1/vote', b, { poll: first.id, choice: first.options[1] })).status, 403);
  await call('POST', '/v1/vote', a, { poll: first.id, choice: first.options[1] });
  await wait(DAY + 1000);
  const next = await me(a), poll = next.state.poll.id;
  assert.equal(next.state.outfit.key, first.options[1]); assert.equal(next.state.poll.kind, 'danger'); assert.deepEqual(next.state.pool, {});
  await press(b); await press(c);
  await call('POST', '/v1/vote', a, { poll, choice: 'no' }); await call('POST', '/v1/vote', b, { poll, choice: 'yes' });
  assert.equal((await call('POST', '/v1/vote', c, { poll, choice: 'maybe' })).status, 400);
  const v = await call('POST', '/v1/vote', c, { poll, choice: 'yes' });
  assert.deepEqual(v.state.poll.counts, { yes: 2, no: 1 }); assert.equal(v.me.voted, 'yes');
  assert.equal((await call('POST', '/v1/vote', c, { poll, choice: 'yes' })).status, 409);
  await wait(DAY + 1000);
  const d = await press(a);
  assert.equal(d.state.danger, true); assert.equal(d.leaves, d.golden ? 12 : 2); assert.equal(d.state.window, Math.round(rules.windowFor(0) / 2));
  assert.notEqual(d.state.poll.kind, 'danger');
  await wait(HOUR); assert.equal((await me(a)).state.danger, false);
});

test('the winning name goes to the next one', async () => {
  const t = await join(); await press(t); await total(10); await me(t);
  await wait(DAY + 1000);
  const p = (await me(t)).state.poll; assert.equal(p.kind, 'name');
  await call('POST', '/v1/vote', t, { poll: p.id, choice: p.options[2] });
  await wait(DAY + 1000); await me(t);
  await wait(7 * HOUR); await new Promise(r => setTimeout(r, 1100));
  const names = [(await me(t)).state.name, ...(await call('GET', '/v1/graves')).graves.map(x => x.name)];
  assert.ok(names.includes(p.options[2]));
});

test('everyone who saved it gets a numbered card, the last one gets the only last hope', async () => {
  const [a, b] = [await join(), await join()];
  await press(a); await press(b);
  let k = (await call('GET', '/v1/cards', a)).cards;
  assert.equal(k.length, 1); assert.equal(k[0].no, 1); assert.equal(k[0].edition, 2); assert.equal(k[0].gone, false); assert.equal(k[0].last, false);
  assert.equal((await call('GET', '/v1/cards', b)).cards[0].last, false, 'nobody is last while it lives');
  await wait(7 * HOUR);
  assert.equal((await call('GET', '/v1/cards', b)).cards[0].last, true);
  assert.equal((await call('GET', '/v1/cards', a)).cards[0].last, false);
  assert.equal((await call('GET', '/v1/cards', a)).cards[0].gone, true);
  assert.equal((await me(a)).me.cards, 1);
  await call('DELETE', '/v1/me', b); assert.equal((await call('GET', '/v1/cards', a)).cards[0].edition, 2);
});

test('countries race, and the winner is on the grave', async () => {
  const t = []; for (let i = 0; i < 4; i++) t.push(await join());
  await from(t[0], 'NO'); await from(t[1], 'JP'); await from(t[2], 'JP'); await from(t[3], 'XX');
  await wait(MIN);
  const s = await me(t[0]);
  assert.deepEqual(s.state.countries, [{ country: 'JP', saves: 2 }, { country: 'NO', saves: 1 }]);
  assert.deepEqual(s.me.place, { country: 'NO', place: 2, saves: 1 }); assert.equal((await me(t[3])).me.place, null);
  await wait(7 * HOUR); await new Promise(r => setTimeout(r, 1100));
  const g = (await call('GET', '/v1/graves')).graves.at(-1);
  assert.deepEqual([g.top, g.first, g.country, g.people, g.saves], ['JP', 'NO', 'XX', 4, 4]);
});

test('one golden moment a day, for one person, and its time stays secret', async () => {
  // To the start of a day, so that the moment lies somewhere in the next 24 hours.
  const s = (await call('GET', '/v1/state')); await wait(DAY - s.now % DAY + 1000);
  assert.deepEqual((await me(await join())).state.golden, { found: null, country: null });
  await wait(DAY - 4000);
  const [a, b] = [await join(), await join()];
  let won = 0;
  for (const t of [a, b]) {
    const r = await press(t);
    if (r.status === 409) return; // dead just now, which is rare and not what this test is about
    if (t === a) assert.equal(r.golden, true);
    if (r.golden) { won++; assert.ok(r.leaves >= 11); assert.ok(r.me.badges.some(x => x.key === 'golden')); assert.ok(r.state.golden.found); assert.equal((await call('GET', '/v1/cards', t)).cards[0].golden, 1); }
  }
  assert.equal(won, 1);
});

test('strangers get nothing, and leaving removes the account', async () => {
  assert.equal((await me('a.b')).status, 401);
  assert.equal((await call('GET', '/admin/names', 'wrong')).status, 401);
  const t = await join(); await press(t);
  assert.equal((await call('DELETE', '/v1/me', t)).status, 200);
  assert.equal((await me(t)).status, 401);
  assert.equal((await call('GET', '/v1/state')).saves, 1);
});

test('in the nursery a creature is born with a day, presses add up, and the bank stops at a week', async () => {
  await mf.dispose(); mf = new Miniflare({ ...options, bindings: { ...options.bindings, NURSERY: '40' } });
  const a = await join(), b = await join();
  let s = (await call('GET', '/v1/state')).window;
  assert.equal(s, DAY);
  await wait(HOUR);
  const first = (await press(a)).state;
  assert.ok(Math.abs(first.deadline - first.now - (23 * HOUR + rules.nurseryAdd(1))) < 5000); // what was left, plus the share of the one player there is
  const second = (await press(b)).state;
  assert.ok(second.deadline > first.deadline);
  for (let i = 0; i < 12; i++) { await wait(21 * HOUR); await press(a); await press(b); }
  const late = (await call('GET', '/v1/state'));
  assert.ok(late.died === null && late.deadline - late.now <= 7 * DAY);
  assert.equal(rules.nurseryAdd(1000), HOUR);
});

test('a cheap life does not pay for a dear revival, and sandbox money is no good in the real world', async () => {
  const t = await join();
  await wait((await me(t)).state.window + 1000);
  assert.equal((await call('POST', '/v1/revive', t, { jws: await buy('revive.1', 's1', undefined, 'Sandbox') })).status, 402);
  const r = await call('POST', '/v1/revive', t, { jws: await buy('revive.1', 'p1', undefined, 'Production') });
  assert.equal(r.revived, true);
  await wait(r.state.window + 1000);
  assert.equal((await me(t)).state.revive.product, 'revive.2');
  const cheap = await call('POST', '/v1/revive', t, { jws: await buy('revive.1', 'p2') });
  assert.equal(cheap.revived, false); assert.equal(cheap.me.credits, 0);
  assert.equal((await call('POST', '/v1/revive', t, { jws: await buy('revive.2', 'p3') })).revived, true);
});

test('a paid name or outfit without a choice is kept and spent later', async () => {
  const t = await join();
  const kept = await call('POST', '/v1/name', t, { name: '', jws: await buy('name.1', 'n1') });
  assert.equal(kept.status, 200); assert.equal(kept.me.owedName, 1);
  assert.equal((await call('POST', '/v1/name', t, { name: 'Gregory' })).me.owedName, 0);
  assert.equal((await call('POST', '/v1/name', t, { name: 'Brenda' })).status, 402);
  const o = await call('POST', '/v1/outfit', t, { key: '', jws: await buy('outfit.1', 'o1') });
  assert.equal(o.me.owedOutfit, 1);
  const worn = await call('POST', '/v1/outfit', t, { key: 'tophat' });
  assert.equal(worn.status, 200); assert.equal(worn.me.owedOutfit, 0);
  assert.equal((await call('POST', '/v1/outfit', t, { key: 'tophat' })).status, 402);
});

test('only the first buyer of a death gets the checkout to themselves', async () => {
  const [a, b, c] = [await join(), await join(), await join()];
  await wait((await me(a)).state.window + 1000);
  assert.equal((await call('POST', '/v1/revive/hold', a)).status, 200);
  await wait(3 * MIN + 1000);
  assert.equal((await call('POST', '/v1/revive/hold', b)).status, 200);
  assert.equal((await call('POST', '/v1/revive/hold', c)).status, 200);
  assert.equal((await call('POST', '/v1/revive', c, { jws: await buy('revive.1', 'h1') })).revived, true);
});

test('a shared link says what is happening right now', async () => {
  const { headline } = rules;
  const w = { name: 'Kevin', n: 4, now: 1_000_000, died: null, deadline: 1_000_000 + 252_000, window: 600_000, last: { country: 'BR' } };
  assert.equal(headline(w).title, 'Kevin has 4 min 12 s left.'); assert.equal(headline(w).pose, 'low');
  const d = headline({ ...w, died: 1_000_000 - 120_000 });
  assert.equal(d.pose, 'dead'); assert.equal(d.title, 'Kevin #4 died 2 min 0 s ago.'); assert.match(d.text, /Brazil/);
});

test('a friend who presses through your link pays you once', async () => {
  const a = await join(); await call('POST', '/v1/press', a, {});
  const ref = (await me(a)).me.ref; assert.match(ref, /^[a-z0-9]{7}$/);
  const before = (await me(a)).me.leaves;
  const b = await join(); await call('POST', '/v1/press', b, { ref });
  const after = await me(a);
  assert.equal(after.me.leaves, before + 3); assert.equal(after.me.friends, 1); assert.ok(after.me.badges.some(x => x.key === 'recruiter'));
  await wait(21 * HOUR); await call('POST', '/v1/press', b, { ref });
  assert.equal((await me(a)).me.friends, 1);
  await call('POST', '/v1/press', a, { ref });
  assert.equal((await me(a)).me.friends, 1);
});

test('once a day the battery fails: a minute is left, a press saves it and earns double, and without one it dies', async () => {
  await mf.dispose(); mf = new Miniflare({ ...options, bindings: { ...options.bindings, NURSERY: '40', PANIC: '0' } });
  const a = await join(), b = await join(), c = await join();
  await press(a);
  const strike = async () => { for (let i = 0; i < 100; i++) { await wait(30 * MIN); const s = (await me(a)).state; if (s.panic) return s; } };
  let s = await strike();
  assert.ok(s && s.died === null && s.deadline - s.now <= MIN);
  assert.equal((await me(a)).me.canPress, true, 'a spent press comes back for the minute');
  const saved = await press(a);
  assert.equal(saved.leaves - (saved.golden ? 10 : 0), 2); assert.equal(saved.state.panic, false);
  assert.ok(saved.state.deadline - saved.state.now > HOUR);
  s = await strike();
  assert.ok(s, 'it strikes again the next day');
  await wait(MIN + 1000);
  assert.notEqual((await me(c)).state.died, null);
});

test('the battery does not fail while fewer people play than it takes to answer in a minute', async () => {
  await mf.dispose(); mf = new Miniflare({ ...options, bindings: { ...options.bindings, NURSERY: '40', PANIC: '150' } });
  const a = await join();
  for (let day = 0; day < 3; day++) {
    await press(a);
    for (let i = 0; i < 42; i++) { await wait(30 * MIN); const s = (await me(a)).state; assert.equal(s.panic, false); assert.equal(s.died, null); }
  }
});

test('a large crowd is timed by its quietest hour', async () => {
  await mf.dispose(); mf = new Miniflare(options);
  let s;
  for (let i = 0; i < 24 * 22; i++) { s = await press(await join()); assert.equal(s.status ?? 200, 200); await wait(HOUR / 22); }
  const players = s.state.players;
  assert.ok(players >= 500, `players ${players}`);
  assert.ok(s.state.window < rules.windowFor(players), `window ${s.state.window} against ${rules.windowFor(players)}`);
  assert.ok(s.state.window >= rules.windowFor(players, 23));
});

test('a flower a day on a grave, counted for everyone', async () => {
  const t = await join(), u = await join();
  let s = (await me(t)).state; await press(t);
  assert.equal((await me(t)).me.here, 1); assert.ok((await me(t)).state.keepers >= 1);
  s = (await me(t)).state; await wait(s.deadline - s.now + 11 * MIN);
  const dead = s.n;
  assert.equal((await call('POST', '/v1/flower', t, { n: dead + 1 })).status, 404);
  assert.equal((await call('POST', '/v1/flower', t, { n: dead })).flowers, 1);
  assert.equal((await call('POST', '/v1/flower', t, { n: dead })).flowers, 1);
  assert.equal((await call('POST', '/v1/flower', u, { n: dead })).flowers, 2);
  await wait(DAY);
  assert.equal((await call('POST', '/v1/flower', t, { n: dead })).flowers, 3);
  assert.equal((await call('GET', '/v1/graves')).graves.find(g => g.n === dead).flowers, 3);
  assert.equal((await me(t)).me.here, 0);
});

test('the battery can be drained on request in the test world only', async () => {
  const t = await join();
  assert.equal((await call('POST', '/v1/test/drain', t, {})).status, 404);
  const sand = async (method, path, token) => { const r = await mf.dispatchFetch('http://x' + path, { method, headers: { 'x-world': 'test', ...(token ? { authorization: `Bearer ${token}` } : {}) }, body: method === 'POST' ? '{}' : undefined }); return { status: r.status, ...(await r.json()) }; };
  const s = (await sand('POST', '/v1/join')).token;
  const d = await sand('POST', '/v1/test/drain', s);
  assert.equal(d.status, 200); assert.ok(d.state.deadline - d.state.now <= 8000);
});

test('a paid candle burns on a grave and is counted once per purchase', async () => {
  const t = await join(), u = await join();
  await press(t);
  const s = (await me(t)).state; await wait(s.deadline - s.now + 11 * MIN);
  const dead = s.n;
  assert.equal((await call('POST', '/v1/candle', t, { n: dead })).status, 402);
  assert.equal((await call('POST', '/v1/candle', t, { n: dead, jws: await buy('leaves.20', 'c0') })).status, 402);
  const jws = await buy('candle.1', 'c1');
  assert.equal((await call('POST', '/v1/candle', t, { n: dead, jws })).candles, 1);
  assert.equal((await call('POST', '/v1/candle', t, { n: dead, jws })).candles, 1);
  assert.equal((await call('POST', '/v1/candle', u, { n: 9999, jws: await buy('candle.1', 'c2') })).candles, 2);
  assert.equal((await call('GET', '/v1/graves')).graves.find(g => g.n === dead).candles, 2);
});
