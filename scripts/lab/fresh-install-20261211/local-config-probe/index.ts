// Only copied into this job's disposable Supabase stack. Never deployed to LAB.
import { readSupabasePublishableKey, readSupabaseServiceKey } from '../_shared/supabaseKeys.mjs';

Deno.serve(() => {
  const get = (name: string) => Deno.env.get(name);
  const raw = get('SUPABASE_URL') ?? '';
  let urlKind = 'invalid';
  let urlShape = { scheme: 'missing', hostClass: 'missing', host: 'missing', portClass: 'missing', port: 'missing', rootPath: false, noCredentials: false, noQuery: false };
  try {
    const url = new URL(raw);
    urlShape = { scheme: url.protocol === 'http:' ? 'http' : url.protocol === 'https:' ? 'https' : 'other',
      hostClass: url.hostname === 'kong' ? 'kong' : ['127.0.0.1', 'localhost', '[::1]'].includes(url.hostname) ? 'loopback' : 'other',
      host: /^[A-Za-z0-9_.-]{1,120}$/.test(url.hostname) ? url.hostname : 'nonliteral',
      portClass: url.port === '8000' ? '8000' : url.port === '' ? 'default' : 'other',
      port: /^[0-9]{1,5}$/.test(url.port) ? url.port : 'default',
      rootPath: url.pathname === '/', noCredentials: !url.username && !url.password, noQuery: !url.search && !url.hash };
    if (url.protocol === 'http:' && url.hostname === 'kong' && url.port === '8000' && url.pathname === '/' && !url.username && !url.password && !url.search && !url.hash) urlKind = 'kong8000';
    else if (url.protocol === 'http:' && url.hostname === 'host.supabase.internal' && url.port !== '' && url.pathname === '/' && !url.username && !url.password && !url.search && !url.hash) urlKind = 'stackGateway';
    else if (url.protocol === 'http:' && ['127.0.0.1', 'localhost', '[::1]'].includes(url.hostname) && url.pathname === '/' && !url.username && !url.password && !url.search && !url.hash) urlKind = 'loopback';
    else if (url.protocol === 'https:' && url.pathname === '/' && !url.username && !url.password && !url.search && !url.hash) urlKind = 'https';
  } catch { /* no raw URL leaves this local fixture */ }
  return Response.json({
    urlKind,
    urlShape,
    publishableUsable: !!readSupabasePublishableKey(get),
    serviceUsable: !!readSupabaseServiceKey(get),
    modernPublishablePresent: get('SUPABASE_PUBLISHABLE_KEYS') !== undefined,
    modernServicePresent: get('SUPABASE_SECRET_KEYS') !== undefined,
    legacyEnabled: get('USKOCI_LEGACY_SUPABASE_KEYS_ENABLED') ?? 'unset',
  }, { headers: { 'Cache-Control': 'no-store' } });
});
