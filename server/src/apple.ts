import 'reflect-metadata';
import { X509Certificate } from '@peculiar/x509';
import { compactVerify, importPKCS8, SignJWT } from 'jose';

/** SHA-256 of "Apple Root CA - G3". */
const APPLE_ROOT = '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179';
const hex = (b: ArrayBuffer) => [...new Uint8Array(b)].map(x => x.toString(16).padStart(2, '0')).join('');

export interface Transaction { transactionId: string; productId: string; bundleId: string; revocationDate?: number; environment?: string }

/** Checks a StoreKit 2 signed transaction: certificate chain up to Apple's root, then the signature. */
export async function verifyTransaction(jws: string, bundleId: string, root = APPLE_ROOT): Promise<Transaction> {
  const header = JSON.parse(atob(jws.split('.')[0].replace(/-/g, '+').replace(/_/g, '/')));
  if (header.alg !== 'ES256' || !Array.isArray(header.x5c) || header.x5c.length !== 3) throw new Error('bad header');
  const [leaf, mid, top] = header.x5c.map((c: string) => new X509Certificate(c));
  if (hex(await crypto.subtle.digest('SHA-256', top.rawData)) !== root) throw new Error('unknown root');
  const date = new Date();
  if (!(await mid.verify({ publicKey: top, date })) || !(await leaf.verify({ publicKey: mid, date }))) throw new Error('bad chain');
  if (!leaf.getExtension('1.2.840.113635.100.6.11.1') || !mid.getExtension('1.2.840.113635.100.6.2.1')) throw new Error('not an App Store certificate');
  const { payload } = await compactVerify(jws, await leaf.publicKey.export());
  const t = JSON.parse(new TextDecoder().decode(payload)) as Transaction;
  if (t.bundleId !== bundleId || t.revocationDate || !t.transactionId) throw new Error('wrong transaction');
  return t;
}

export interface PushEnv { APNS_KEY?: string; APNS_KEY_ID?: string; TEAM_ID?: string; BUNDLE_ID: string }
let cached: { jwt: string; at: number } | undefined;

/** Returns false when Apple says that the device token is no longer valid. */
export async function sendPush(env: PushEnv, token: string, sandbox: boolean, aps: object, ttl: number): Promise<boolean> {
  if (!env.APNS_KEY || !env.APNS_KEY_ID || !env.TEAM_ID) return true;
  if (!cached || Date.now() - cached.at > 40 * 60_000) {
    const key = await importPKCS8(env.APNS_KEY, 'ES256');
    cached = { at: Date.now(), jwt: await new SignJWT({}).setProtectedHeader({ alg: 'ES256', kid: env.APNS_KEY_ID }).setIssuer(env.TEAM_ID).setIssuedAt().sign(key) };
  }
  const r = await fetch(`https://api.${sandbox ? 'sandbox.' : ''}push.apple.com/3/device/${token}`, {
    method: 'POST', body: JSON.stringify({ aps }),
    headers: { authorization: `bearer ${cached.jwt}`, 'apns-topic': env.BUNDLE_ID, 'apns-push-type': 'alert', 'apns-expiration': String(Math.floor((Date.now() + ttl) / 1000)) },
  });
  const text = await r.text();
  if (!r.ok) console.warn('push failed', r.status, text);
  return !(r.status === 410 || text.includes('BadDeviceToken'));
}
