// Controlled DEV-only Auth template update. Never prints the Management API response.
import { createHash } from 'node:crypto';
import { readFile, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const project = 'leqcwgzvjsxugfgzdmth';
const imageMarker = '__USKOCI_EMAIL_HEADER_URL__';
const imageUrl = process.env.USKOCI_EMAIL_HEADER_URL;
const expectedImageSha = 'fb0bd0bf35825fbdf70565c23687e7a1e593efcb6907cfba2a4e113d139a8d31';
const root = new URL('../supabase/email-templates/', import.meta.url);
const endpoint = `https://api.supabase.com/v1/projects/${project}/config/auth`;

if (process.argv.slice(2).join(' ') !== '--apply-dev') {
  console.error('Usage: node scripts/apply-auth-email-templates-dev.mjs --apply-dev');
  process.exit(2);
}
const token = process.env.SUPABASE_ACCESS_TOKEN;
if (!token) throw new Error('SUPABASE_ACCESS_TOKEN is required in the local environment; never paste it into chat or Git.');
const expectedImagePrefix = `https://${project}.supabase.co/storage/v1/object/public/uskoci-email/`;
if (!imageUrl?.startsWith(expectedImagePrefix) || new URL(imageUrl).username || new URL(imageUrl).password || new URL(imageUrl).hash) {
  throw new Error('USKOCI_EMAIL_HEADER_URL must be a public image in the DEV uskoci-email Storage bucket.');
}

const imageResponse = await fetch(imageUrl, { redirect: 'error', cache: 'no-store', signal: AbortSignal.timeout(15_000) });
if (!imageResponse.ok || !imageResponse.headers.get('content-type')?.startsWith('image/png')) {
  throw new Error('Original brand PNG is not publicly available in DEV Storage; no Auth change made.');
}
const image = Buffer.from(await imageResponse.arrayBuffer());
if (createHash('sha256').update(image).digest('hex') !== expectedImageSha) {
  throw new Error('Public brand PNG differs from the reviewed original; no Auth change made.');
}

const manifest = JSON.parse(await readFile(new URL('manifest.json', root), 'utf8'));
const patch = {};
for (const [key, value] of Object.entries(manifest)) {
  if (key.startsWith('mailer_subjects_')) patch[key] = value;
  else if (key.startsWith('mailer_templates_') && key.endsWith('_content')) {
    if (!/^[a-z_]+\.html$/.test(value)) throw new Error('Unexpected template file name');
    const html = await readFile(new URL(value, root), 'utf8');
    if (html.split(imageMarker).length !== 2 || html.replace(imageMarker, '').includes('__USKOCI_')) throw new Error('Incomplete template');
    patch[key] = html.replace(imageMarker, imageUrl);
  } else throw new Error('Manifest contains a non-template Auth setting');
}
if (Object.keys(patch).length !== 26) throw new Error('Expected exactly 13 subjects and 13 contents');

async function authConfig(method, body) {
  const response = await fetch(endpoint, {
    method, headers: { Authorization: `Bearer ${token}`, ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined, redirect: 'error', cache: 'no-store',
    signal: AbortSignal.timeout(15_000),
  });
  if (!response.ok) throw new Error(`Management API ${method} failed: HTTP ${response.status}`);
  return method === 'GET' ? response.json() : undefined;
}

const before = await authConfig('GET');
const backup = Object.fromEntries(Object.keys(patch).filter(key => Object.hasOwn(before, key)).map(key => [key, before[key]]));
const backupPath = join(tmpdir(), `uskoci-dev-auth-template-backup-${Date.now()}.json`);
await writeFile(backupPath, JSON.stringify({ project, fields: backup }, null, 2), { flag: 'wx', mode: 0o600 });
const changed = Object.fromEntries(Object.entries(patch).filter(([key, value]) => before[key] !== value));
if (Object.keys(changed).length) await authConfig('PATCH', changed);
const after = await authConfig('GET');
const unconfirmed = Object.keys(patch).filter(key => after[key] !== patch[key]);
if (unconfirmed.length) throw new Error(`DEV readback mismatch for ${unconfirmed.join(', ')}; backup: ${backupPath}`);
console.log(`DEV ${project}: ${Object.keys(changed).length}/26 email fields changed and 26/26 read back; template-only backup: ${backupPath}`);
