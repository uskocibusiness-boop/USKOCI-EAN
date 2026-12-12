// Only copied into this job's disposable Supabase stack. Never deployed to LAB.
import { readSupabasePublishableKey, readSupabaseServiceKey } from '../_shared/supabaseKeys.mjs';

Deno.serve(() => {
  const get = (name: string) => Deno.env.get(name);
  const raw = get('SUPABASE_URL') ?? '';
  let urlKind = 'invalid';
  try {
    const url = new URL(raw);
    if (url.protocol === 'http:' && url.hostname === 'kong' && url.port === '8000' && url.pathname === '/' && !url.username && !url.password && !url.search && !url.hash) urlKind = 'kong8000';
    else if (url.protocol === 'http:' && ['127.0.0.1', 'localhost', '[::1]'].includes(url.hostname) && url.pathname === '/' && !url.username && !url.password && !url.search && !url.hash) urlKind = 'loopback';
    else if (url.protocol === 'https:' && url.pathname === '/' && !url.username && !url.password && !url.search && !url.hash) urlKind = 'https';
  } catch { /* no raw URL leaves this local fixture */ }
  return Response.json({
    urlKind,
    publishableUsable: !!readSupabasePublishableKey(get),
    serviceUsable: !!readSupabaseServiceKey(get),
    modernPublishablePresent: get('SUPABASE_PUBLISHABLE_KEYS') !== undefined,
    modernServicePresent: get('SUPABASE_SECRET_KEYS') !== undefined,
    legacyEnabled: get('USKOCI_LEGACY_SUPABASE_KEYS_ENABLED') ?? 'unset',
  }, { headers: { 'Cache-Control': 'no-store' } });
});
