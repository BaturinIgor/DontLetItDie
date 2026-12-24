import type { Env } from './world';
export { World } from './world';

const json = (body: unknown, status = 200, cache = 'no-store') =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json', 'cache-control': cache, 'access-control-allow-origin': '*' } });

/** Shared answers are kept for a second, so a crowd of viewers costs the world almost nothing. */
const kept = new Map<string, { at: number; body: Promise<{ status: number; body: unknown }> }>();

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const url = new URL(req.url), { method } = req;
    if (!/^\/(v1|admin)\//.test(url.pathname)) return json({ error: 'not found' }, 404);
    // Builds that buy in Apple's sandbox (TestFlight, App Review, development) live in a world of their own,
    // so a purchase that cost nothing never touches the real Kevin.
    const test = req.headers.get('x-world') === 'test' || url.searchParams.get('world') === 'test';
    const world = env.WORLD.get(env.WORLD.idFromName(test ? 'sandbox' : 'earth'));
    const country = (env.TEST_CLOCK === '1' && req.headers.get('x-country')) || String(req.cf?.country ?? 'XX'), auth = req.headers.get('authorization');

    if (method === 'GET' && (url.pathname === '/v1/state' || url.pathname === '/v1/graves')) {
      const key = (test ? 't' : '') + url.pathname + (url.searchParams.get('before') ?? '');
      let hit = kept.get(key);
      if (!hit || Date.now() - hit.at > 1000) {
        if (kept.size > 200) kept.clear();
        hit = { at: Date.now(), body: world.handle(method, url.pathname, null, country, { before: url.searchParams.get('before') }, test) as Promise<{ status: number; body: unknown }> };
        kept.set(key, hit);
        hit.body.catch(() => kept.delete(key));
      }
      const r = await hit.body;
      return json(r.body, r.status);
    }
    if (url.pathname === '/v1/join' && env.JOIN_LIMIT) {
      const { success } = await env.JOIN_LIMIT.limit({ key: req.headers.get('cf-connecting-ip') ?? 'none' });
      if (!success) return json({ error: 'slow down' }, 429);
    }
    let body: unknown;
    if (method === 'POST') {
      const text = await req.text();
      if (text.length > 20_000) return json({ error: 'too large' }, 413);
      try { body = text ? JSON.parse(text) : {}; } catch { return json({ error: 'bad json' }, 400); }
    }
    const r = await world.handle(method, url.pathname, auth, country, body, test) as { status: number; body: unknown };
    return json(r.body, r.status);
  },
};
