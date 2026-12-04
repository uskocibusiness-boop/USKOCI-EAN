// WI-33: RESPONSE_NOT_SELECTED is emitted only when a requester declines an application (rpc_decline_response); the push
// must not claim that another person was chosen. The app accepts the new pair before the server sends it.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import ts from 'typescript';
import vm from 'node:vm';
import { notificationPushCopy, PUSH_EVENT_TYPES } from '../supabase/functions/_shared/pushNotificationCopy.mjs';

const src = fs.readFileSync(new URL('../src/ui/notifications/publicInboxCopy.ts', import.meta.url), 'utf8');
const sandbox = { exports: {}, require: () => ({ publicPushTarget: () => null }) };
vm.runInNewContext(ts.transpileModule(src, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS } }).outputText, sandbox);
const { isPublicInboxCopy } = sandbox.exports;

test('a declined application is reported as not selected, without claiming that someone else was chosen', () => {
  const copy = notificationPushCopy('RESPONSE_NOT_SELECTED');
  assert.deepEqual({ ...copy }, { title: 'Prijava nije izabrana', body: 'Vaša prijava za ovaj zadatak nije izabrana.' });
  assert.doesNotMatch(copy.title + copy.body, /druga osoba|popunjen/);
});

test('the app recognises every pair the server sends, and still recognises the old pair for pushes already delivered', () => {
  for (const type of PUSH_EVENT_TYPES) {
    const { title, body } = notificationPushCopy(type);
    assert.equal(isPublicInboxCopy(title, body), true, type);
  }
  assert.equal(isPublicInboxCopy('Prijava je završena', 'Za ovaj zadatak je izabrana druga osoba.'), true);
});
