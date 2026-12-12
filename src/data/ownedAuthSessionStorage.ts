import type { Session, SupabaseClient } from '@supabase/supabase-js';

type Storage = {
  getItem(key: string): Promise<string | null> | string | null;
  setItem(key: string, value: string): Promise<void> | void;
  removeItem(key: string): Promise<void> | void;
};
type MainAuth = Pick<SupabaseClient['auth'], 'setSession'>;
type Lease = { revision: number; current(): boolean; live: boolean; accepted: boolean;
  rejected: boolean; abort: AbortController; access?: string; refresh?: string };
type Stored = { raw: string; session: Session | null; revision: number; epoch: number;
  lease?: Lease; previous: Stored | null; blocked: boolean; accepted: boolean };
export type AuthSessionAdmission = {
  assertCurrent(): void;
  adopt(auth: MainAuth, session: Session): ReturnType<MainAuth['setSession']>;
  release(): void;
};
const changed = () => new Error('AUTH_SESSION_ADMISSION_CHANGED');
function tokenClaims(token: string): { sub?: unknown; exp?: unknown } | null {
  const part = token.split('.')[1];
  if (!part || part.length > 32_768 || !/^[A-Za-z0-9_-]+$/.test(part)) return null;
  // Only the ASCII sub/exp fields are used; this is a freshness check, never
  // JWT signature verification or identity authority.
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
  let bits = 0, value = 0, text = '';
  for (const char of part) {
    value = (value << 6) | alphabet.indexOf(char); bits += 6;
    if (bits >= 8) { bits -= 8; text += String.fromCharCode((value >>> bits) & 255); }
  }
  try { return JSON.parse(text); } catch { return null; }
}
function parse(raw: string): Session | null {
  try {
    const value = JSON.parse(raw);
    return value && typeof value.access_token === 'string' && typeof value.refresh_token === 'string'
      && typeof value.user?.id === 'string' ? value as Session : null;
  } catch { return null; }
}

/** One main Auth storage slot, with independent network attempts and a single commit authority. */
export function createOwnedAuthSessionStorage(driver: Storage, storageKey: string, now = Date.now) {
  let queue: Promise<unknown> = Promise.resolve();
  let authQueue: Promise<unknown> = Promise.resolve();
  let epoch = 0, revision = 0;
  let head: Stored | null | undefined;
  const pending = new Set<Lease>();
  const tokens = new Map<string, Lease>();
  const refreshes = new Map<string, Lease>();
  const serial = <T>(work: () => Promise<T>): Promise<T> => {
    const result = queue.then(work, work);
    queue = result.then(() => undefined, () => undefined);
    return result;
  };
  const current = (lease: Lease) => lease.live && !lease.rejected && lease.revision === epoch && lease.current();
  const acceptedOwner = (lease: Lease) => lease.accepted && head?.accepted === true
    && head.session?.access_token === lease.access;
  const valid = (value: Stored) => !value.blocked && (value.accepted || (value.lease
    ? value.lease.accepted || current(value.lease) : value.epoch === epoch));
  const retire = () => {
    epoch++;
    for (const lease of pending) if (!lease.accepted) { lease.rejected = true; lease.abort.abort(); }
  };
  async function restore(value: Stored) {
    if (head !== value) return;
    value.blocked = true;
    let previous = value.previous;
    while (previous && !valid(previous)) previous = previous.previous;
    // All main writers/removers use this queue. Never erase a different value.
    const actual = await driver.getItem(storageKey);
    if (actual !== value.raw) {
      // A rejected driver write may have left the previous value untouched.
      if (actual === (previous?.raw ?? null)) { head = previous; revision++; }
      return;
    }
    if (previous) await driver.setItem(storageKey, previous.raw);
    else await driver.removeItem(storageKey);
    if (head === value) { head = previous; revision++; }
  }
  const storage: Storage = {
    getItem: key => serial(async () => {
      if (key === storageKey && head && !valid(head)) await restore(head);
      const readEpoch = epoch;
      const raw = await driver.getItem(key);
      if (key === storageKey && head === undefined) head = raw === null ? null
        : { raw, session: parse(raw), revision: ++revision, epoch: readEpoch, previous: null, blocked: false, accepted: false };
      return key === storageKey && head?.blocked ? null : raw;
    }),
    setItem: (key, raw) => serial(async () => {
      if (key !== storageKey) { await driver.setItem(key, raw); return; }
      if (head === undefined) {
        const readEpoch = epoch;
        const old = await driver.getItem(key);
        head = old === null ? null : { raw: old, session: parse(old), revision: ++revision, epoch: readEpoch,
          previous: null, blocked: false, accepted: false };
      }
      const session = parse(raw), lease = session ? tokens.get(session.access_token) : undefined;
      if (!session || tokenClaims(session.access_token)?.sub !== session.user.id || (lease ? !(acceptedOwner(lease) || current(lease))
        : !head?.session || !valid(head) || head.session.user.id !== session.user.id)) throw changed();
      const next: Stored = { raw, session, lease, revision: ++revision, epoch, previous: head,
        blocked: false, accepted: false };
      head = next;
      try {
        await driver.setItem(key, raw);
        if (lease && !(lease.accepted || current(lease))) throw changed();
      } catch (error) {
        if (lease) lease.rejected = true;
        await restore(next);
        throw error;
      }
    }),
    removeItem: key => serial(async () => {
      if (key === storageKey) retire();
      await driver.removeItem(key);
      if (key === storageKey) { head = null; revision++; }
    }),
  };
  function allowSession(session: Session | null, commit = true): boolean {
    if (!session) return head === undefined || head === null || head.session === null;
    const value = head;
    if (!value || value.session?.access_token !== session.access_token
      || value.session.user.id !== session.user.id || value.session.refresh_token !== session.refresh_token) return false;
    if (!valid(value)) {
      if (value.lease) value.lease.rejected = true;
      void serial(() => restore(value)).catch(() => undefined);
      return false;
    }
    if (!commit && value.lease && !value.lease.accepted) return false;
    if (commit) { value.accepted = true; value.previous = null; if (value.lease) value.lease.accepted = true; }
    return true;
  }
  function begin(currentOwner: () => boolean): AuthSessionAdmission {
    if (!currentOwner()) throw changed();
    retire();
    const lease: Lease = { revision: epoch, current: currentOwner, live: true, accepted: false,
      rejected: false, abort: new AbortController() };
    pending.add(lease);
    const assertCurrent = () => { if (!current(lease)) throw changed(); };
    return {
      assertCurrent,
      async adopt(auth, session) {
        assertCurrent();
        // Any necessary refresh belongs to the isolated transport. A queued
        // main setSession is also forbidden from rotating this refresh token.
        const claims = session?.access_token ? tokenClaims(session.access_token) : null;
        if (!session?.user?.id || !session.access_token || !session.refresh_token || claims?.sub !== session.user.id
          || typeof claims.exp !== 'number' || !Number.isFinite(claims.exp) || claims.exp * 1000 <= now() + 30_000) throw changed();
        if (lease.access) throw changed();
        lease.access = session.access_token; lease.refresh = session.refresh_token;
        tokens.set(lease.access, lease); refreshes.set(lease.refresh, lease);
        try {
          const result = await auth.setSession({ access_token: lease.access, refresh_token: lease.refresh });
          if (result.error || result.data.session?.user.id !== session.user.id || !lease.accepted
            || !head?.accepted || head.session?.access_token !== lease.access) throw changed();
          return result;
        } finally {
          if (!lease.accepted && head?.lease === lease) {
            lease.rejected = true;
            await serial(() => head?.lease === lease ? restore(head) : Promise.resolve());
          }
        }
      },
      release() {
        lease.live = false; lease.abort.abort(); pending.delete(lease);
        if (lease.access && tokens.get(lease.access) === lease) tokens.delete(lease.access);
        if (lease.refresh && refreshes.get(lease.refresh) === lease) refreshes.delete(lease.refresh);
      },
    };
  }
  // SDK lock covers main setSession, refresh, logout and startup reads. New
  // password/signup/OTP sessions are obtained on isolated clients first.
  const lock = <T>(_name: string, _timeout: number, work: () => Promise<T>): Promise<T> => {
    const result = authQueue.then(work, work);
    authQueue = result.then(() => undefined, () => undefined);
    return result;
  };
  function fetchWithAdmission(request: typeof fetch): typeof fetch {
    return async (input, options) => {
      const headers = new Headers(options?.headers ?? (input instanceof Request ? input.headers : undefined));
      const bearer = headers.get('authorization')?.replace(/^Bearer\s+/i, '');
      const lease = bearer ? tokens.get(bearer) : undefined;
      const url = new URL(typeof input === 'string' ? input : input instanceof URL ? input.href : input.url);
      if (url.pathname.endsWith('/auth/v1/token') && url.searchParams.get('grant_type') === 'refresh_token'
        && typeof options?.body === 'string') {
        let token: unknown;
        try { token = JSON.parse(options.body).refresh_token; } catch { /* not an Auth refresh */ }
        const refreshing = typeof token === 'string' ? refreshes.get(token) : undefined;
        if (refreshing && !acceptedOwner(refreshing)) throw changed();
      }
      if (!lease) return request(input, options);
      if (acceptedOwner(lease)) return request(input, options);
      if (!current(lease)) throw changed();
      const abort = new AbortController();
      const stop = () => abort.abort();
      const upstream = options?.signal ?? (input instanceof Request ? input.signal : undefined);
      upstream?.addEventListener('abort', stop); lease.abort.signal.addEventListener('abort', stop);
      if (upstream?.aborted || lease.abort.signal.aborted) stop();
      const timeout = setTimeout(stop, 15_000);
      try { return await request(input, { ...options, signal: abort.signal }); }
      finally { clearTimeout(timeout); upstream?.removeEventListener('abort', stop); lease.abort.signal.removeEventListener('abort', stop); }
    };
  }
  return { storage, lock, begin, allowSession, fetchWithAdmission };
}
