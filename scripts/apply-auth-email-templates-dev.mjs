// Controlled DEV-only Auth template update. Never prints the Management API response.
import { createHash } from 'node:crypto';
import { readFile, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createClient } from '@supabase/supabase-js';

const project = 'leqcwgzvjsxugfgzdmth';
const imageMarker = '__USKOCI_EMAIL_HEADER_URL__';
const bucketName = 'uskoci-email';
const imageName = 'uskoci-auth-header.png';
const imageUrl = `https://${project}.supabase.co/storage/v1/object/public/${bucketName}/${imageName}`;
const expectedImageSha = 'fb0bd0bf35825fbdf70565c23687e7a1e593efcb6907cfba2a4e113d139a8d31';
const root = new URL('../supabase/email-templates/', import.meta.url);
const endpoint = `https://api.supabase.com/v1/projects/${project}/config/auth`;

if (process.argv.slice(2).join(' ') !== '--apply-dev') {
  console.error('Usage: node scripts/apply-auth-email-templates-dev.mjs --apply-dev');
  process.exit(2);
}
const token = process.env.SUPABASE_ACCESS_TOKEN;
if (!token) throw new Error('SUPABASE_ACCESS_TOKEN is required in the local environment; never paste it into chat or Git.');
const image = await readFile(new URL('../assets/brand/email/uskoci-auth-header.png', import.meta.url));
const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
if (sha256(image) !== expectedImageSha) throw new Error('Local original brand PNG differs from reviewed artwork.');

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

// Use the Management token only to obtain a DEV server key in memory. Never print or persist it.
const keysResponse = await fetch(`https://api.supabase.com/v1/projects/${project}/api-keys?reveal=true`, {
  headers: { Authorization: `Bearer ${token}` }, redirect: 'error', cache: 'no-store', signal: AbortSignal.timeout(15_000),
});
if (!keysResponse.ok) throw new Error(`DEV API key lookup failed: HTTP ${keysResponse.status}; no Auth change made.`);
const keys = await keysResponse.json();
const serverKey = keys.find(key => key.type === 'secret' && key.api_key)?.api_key
  ?? keys.find(key => key.type === 'legacy' && key.name === 'service_role' && key.api_key)?.api_key;
if (!serverKey) throw new Error('No readable DEV server key; no Auth change made.');
const client = createClient(`https://${project}.supabase.co`, serverKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});
const { data: buckets, error: bucketListError } = await client.storage.listBuckets();
if (bucketListError) throw new Error(`DEV Storage bucket lookup failed: ${bucketListError.message}`);
const existingBucket = buckets.find(bucket => bucket.id === bucketName);
if (existingBucket && !existingBucket.public) throw new Error('Existing email asset bucket is private; no Auth change made.');
if (!existingBucket) {
  const { error } = await client.storage.createBucket(bucketName, {
    public: true, allowedMimeTypes: ['image/png'], fileSizeLimit: 200_000,
  });
  if (error) throw new Error(`DEV email asset bucket creation failed: ${error.message}`);
}
let imageResponse = await fetch(imageUrl, { redirect: 'error', cache: 'no-store', signal: AbortSignal.timeout(15_000) });
const missingImage = !imageResponse.ok && [400, 404].includes(imageResponse.status)
  && (await imageResponse.clone().json().catch(() => ({}))).code === 'NoSuchKey';
if (missingImage) {
  const { error } = await client.storage.from(bucketName).upload(imageName, image, {
    contentType: 'image/png', cacheControl: '31536000', upsert: false,
  });
  if (error) throw new Error(`DEV email artwork upload failed: ${error.message}`);
  imageResponse = await fetch(imageUrl, { redirect: 'error', cache: 'no-store', signal: AbortSignal.timeout(15_000) });
}
if (!imageResponse.ok || !imageResponse.headers.get('content-type')?.startsWith('image/png')) {
  throw new Error('Original brand PNG is not publicly available in DEV Storage; no Auth change made.');
}
if (sha256(Buffer.from(await imageResponse.arrayBuffer())) !== expectedImageSha) {
  throw new Error('Public brand PNG differs from the reviewed original; no Auth change made.');
}

const changed = Object.fromEntries(Object.entries(patch).filter(([key, value]) => before[key] !== value));
if (Object.keys(changed).length) await authConfig('PATCH', changed);
let unconfirmed = Object.keys(patch);
for (let attempt = 0; attempt < 6 && unconfirmed.length; attempt++) {
  if (attempt) await new Promise(resolve => setTimeout(resolve, 1_000));
  const after = await authConfig('GET');
  unconfirmed = Object.keys(patch).filter(key => after[key] !== patch[key]);
}
if (unconfirmed.length) throw new Error(`DEV readback mismatch for ${unconfirmed.join(', ')}; backup: ${backupPath}`);
console.log(`DEV ${project}: ${Object.keys(changed).length}/26 email fields changed and 26/26 read back; template-only backup: ${backupPath}`);
