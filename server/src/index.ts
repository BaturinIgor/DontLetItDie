import type { Env } from './world';
import { headline } from './rules';

/** The real world. It was started afresh for the launch: what was pressed while the game was being built stays in 'earth'. */
const EARTH = 'earth-1';

export { World } from './world';

const json = (body: unknown, status = 200, cache = 'no-store') =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json', 'cache-control': cache, 'access-control-allow-origin': '*' } });

/** Shared answers are kept for a second, so a crowd of viewers costs the world almost nothing. */
const kept = new Map<string, { at: number; body: Promise<{ status: number; body: unknown }> }>();

/** The page itself is a static file; only what link previews read is written in per request. */
async function page(req: Request, env: Env, url: URL): Promise<Response> {
  if (!env.ASSETS) return json({ error: 'not found' }, 404);
  const file = await env.ASSETS.fetch(req);
  if (!(file.headers.get('content-type') ?? '').includes('text/html')) return file;
  try {
    const r = await env.WORLD.get(env.WORLD.idFromName(EARTH)).handle('GET', '/v1/state', null, 'XX', null) as { status: number; body: any };
    if (r.status !== 200) return file;
    const h = headline(r.body), set = (v: string) => ({ element(e: { setAttribute(k: string, v: string): void }) { e.setAttribute('content', v); } });
    const out = new HTMLRewriter()
      .on('meta[property="og:title"]', set(h.title)).on('meta[property="og:description"]', set(h.text)).on('meta[name="description"]', set(h.text))
      .on('meta[property="og:image"]', set(`${url.origin}/og-${h.pose}.png`))
      .transform(file);
    const headers = new Headers(out.headers);
    headers.set('cache-control', 'public, max-age=30');
    return new Response(out.body, { status: out.status, headers });
  } catch (e) {
    console.error('page', String(e));
    return file;
  }
}

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const url = new URL(req.url), { method } = req;
    if (url.pathname === '/' || url.pathname === '/index.html') return page(req, env, url);
    if (!/^\/(v1|admin)\//.test(url.pathname)) return json({ error: 'not found' }, 404);
    // Builds that buy in Apple's sandbox (TestFlight, App Review, development) live in a world of their own,
    // so a purchase that cost nothing never touches the real Kevin.
    const test = req.headers.get('x-world') === 'test' || url.searchParams.get('world') === 'test';
    const world = env.WORLD.get(env.WORLD.idFromName(test ? 'sandbox' : EARTH));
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
