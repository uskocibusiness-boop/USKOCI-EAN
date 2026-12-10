'use strict';
// WI-51: "Sve za mene" on Početna opens Zadaci with "Za mene" already on, through a one-shot in-memory intent that belongs to one
// account and revision (never a route parameter), and one name, "Za mene", on both screens (O-05).
const { test, mock } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { createHarness } = require('./ux-component-harness.cjs');
const read = f => fs.readFileSync(path.join(__dirname, '..', f), 'utf8');
const store = () => createHarness().load('src/store/forMeIntent.ts');

test('the intent is taken once, only by the account and revision that asked, and only soon after the ask', () => {
  mock.timers.enable({ apis: ['Date'], now: 1_000_000 });
  try {
    const s = store();
    s.askForMe('acc-1', 3);
    const token = s.takeForMe('acc-1', 3);
    assert.match(token, /^for-me:\d+$/);
    assert.equal(s.takeForMe('acc-1', 3), null, 'taken once');
    s.askForMe('acc-1', 3);
    assert.equal(s.takeForMe('acc-2', 3), null, 'another account never gets it');
    assert.equal(s.takeForMe('acc-1', 3), null, 'and the foreign take dropped it');
    s.askForMe('acc-1', 3);
    assert.equal(s.takeForMe('acc-1', 4), null, 'a new revision of the account does not get it');
    s.askForMe('acc-1', 3);
    mock.timers.tick(s.FOR_ME_INTENT_MS);
    assert.equal(s.takeForMe('acc-1', 3), null, 'an ask nobody took in time is forgotten');
    s.askForMe(null, 0);
    assert.equal(s.takeForMe(null, 0), null, 'no account, no intent');
  } finally { mock.timers.reset(); }
});

test('Početna asks and navigates; Zadaci takes it on focus and turns the switch on in an open screen', () => {
  const home = read('src/app/(app)/index.tsx'), pres = read('src/ui/home/HomePresentation.tsx');
  assert.match(home, /onForMe=\{FOR_ME_SWITCH_EXISTS \? \(\) => navigate\(\(\) => \{ askForMe\(sesijaSada\(\)\.user\?\.id, sesijaSada\(\)\.accountRevision\); router\.navigate\('\/zadaci'\); \}\) : undefined\}/);
  assert.match(pres, /<Section title="Za mene"\s+action=\{p\.onForMe \? \{ label: 'Sve za mene', onPress: p\.onForMe \} : \{ label: 'Svi zadaci', onPress: p\.onEarn \}\}>/);
  const route = read('src/ui/v2/discovery/DiscoveryV1Route.tsx');
  const enter = route.slice(route.indexOf('const enter = () =>'), route.indexOf('const leave = () =>'));
  assert.match(enter, /takeForMe\(sesijaSada\(\)\.user\?\.id, sesijaSada\(\)\.accountRevision\)/);
  assert.match(enter, /setView\(current => \(\{ \.\.\.current, forMe: true \}\)\); setForMeRequest\(asked\);/);
  assert.doesNotMatch(route, /useLocalSearchParams|useGlobalSearchParams/, 'never a route parameter');
  const screen = read('src/ui/v2/discovery/DiscoveryV1Screen.tsx');
  const effect = screen.slice(screen.indexOf('const forMeRequest = props.forMeAvailable'), screen.indexOf('}, [forMeRequest, shownView, coordinator, execute, live, visit]'));
  assert.match(effect, /if \(!forMeRequest \|\| !shownView \|\| !live\(\)\) return;/);
  assert.match(effect, /if \(shownView\.forMe\) \{ forMeHandledRef\.current\?\.\(forMeRequest\); return; \}/);
  assert.match(effect, /void execute\(\(\) => coordinator\.updateView\(\{ \.\.\.shownView, forMe: true \}\)\)\.then\(\(\) => \{/);
  assert.match(effect, /forMeHandledRef\.current\?\.\(forMeRequest\)/);
  assert.match(screen, /const requestedView = forMeRequest && !shownView\?\.forMe\s+\? \{ \.\.\.\(askedShown \?\? state\.screen\.view\), forMe: true \} : askedShown;/);
});

test('O-05: the capsule and the help text say "Za mene", the same as Početna', () => {
  assert.match(read('src/ui/v2/discovery/DiscoveryChipRow.tsx'), /export const FOR_ME = 'Za mene';/);
  assert.match(read('src/ui/home/HowItWorks.tsx'), /U prikazu „Za mene“/);
});
