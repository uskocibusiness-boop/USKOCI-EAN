import { CANONICAL_DEV_URL, readPublicSupabaseConfig } from './publicSupabaseConfig';

export const APP_BACKEND_STORAGE_PREFIX = 'uskoci.backend.v1.';

/** A bundle has one backend. Preserve historical DEV data, but never adopt it
 * when the same installed Android app is redirected to another project. */
export function backendPersistenceScope(url: string) {
  const parsed = new URL(url);
  const local = ['localhost', '127.0.0.1', '[::1]'].includes(parsed.hostname);
  if ((parsed.protocol !== 'https:' && !(local && parsed.protocol === 'http:')) || parsed.username || parsed.password
    || parsed.pathname !== '/' || parsed.search || parsed.hash) throw new Error('SUPABASE_CONFIGURATION_INVALID');
  const origin = parsed.origin;
  const legacyDev = origin === CANONICAL_DEV_URL;
  // Origin is ASCII after URL normalization. Hex keeps file paths free of
  // encoded separators; bounded components also support longer custom hosts.
  const path = [...origin].map(char => char.charCodeAt(0).toString(16).padStart(2, '0')).join('');
  return Object.freeze({
    applicationPrefix: legacyDev ? '' : `${APP_BACKEND_STORAGE_PREFIX}${encodeURIComponent(origin)}:`,
    // Match the installed SDK's existing hosted-project key so DEV sessions
    // survive an upgrade. Custom origins/ports get an unambiguous full scope.
    authStorageKey: /^https:\/\/[a-z0-9]+\.supabase\.co$/.test(origin)
      ? `sb-${parsed.hostname.split('.')[0]}-auth-token` : `uskoci.auth.v1.${encodeURIComponent(origin)}`,
    // A non-hex final component prevents a longer origin sharing a full chunk
    // from becoming a child of another backend's directory during erasure.
    voiceCacheDirectory: legacyDev ? 'uskoci-voice' : `uskoci-voice-backends/${path.match(/.{1,80}/g)!.join('/')}/files`,
  });
}

export function configuredBackendPersistenceScope() {
  const config = readPublicSupabaseConfig();
  if (!config) throw new Error('SUPABASE_CONFIGURATION_INVALID');
  return backendPersistenceScope(config.url);
}
