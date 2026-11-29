// Exact DEV-only Auth URL promotion. No SMTP, providers, templates or secrets are changed.
import { writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const project = 'leqcwgzvjsxugfgzdmth';
const endpoint = `https://api.supabase.com/v1/projects/${project}/config/auth`;
const desired = {
  site_url: 'https://uskoci.rs',
  uri_allow_list: 'uskociapp://auth?form=login,uskociapp://oporavak',
};
const expected = { site_url: 'http://localhost:3000', uri_allow_list: '' };
if (process.argv.slice(2).join(' ') !== '--apply-dev') {
  console.error('Usage: node scripts/configure-auth-redirects-dev.mjs --apply-dev');
  process.exit(2);
}
const token = process.env.SUPABASE_ACCESS_TOKEN;
if (!token) throw new Error('SUPABASE_ACCESS_TOKEN is required in the local environment');

async function authConfig(method, body) {
  const response = await fetch(endpoint, {
    method,
    headers: { Authorization: `Bearer ${token}`, ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined,
    redirect: 'error', cache: 'no-store', signal: AbortSignal.timeout(15_000),
  });
  if (!response.ok) throw new Error(`DEV Auth ${method} failed: HTTP ${response.status}`);
  return method === 'GET' ? response.json() : undefined;
}

const before = await authConfig('GET');
const actual = { site_url: before.site_url, uri_allow_list: before.uri_allow_list };
if (Object.entries(desired).every(([key, value]) => actual[key] === value)) {
  console.log(`DEV ${project}: exact Auth URL configuration already active`);
  process.exit(0);
}
if (Object.entries(expected).some(([key, value]) => actual[key] !== value)) {
  throw new Error('DEV Auth URL preimage drift; review before changing configuration');
}
const backupPath = join(tmpdir(), `uskoci-dev-auth-redirect-backup-${Date.now()}.json`);
await writeFile(backupPath, JSON.stringify({ project, fields: actual }, null, 2), { flag: 'wx', mode: 0o600 });
await authConfig('PATCH', desired);
let confirmed = false;
for (let attempt = 0; attempt < 6 && !confirmed; attempt++) {
  if (attempt) await new Promise(resolve => setTimeout(resolve, 1_000));
  const after = await authConfig('GET');
  confirmed = Object.entries(desired).every(([key, value]) => after[key] === value);
}
if (!confirmed) throw new Error(`DEV Auth URL readback mismatch; restore only the two URL fields from ${backupPath}`);
console.log(`DEV ${project}: Site URL and two exact native redirects confirmed; backup: ${backupPath}`);
