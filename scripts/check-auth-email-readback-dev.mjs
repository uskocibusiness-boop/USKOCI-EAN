// Read-only DEV Auth template comparison. Prints no credentials or email bodies.
import { readFile } from 'node:fs/promises';

const project = 'leqcwgzvjsxugfgzdmth';
const token = process.env.SUPABASE_ACCESS_TOKEN;
if (!token) throw new Error('SUPABASE_ACCESS_TOKEN is required');
const response = await fetch(`https://api.supabase.com/v1/projects/${project}/config/auth`, {
  headers: { Authorization: `Bearer ${token}` }, redirect: 'error', cache: 'no-store', signal: AbortSignal.timeout(15_000),
});
if (!response.ok) throw new Error(`Auth config GET failed: HTTP ${response.status}`);
const current = await response.json();
const root = new URL('../supabase/email-templates/', import.meta.url);
const manifest = JSON.parse(await readFile(new URL('manifest.json', root), 'utf8'));
const imageUrl = `https://${project}.supabase.co/storage/v1/object/public/uskoci-email/uskoci-auth-header.png`;
let matches = 0;
let unchanged = 0;
const backupFile = process.env.USKOCI_AUTH_BACKUP_PATH;
const before = backupFile ? JSON.parse(await readFile(backupFile, 'utf8')).fields : {};
for (const [key, value] of Object.entries(manifest)) {
  const expected = key.startsWith('mailer_subjects_') ? value
    : (await readFile(new URL(value, root), 'utf8')).replace('__USKOCI_EMAIL_HEADER_URL__', imageUrl);
  if (current[key] === expected) matches++;
  if (current[key] === before[key]) unchanged++;
}
const name = 'mailer_subjects_confirmation';
const bodyName = 'mailer_templates_confirmation_content';
console.log(JSON.stringify({
  project, expectedFields: Object.keys(manifest).length, matches, unchanged,
  confirmationSubject: current[name],
  confirmationBodyLength: current[bodyName]?.length,
  confirmationBodyHasStorageImage: current[bodyName]?.includes(imageUrl),
}));
