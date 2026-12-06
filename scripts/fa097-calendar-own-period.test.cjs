'use strict';
// WI-52 / FA-097, FA-071: my own marked time of a Dogovor joins the schedule. It says the side its Dogovor says (not always
// "Uskačete"), is not drawn as a confirmed term once its Dogovor has closed, and a failed read of these times is said on screen and
// read again by "Pokušajte ponovo" instead of looking like "no term".
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { createHarness } = require('./ux-component-harness.cjs');

const agenda = () => createHarness().load('src/ui/calendar/agenda.ts');
const ev = (id, own) => ({ eventId: `${own ? 'period:' : ''}${id}`, agreementId: id, agreementVersion: 1,
  startsAt: '2026-12-10T10:00:00Z', endsAt: '2026-12-10T12:00:00Z', agreementStatus: 'CONFIRMED', source: 'AGREEMENT' });
const dogovor = (id, side, stanje) => ({ id, verzija: 1, stanje, naslov: 'Selidba', rezim: 'NA_LOKACIJI', putanjaTekst: 'Novi Sad',
  cena: { prikaz: '' }, ucesnici: [{ viSte: true, uloga: side, ime: 'Ja' }, { viSte: false, uloga: side === 'narucilac' ? 'uskocer' : 'narucilac', ime: 'Ana' }] });
const items = (events, agreements) => agenda().agendaItems({ events, agreements, from: '2026-12-07', to: '2026-12-14' });

test('FA-097: my own marked time on my own task says "Vaš zadatak", a schedule event stays "Uskačete"', () => {
  const [own] = items([ev('a1', true)], [dogovor('a1', 'narucilac', 'CONFIRMED')]);
  assert.equal(own.role, 'Vaš zadatak');
  const [work] = items([ev('a2', false)], [dogovor('a2', 'uskocer', 'CONFIRMED')]);
  assert.equal(work.role, 'Uskačete');
});

test('FA-097: a marked time of a closed Dogovor is not a confirmed term; of an unknown one it names no side', () => {
  const closed = items([ev('a1', true)], [dogovor('a1', 'narucilac', 'CANCELLED')]);
  assert.equal(closed.some(item => item.key === 'event:period:a1'), false);
  const [unknown] = items([ev('a3', true)], null);
  assert.equal(unknown.role, null);
  assert.notEqual(unknown.fallbackTitle, 'Potvrđen Dogovor');
});

test('FA-071: the route reads the marked times again on retry and tells the screen when they failed', () => {
  const route = fs.readFileSync(path.join(__dirname, '..', 'src/app/(app)/raspored.tsx'), 'utf8');
  assert.match(route, /const retry = \(\) => \{[^}]*periods\.refresh/);
  assert.match(route, /periodsFailed=\{periodsFailed\}/);
  const screen = fs.readFileSync(path.join(__dirname, '..', 'src/ui/calendar/AgendaScreen.tsx'), 'utf8');
  assert.match(screen, /Vaša označena vremena trenutno nisu učitana\./);
});
