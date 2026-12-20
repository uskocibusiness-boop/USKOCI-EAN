// Standalone integration check. Launch through stack.py test only.
// Runtime credentials are read from an anonymous pipe, never from product files.
import { readFileSync } from 'node:fs';
import { randomUUID, randomBytes } from 'node:crypto';
import { createClient } from '@supabase/supabase-js';

const api = 'http://127.0.0.1:57521';
const mail = 'http://127.0.0.1:57524';
const settings = JSON.parse(readFileSync(0, 'utf8'));
if (settings.url !== api || settings.mail !== mail) process.exit(2);
const auth = { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false };
const regular = createClient(api, settings.publishable, { auth });
const admin = createClient(api, settings.admin, { auth });
const guest = createClient(api, settings.publishable, { auth });
const id = randomUUID();
const address = 'local-proof-' + id + '@uskoci.test';
const secondary = 'link-' + id + '@uskoci.test';
const redirect = 'uskoci-integral://auth';
const messages = new Set();
const passed = [];
let stage;
let account;
let linkAccount;
const requireOk = (condition) => {
  if (!condition) throw Error('check failed');
};
const accept = () => passed.push(stage);
const localFetch = (url, options = {}) => {
  requireOk([mail, api].includes(new URL(url).origin));
  return fetch(url, { ...options, redirect: 'error', signal: AbortSignal.timeout(12000) });
};

async function waitMail(language, title, isCode = true, to = address) {
  for (let retry = 0; retry < 32; retry += 1) {
    const page = await localFetch(mail + '/api/v1/search?query=' + encodeURIComponent('to:' + to));
    requireOk(page.ok);
    for (const m of (await page.json()).messages) {
      if (!m.To.some((entry) => entry.Address === to) || messages.has(m.ID)) continue;
      messages.add(m.ID);
      const single = await localFetch(mail + '/api/v1/message/' + encodeURIComponent(m.ID));
      requireOk(single.ok);
      const data = await single.json();
      const html = data.HTML ?? '';
      const code = html.match(/<strong>([0-9]{6})<\/strong>/u);
      requireOk(html.includes('https://uskoci.rs/brand/apple_touch_icon_180.png'));
      requireOk(html.includes('lang="' + language + '"') && html.includes(title));
      requireOk(data.Subject.includes('USKOČI') && data.Subject.includes(title));
      requireOk(!data.Subject.includes('{{') && !html.includes('{{') && !html.includes(to));
      requireOk(!/<script|<iframe/i.test(html));
      const links = [...html.matchAll(/<a\s+href="([^"]+)"/giu)];
      requireOk(links.length === (title === 'Verify your email' ? 1 : 0));
      if (links.length) {
        const target = new URL(links[0][1].replaceAll('&amp;', '&'));
        requireOk(target.origin === api && target.pathname === '/auth/v1/verify' &&
          target.searchParams.get('type') === 'signup' && target.searchParams.get('redirect_to') === redirect);
        if (to === secondary) return { target, code: code?.[1] };
      }
      if (!isCode) {
        requireOk(!code);
        return;
      }
      requireOk(code && !data.Subject.includes(code[1]));
      return code[1];
    }
    await new Promise((resolve) => setTimeout(resolve, 350));
  }
  throw Error('message not ready');
}

async function verifyButton() {
  stage = 'signup_link';
  const client = createClient(api, settings.publishable, { auth: { ...auth, flowType:'pkce' } });
  const signed = await client.auth.signUp({ email: secondary, password: randomBytes(24).toString('base64url'),
    options: { data: { language:'en' }, emailRedirectTo:redirect } });
  requireOk(!signed.error && signed.data.user?.email === secondary);
  linkAccount = signed.data.user.id;
  const { target, code } = await waitMail('en','Verify your email',true,secondary);
  requireOk(code && !signed.data.session);
  const click = await fetch(target, { redirect:'manual', signal:AbortSignal.timeout(12000) });
  const location = click.headers.get('location');
  requireOk([302,303].includes(click.status) && location?.startsWith(redirect+'?code='));
  const { confirmationCode } = await import('../../src/auth/confirmation.ts');
  const value = confirmationCode(location,'local');
  requireOk(value);
  const exchanged = await client.auth.exchangeCodeForSession(value);
  requireOk(exchanged.data.session && exchanged.data.user?.id === linkAccount);
  accept();
  stage = 'signup_single_use';
  const reused = await guest.auth.verifyOtp({ email: secondary, token:code, type:'signup' });
  requireOk(reused.error && !reused.data.session);
  accept();
}

async function verifyAuth() {
  const first = randomBytes(24).toString('base64url');
  const second = randomBytes(24).toString('base64url');
  stage = 'signup';
  const signed = await regular.auth.signUp({ email: address, password: first, options: { data: { language: 'en' }, emailRedirectTo: redirect } });
  requireOk(!signed.error && signed.data.user?.email === address);
  account = signed.data.user.id;
  requireOk(!signed.data.session);
  accept();
  stage = 'unconfirmed_login_rejected';
  const denied = await regular.auth.signInWithPassword({ email: address, password: first });
  requireOk(denied.error?.code === 'email_not_confirmed' && !denied.data.session);
  accept();
  stage = 'signup_otp';
  const activated = await regular.auth.verifyOtp({ email: address, token: await waitMail('en', 'Verify your email'), type: 'signup' });
  requireOk(activated.data.session && activated.data.user?.id === account);
  requireOk((await regular.auth.getUser()).data.user?.id === account);
  accept();
  stage = 'signed_rest';
  const result = await localFetch(api + '/rest/v1/', {
    headers: { apikey: settings.publishable, Authorization: 'Bearer ' + activated.data.session.access_token },
  });
  requireOk(result.ok);
  await result.arrayBuffer();
  accept();
  stage = 'language_change';
  requireOk(!(await regular.auth.updateUser({ data: { language: 'sr-Cyrl' } })).error);
  accept();
  stage = 'recovery_otp';
  await new Promise((resolve) => setTimeout(resolve, 2200));
  requireOk(!(await regular.auth.resetPasswordForEmail(address)).error);
  const recovered = await regular.auth.verifyOtp({ email: address, token: await waitMail('sr-Cyrl', 'Опоравак лозинке'), type: 'recovery' });
  requireOk(recovered.data.user?.id === account);
  accept();
  stage = 'password_change';
  requireOk(!(await regular.auth.updateUser({ password: second })).error);
  await waitMail('sr-Cyrl', 'Ваша лозинка је промењена', false);
  const old = await regular.auth.signInWithPassword({ email: address, password: first });
  requireOk(old.error?.code === 'invalid_credentials' && !old.data.session);
  const current = await regular.auth.signInWithPassword({ email: address, password: second });
  requireOk(current.data.user?.id === account);
  accept();
  stage = 'current_password_required';
  const third = randomBytes(24).toString('base64url');
  const omitted = await regular.auth.updateUser({ password: third });
  requireOk(omitted.error?.code === 'current_password_required');
  const wrong = await regular.auth.updateUser({ password: third, current_password: first });
  requireOk(wrong.error?.code === 'current_password_invalid');
  const updated = await regular.auth.updateUser({ password: third, current_password: second });
  requireOk(updated.data.user?.id === account && !updated.error);
  await waitMail('sr-Cyrl', 'Ваша лозинка је промењена', false);
  accept();
  stage = 'refresh_logout';
  requireOk((await regular.auth.refreshSession()).data.user?.id === account);
  requireOk(!(await regular.auth.signOut()).error);
  accept();
}

async function testRealtime() {
  stage = 'realtime_broadcast';
  const channel = guest.channel('local-proof-' + id, { config: { broadcast: { self: true, ack: true } } });
  let timer;
  try {
    const event = new Promise((resolve, reject) => {
      timer = setTimeout(reject, 20000);
      let echo = false;
      let acknowledged = false;
      function finish() {
        if (echo && acknowledged) resolve();
      }
      channel.on('broadcast', { event: 'ping' }, ({ payload }) => {
        echo = payload?.id === id;
        finish();
      }).subscribe(async (state) => {
        if (state === 'SUBSCRIBED') {
          try {
            acknowledged = await channel.send({ type: 'broadcast', event: 'ping', payload: { id } }) === 'ok';
            finish();
          } catch {
            reject();
          }
        } else if (state === 'TIMED_OUT' || state === 'CHANNEL_ERROR') reject();
      });
    });
    await event;
    accept();
  } finally {
    clearTimeout(timer);
    await guest.removeChannel(channel);
    guest.realtime.disconnect();
  }
}

async function testStorage() {
  stage = 'private_bucket';
  const bucket = 'local-proof-' + id;
  const path = 'sample.txt';
  const data = new TextEncoder().encode(id);
  const created = await admin.storage.createBucket(bucket, {
    public: false, fileSizeLimit: 1024, allowedMimeTypes: ['text/plain'],
  });
  requireOk(!created.error);
  let uploaded = false;
  try {
    const write = await admin.storage.from(bucket).upload(path, data, { contentType: 'text/plain' });
    requireOk(!write.error);
    uploaded = true;
    accept();
    stage = 'guest_download_rejected';
    const denied = await guest.storage.from(bucket).download(path);
    requireOk(denied.error && !denied.data);
    accept();
    stage = 'signed_download';
    const signed = await admin.storage.from(bucket).createSignedUrl(path, 60);
    requireOk(!signed.error);
    const download = await localFetch(signed.data.signedUrl);
    requireOk(download.ok && await download.text() === id);
    accept();
  } finally {
    if (uploaded) requireOk(!(await admin.storage.from(bucket).remove([path])).error);
    requireOk(!(await admin.storage.deleteBucket(bucket)).error);
  }
}

let failure;
try {
  await verifyAuth();
  await verifyButton();
  await testRealtime();
  await testStorage();
} catch {
  failure = stage || 'local_test';
} finally {
  try {
    if (linkAccount) {
      const result = await admin.auth.admin.getUserById(linkAccount);
      requireOk(result.data.user?.email === secondary);
      requireOk(!(await admin.auth.admin.deleteUser(linkAccount)).error);
    }
    if (account) {
      const result = await admin.auth.admin.getUserById(account);
      requireOk(result.data.user?.email === address);
      requireOk(!(await admin.auth.admin.deleteUser(account)).error);
    }
    if (messages.size) {
      const empty = await localFetch(mail + '/api/v1/messages', {
        method: 'DELETE',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ IDs: [...messages] }),
      });
      requireOk(empty.ok);
    }
    passed.push('cleanup_auth_mail');
  } catch {
    failure = 'cleanup_auth_mail';
  }
}
process.stdout.write(JSON.stringify({ passed, failure }));
process.exitCode = failure ? 1 : 0;
