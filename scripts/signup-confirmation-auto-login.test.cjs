'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');

function load(relative, imports = {}) {
  const filename = path.join(__dirname, '..', relative);
  const source = fs.readFileSync(filename, 'utf8');
  const output = ts.transpileModule(source, {
    fileName: filename,
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
  }).outputText;
  const exports = {};
  vm.runInNewContext(output, {
    exports, require: name => {
      if (!(name in imports)) throw new Error(`Unexpected import: ${name}`);
      return imports[name];
    }, URL, URLSearchParams, queueMicrotask,
  }, { filename });
  return exports;
}

const parser = load('src/data/signupConfirmationReturn.ts');
const redirect = 'uskociapp://auth?form=login';
const valid = `${redirect}#access_token=access&refresh_token=refresh&token_type=bearer&type=signup`;

test('only the exact signup callback yields transient session tokens', () => {
  const accepted = parser.parseSignupReturn(valid, redirect);
  assert.equal(accepted.kind, 'RETURNED');
  assert.equal(accepted.tokens.access_token, 'access');
  assert.equal(accepted.tokens.refresh_token, 'refresh');
  for (const link of [
    valid.replace('form=login', 'form=recovery'),
    valid.replace('type=signup', 'type=recovery'),
    `${valid}&access_token=other`,
    `${redirect}#error=access_denied&error_code=bad`,
  ]) {
    const rejected = parser.parseSignupReturn(link, redirect);
    assert.equal(rejected.kind, 'INVALID_LINK');
    assert.equal(rejected.tokens, null);
  }
});

test('confirmation credentials are handed over once and cleared on replacement', () => {
  const intent = load('src/store/signupConfirmationIntent.ts').signupConfirmationIntent;
  intent.publish('RETURNED', { access_token: 'first', refresh_token: 'first-refresh' });
  const first = intent.snapshot();
  assert.equal('tokens' in first, false);
  assert.equal(intent.takeTokens(first.id)?.access_token, 'first');
  assert.equal(intent.takeTokens(first.id), null);
  intent.publish('RETURNED', { access_token: 'second', refresh_token: 'second-refresh' });
  const second = intent.snapshot();
  intent.clear(second.id);
  assert.equal(intent.takeTokens(second.id), null);
});

function serviceFixture(options = {}) {
  const calls = [];
  const account = { isLoaded: true, user: null, accountRevision: 1 };
  const auth = {
    async getUser(jwt) {
      calls.push(['verify', jwt]);
      if (options.changeAccount) account.user = { id: 'other' };
      return { data: { user: options.unconfirmed ? { id: 'confirmed', email_confirmed_at: null }
        : { id: 'confirmed', email_confirmed_at: '2026-11-29T00:00:00Z' } }, error: null };
    },
    async setSession(tokens) {
      calls.push(['adopt', tokens.access_token]);
      return { data: { session: { user: { id: 'confirmed' } } }, error: null };
    },
  };
  const service = load('src/data/signupConfirmationClientService.ts', {
    './supabaseClient': { supabaseKlijent: () => ({ auth }),
      createSignInTransport: () => ({ auth: { async setSession(tokens) {
        const verified = await auth.getUser(tokens.access_token);
        return { data: { session: { ...tokens, user: verified.data.user } }, error: verified.error };
      } }, dispose() {} }),
      beginAuthSessionAdmission: current => ({ assertCurrent() { assert.equal(current(), true); },
        async adopt(main, value) { assert.equal(current(), true); return main.setSession(value); }, release() {} }) },
    '../store/sesija': { sesijaSada: () => account },
  });
  return { service, calls, account };
}

test('verified confirmation adopts exactly that account without asking for the password', async () => {
  const f = serviceFixture();
  await f.service.completeSignupConfirmation({ access_token: 'access', refresh_token: 'refresh' }, () => true);
  assert.deepEqual(f.calls, [['verify', 'access'], ['adopt', 'access']]);
});

test('unconfirmed, changed-account, and inactive callbacks cannot adopt a session', async () => {
  for (const options of [{ unconfirmed: true }, { changeAccount: true }]) {
    const f = serviceFixture(options);
    await assert.rejects(f.service.completeSignupConfirmation({ access_token: 'access', refresh_token: 'refresh' }, () => true));
    assert.deepEqual(f.calls.map(call => call[0]), ['verify']);
  }
  const inactive = serviceFixture();
  await assert.rejects(inactive.service.completeSignupConfirmation({ access_token: 'access', refresh_token: 'refresh' }, () => false));
  assert.equal(inactive.calls.length, 0);
  const signedIn = serviceFixture();
  signedIn.account.user = { id: 'other' };
  await assert.rejects(signedIn.service.completeSignupConfirmation({ access_token: 'access', refresh_token: 'refresh' }, () => true));
  assert.equal(signedIn.calls.length, 0);
});
