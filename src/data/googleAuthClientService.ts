import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import * as WebBrowser from 'expo-web-browser';
import * as Crypto from 'expo-crypto';
import { Platform } from 'react-native';
import { readPublicSupabaseConfig } from './publicSupabaseConfig';
import { backendPersistenceScope } from './backendPersistence';
import { beginAuthSessionAdmission, supabaseKlijent } from './supabaseClient';
import type { AuthSessionAdmission } from './ownedAuthSessionStorage';
import { sesijaSada } from '../store/sesija';
import { GOOGLE_AUTH_REDIRECT, googleAuthCode } from './googleAuthReturn';

type Owner = { isLoaded: boolean; user: { id: string } | null; accountRevision: number };
type Transport = { client: SupabaseClient; begin: () => Promise<string>;
  exchange: (code: string) => ReturnType<SupabaseClient['auth']['setSession']>; dispose: () => void };
type Dependencies = {
  owner: () => Owner;
  main: () => Pick<SupabaseClient, 'auth'>;
  transport: () => Transport;
  open: (url: string, redirect: string) => Promise<{ type: string; url?: string }>;
  admission: (current: () => boolean) => AuthSessionAdmission;
};
const FAILURE = 'Google prijava nije završena. Pokušajte ponovo.';
const CHANGED = 'Prijava je prekinuta jer se promenio nalog ili ekran. Pokušajte ponovo.';

/** The isolated Auth identity is admitted before the existing session owner sees it. */
export function createGoogleSignIn(deps: Dependencies) {
  let running = false;
  return async (adultSelfAttested: boolean, isCurrent: () => boolean): Promise<'SIGNED_IN' | 'CANCELLED'> => {
    if (adultSelfAttested !== true) throw new Error('Potvrdite da imate najmanje 18 godina.');
    const owner = deps.owner();
    const current = () => isCurrent() && !deps.owner().user && deps.owner().isLoaded
      && deps.owner().accountRevision === owner.accountRevision;
    if (!current()) throw new Error(CHANGED);
    if (running) return 'CANCELLED';
    running = true;
    let transport: Transport | undefined;
    let admission: AuthSessionAdmission | undefined;
    try {
      admission = deps.admission(current);
      transport = deps.transport();
      const authorizeUrl = await transport.begin();
      admission.assertCurrent();
      if (!current()) throw new Error(CHANGED);
      const returned = await deps.open(authorizeUrl, GOOGLE_AUTH_REDIRECT);
      admission.assertCurrent();
      if (!current()) throw new Error(CHANGED);
      if (returned.type === 'cancel' || returned.type === 'dismiss') return 'CANCELLED';
      const code = returned.type === 'success' && returned.url ? googleAuthCode(returned.url) : null;
      if (!code) throw new Error(FAILURE);
      const exchanged = await transport.exchange(code);
      const session = exchanged.data.session;
      if (exchanged.error || !session?.access_token || !session.refresh_token || !current()) throw new Error(FAILURE);
      admission.assertCurrent();
      const verified = await transport.client.auth.getUser(session.access_token);
      const user = verified.data.user;
      if (verified.error || !user || user.id !== session.user.id || !user.email_confirmed_at || user.is_anonymous
        || !(user.app_metadata.provider === 'google' || (Array.isArray(user.app_metadata.providers)
          && user.app_metadata.providers.includes('google')))) throw new Error(FAILURE);
      if (!current()) throw new Error(CHANGED);
      admission.assertCurrent();
      const admitted = await transport.client.rpc('rpc_complete_google_registration_v1', {
        p_expected_account_id: user.id, p_adult_self_attested: true,
      });
      if (admitted.error || admitted.data?.schema !== 'GOOGLE_ACCOUNT_ADMISSION_V1'
        || admitted.data?.accountId !== user.id || admitted.data?.ready !== true) throw new Error(FAILURE);
      if (!current()) throw new Error(CHANGED);
      admission.assertCurrent();
      // No other persistent client, redirect token or guessed profile becomes session authority.
      const adopted = await admission.adopt(deps.main().auth, session);
      if (adopted.error || adopted.data.session?.user.id !== user.id) throw new Error(FAILURE);
      return 'SIGNED_IN';
    } catch (error) {
      // The form displays this message directly. Never expose provider URLs,
      // authorization codes, storage errors or native platform diagnostics.
      if (error instanceof Error && error.message === CHANGED) throw error;
      throw new Error(FAILURE);
    } finally { transport?.dispose(); admission?.release(); running = false; }
  };
}

function googleTransport(): Transport {
  const config = readPublicSupabaseConfig();
  if (!config || Platform.OS === 'web') throw new Error('Google prijava trenutno nije dostupna.');
  const lifetime = new AbortController();
  let verifier: string | null = null;
  const request: typeof fetch = async (input, options) => {
    const abort = new AbortController();
    const stop = () => abort.abort();
    lifetime.signal.addEventListener('abort', stop);
    if (lifetime.signal.aborted) stop();
    const timeout = setTimeout(stop, 15_000);
    try { return await fetch(input, { ...options, signal: abort.signal }); }
    finally { clearTimeout(timeout); lifetime.signal.removeEventListener('abort', stop); }
  };
  const client = createClient(config.url, config.anonKey, {
    auth: { storageKey: `${backendPersistenceScope(config.url).authStorageKey}-google-pkce`,
      autoRefreshToken: false, persistSession: false, detectSessionInUrl: false },
    global: { fetch: request },
  });
  return { client,
    begin: async () => {
      // Auth JS falls back to Math.random/plain without WebCrypto on native.
      // Use native entropy and S256 for this transport; never replace global crypto.
      const bytes = await Crypto.getRandomBytesAsync(32);
      verifier = Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
      const challenge = (await Crypto.digestStringAsync(Crypto.CryptoDigestAlgorithm.SHA256, verifier,
        { encoding: Crypto.CryptoEncoding.BASE64 })).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
      const url = new URL(`${config.url}/auth/v1/authorize`);
      url.searchParams.set('provider', 'google');
      url.searchParams.set('redirect_to', GOOGLE_AUTH_REDIRECT);
      url.searchParams.set('code_challenge', challenge);
      url.searchParams.set('code_challenge_method', 's256');
      return url.toString();
    },
    exchange: async code => {
      if (!verifier) throw new Error(FAILURE);
      const secret = verifier; verifier = null;
      const response = await request(`${config.url}/auth/v1/token?grant_type=pkce`, {
        method: 'POST', headers: { apikey: config.anonKey, 'Content-Type': 'application/json' },
        body: JSON.stringify({ auth_code: code, code_verifier: secret }),
      });
      if (!response.ok) throw new Error(FAILURE);
      const body: unknown = await response.json();
      if (!body || typeof body !== 'object' || !('access_token' in body) || typeof body.access_token !== 'string'
        || !('refresh_token' in body) || typeof body.refresh_token !== 'string') throw new Error(FAILURE);
      return client.auth.setSession({ access_token: body.access_token, refresh_token: body.refresh_token });
    },
    dispose: () => { verifier = null; lifetime.abort(); void client.auth.stopAutoRefresh(); },
  };
}

export const signInWithGoogle = createGoogleSignIn({ owner: sesijaSada, main: supabaseKlijent,
  admission: beginAuthSessionAdmission, transport: googleTransport,
  open: (url, redirect) => WebBrowser.openAuthSessionAsync(url, redirect) });
