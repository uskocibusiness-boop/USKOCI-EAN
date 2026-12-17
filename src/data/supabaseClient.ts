
import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { isCommandRpc, markChanged } from './changeBus';
import AsyncStorage from '@react-native-async-storage/async-storage';
import { AppState } from 'react-native';
import { readPublicSupabaseConfig } from './publicSupabaseConfig';
import { backendPersistenceScope } from './backendPersistence';

let klijent: SupabaseClient | null = null;


export function supabaseKonfigurisan(): boolean {
  return readPublicSupabaseConfig() !== null;
}

export function supabaseKlijent(): SupabaseClient {
  if (klijent) return klijent;

  const config = readPublicSupabaseConfig();
  if (!config) throw new Error('SUPABASE_CONFIGURATION_INVALID');

  klijent = createClient(config.url, config.anonKey, {
    auth: {
      storage: AsyncStorage,
      storageKey: backendPersistenceScope(config.url).authStorageKey,
      autoRefreshToken: true,
      persistSession: true,
      detectSessionInUrl: false,
    },
  });
  // Owner, 17.12.2026: a successful command (any RPC that is not a read) marks every screen's data as changed, so the next
  // visit reads again; reads alone never do. The builder is returned as it is (abortSignal and the rest keep working).
  const rpc = klijent.rpc.bind(klijent);
  (klijent as unknown as { rpc: typeof rpc }).rpc = ((fn: string, args?: object, options?: object) => {
    const builder = rpc(fn, args as never, options as never);
    if (!isCommandRpc(fn)) return builder;
    const then = builder.then.bind(builder);
    (builder as unknown as { then: typeof then }).then = ((onOk?: (value: unknown) => unknown, onError?: (reason: unknown) => unknown) =>
      then((result: { error?: unknown }) => { if (result && !result.error) markChanged(); return onOk ? onOk(result) : result; }, onError)) as typeof then;
    return builder;
  }) as typeof rpc;

  return klijent;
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
