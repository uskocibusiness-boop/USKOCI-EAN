'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');

const root = path.resolve(__dirname, '..');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const accountId = id(1), applicationId = id(2);
const command = { prijavaId: applicationId, potrebaRevizija: 3, prijavaVerzija: 2,
  clientRequestId: 'withdraw-receipt-test-one' };

function harness(response) {
  const session = { user: { id: accountId }, accountRevision: 1 };
  const calls = [];
  const wire = { rpc(name, args) {
    calls.push({ name, args });
    const request = Promise.resolve().then(() => typeof response === 'function' ? response(session) : response);
    return Object.assign(request, { abortSignal() { return request; } });
  } };
  const stubs = {
    'src/data/supabaseClient.ts': { supabaseKlijent: () => wire },
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/lib/novac.ts': { novac: () => '' },
    'src/lib/calendarTime.ts': { calendarInstant: () => null },
    'src/lib/dogovorenoVreme.ts': { dogovorenoVreme: () => '' },
    'src/lib/location.ts': { podrucjeTekst: () => '' },
    'src/lib/market.ts': { timeZone: () => true },
    'src/data/needDetailPresentation.ts': { needScheduleText: () => '' },
    'src/data/ownApplicationsPage.ts': { decodeOwnApplicationsPage: () => null, isOwnApplicationsPageRequest: () => true },
  };
  const cache = new Map();
  function load(relative) {
    if (stubs[relative]) return stubs[relative];
    if (cache.has(relative)) return cache.get(relative).exports;
    const filename = path.join(root, relative), module = { exports: {} };
    cache.set(relative, module);
    const compiled = ts.transpileModule(fs.readFileSync(filename, 'utf8'), { fileName: filename,
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } });
    new Function('require', 'module', 'exports', compiled.outputText)((specifier) => {
      if (!specifier.startsWith('.')) return require(specifier);
      const base = path.resolve(path.dirname(filename), specifier);
      const resolved = ['.ts', '.tsx', '.js'].map(suffix => base + suffix).find(candidate => fs.existsSync(candidate));
      assert.ok(resolved, `${relative}: ${specifier}`);
      return load(path.relative(root, resolved).replaceAll(path.sep, '/'));
    }, module, module.exports);
    return module.exports;
  }
  return { service: load('src/data/applicationClientService.ts').applicationClientService, session, calls };
}
const receipt = overrides => ({ responseId: applicationId, status: 'WITHDRAWN', version: 2,
  authoritative: true, ...overrides });

test('withdrawal accepts only the authoritative receipt for the requested application', async () => {
  const good = harness({ data: receipt(), error: null });
  assert.deepEqual(await good.service.povuciPrijavu(command),
    { ok: true, podatak: { stanje: 'WITHDRAWN', verzija: 2 } });
  assert.equal(good.calls[0].name, 'rpc_withdraw_response');
  assert.equal(good.calls[0].args.p_response_id, applicationId);
  for (const invalid of [receipt({ responseId: id(9) }), receipt({ authoritative: false }),
    receipt({ version: null }), receipt({ status: 'SELECTED' })]) {
    const h = harness({ data: invalid, error: null });
    assert.equal((await h.service.povuciPrijavu(command)).ok, false);
  }
});

test('withdrawal result is retired when the account changes during the request', async () => {
  const h = harness(session => {
    session.accountRevision += 1;
    return { data: receipt(), error: null };
  });
  const result = await h.service.povuciPrijavu(command);
  assert.equal(result.ok, false);
  assert.equal(result.kod, 'AUTH_ACCOUNT_CHANGED');
});

test('ambiguous transport failure is not a confirmed withdrawal', async () => {
  const h = harness({ data: null, error: { message: 'fetch failed' } });
  const result = await h.service.povuciPrijavu(command);
  assert.equal(result.ok, false);
  assert.equal(result.kod, 'WITHDRAW_RESPONSE_UNCONFIRMED');
});
