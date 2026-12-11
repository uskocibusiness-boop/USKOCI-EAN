
import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import AsyncStorage from '@react-native-async-storage/async-storage';
import { AppState } from 'react-native';
import { readPublicSupabaseConfig } from './publicSupabaseConfig';
import { backendPersistenceScope } from './backendPersistence';
import { createOwnedAuthSessionStorage } from './ownedAuthSessionStorage';

let klijent: SupabaseClient | null = null;
let authority: ReturnType<typeof createOwnedAuthSessionStorage> | null = null;


export function supabaseKonfigurisan(): boolean {
  return readPublicSupabaseConfig() !== null;
}

export function supabaseKlijent(): SupabaseClient {
  if (klijent) return klijent;

  const config = readPublicSupabaseConfig();
  if (!config) throw new Error('SUPABASE_CONFIGURATION_INVALID');
  authority = createOwnedAuthSessionStorage(AsyncStorage, backendPersistenceScope(config.url).authStorageKey);

  klijent = createClient(config.url, config.anonKey, {
    auth: {
      storage: authority.storage,
      lock: authority.lock,
      storageKey: backendPersistenceScope(config.url).authStorageKey,
      autoRefreshToken: true,
      persistSession: true,
      detectSessionInUrl: false,
    },
    global: { fetch: authority.fetchWithAdmission((input, options) => fetch(input, options)) },
  });
  
  return klijent;
}

export function beginAuthSessionAdmission(current: () => boolean) {
  supabaseKlijent();
  return authority!.begin(current);
}

/** Both Auth events and the startup snapshot pass the same storage receipt. */
export function authSessionAllowed(session: Parameters<NonNullable<typeof authority>['allowSession']>[0], commit = true) {
  return authority?.allowSession(session, commit) ?? true;
}

/** Obtain a new identity without granting it the marketplace's persistent session. */
export function createSignInTransport() {
  const config = readPublicSupabaseConfig();
  if (!config) throw new Error('SUPABASE_CONFIGURATION_INVALID');
  const lifetime = new AbortController();
  const client = createClient(config.url, config.anonKey, {
    auth: { storageKey: `${backendPersistenceScope(config.url).authStorageKey}-signin-transient`,
      autoRefreshToken: false, persistSession: false, detectSessionInUrl: false },
    global: { fetch: async (input, options) => {
      const abort = new AbortController(), stop = () => abort.abort();
      lifetime.signal.addEventListener('abort', stop);
      if (lifetime.signal.aborted) stop();
      const timeout = setTimeout(stop, 15_000);
      try { return await fetch(input, { ...options, signal: abort.signal }); }
      finally { clearTimeout(timeout); lifetime.signal.removeEventListener('abort', stop); }
    } },
  });
  return { auth: client.auth, dispose: () => { lifetime.abort(); void client.auth.stopAutoRefresh(); } };
}

// React Native requires telling Supabase Auth and Realtime when the app comes to foreground or goes to background
// to properly manage token refresh timers and pause background websocket telemetry/battery usage.
AppState.addEventListener('change', (state) => {
  if (!klijent) return;
  if (state === 'active') {
    klijent.auth.startAutoRefresh();
    try { klijent.realtime.connect(); } catch { /* ignore if already connected */ }
  } else {
    klijent.auth.stopAutoRefresh();
    try { klijent.realtime.disconnect(); } catch { /* ignore if already disconnected */ }
  }
});


/** Recovery must not sign another account into the marketplace or consume its pending intent. */
export function createRecoveryTransport() {
  const config = readPublicSupabaseConfig();
  if (!config) throw new Error('SUPABASE_CONFIGURATION_INVALID');
  const controller = new AbortController();
  const recovery = createClient(config.url, config.anonKey, {
    auth: {
      storageKey: 'uskoci-password-recovery',
      autoRefreshToken: false,
      persistSession: false,
      detectSessionInUrl: false,
    },
    global: {
      fetch: (input, options) => fetch(input, { ...options, signal: controller.signal }),
    },
  });
  return { auth: recovery.auth, dispose: () => controller.abort() };
}
