'use strict';
// WI-52: the app addresses people with Vi/Vam/Vas. Every string literal and JSX text in src/ is read; a second-person
// singular verb, a Ti imperative that opens a sentence, or ti/tebe/tvoj fails the test. The two primary actions keep
// their exact owner-approved words ("Objavi zadatak", "Uskoči i zaradi"). Exceptions are only tables that must keep
// matching words a server or an older build already sent (push titles, inbox destinations, task relation labels).
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const ROOT = path.resolve(__dirname, '..');

// Files (and, where given, the one line) whose Ti words are matched against text the app receives, never shown as its own.
const RECEIVED_TEXT = [
  { file: 'src/ui/notifications/publicInboxCopy.ts' },            // exact push title/body pairs of earlier server versions
  { file: 'src/ui/notifications/inboxCopy.ts' },                  // inbox destination labels of earlier server versions
  { file: 'src/ui/v2/discovery/TaskRecordBody.tsx', includes: 'const MARK_WORDS' },
  { file: 'src/data/homeSnapshot.ts', includes: "roleLabel: 'Tvoj zadatak'" },
  { file: 'src/ui/v2/IntakePresentation.tsx', includes: 'Otvorite pregled zadatka. Tamo možeš' },
  { file: 'src/ui/v2/IntakePresentation.tsx', includes: 'Otvorite pregled zadatka. Tamo proveri' },
];
const KEEP = new Set(['Objavi zadatak', 'Uskoči i zaradi']);
// Words that end like a Ti verb but are not one (nouns, names, the owner-approved relation words of a received label).
const NOT_A_VERB = new Set(['Uskačeš', 'Tražiš', 'miš', 'Miš', 'beleš', 'keš', 'Keš', 'kiš', 'Kiš']);
const IMPERATIVES = ['Proveri', 'Pokušaj', 'Probaj', 'Osveži', 'Otvori', 'Izaberi', 'Odaberi', 'Upiši', 'Unesi', 'Pošalji', 'Sačekaj',
  'Započni', 'Dodaj', 'Vrati', 'Pogledaj', 'Ponovi', 'Učitaj', 'Sačuvaj', 'Obriši', 'Zatvori', 'Nastavi', 'Dodirni', 'Reci', 'Opiši',
  'Potvrdi', 'Odustani', 'Pregledaj', 'Izmeni', 'Promeni', 'Podesi', 'Preuzmi', 'Pronađi', 'Dopuni', 'Ukloni', 'Odbaci', 'Završi',
  'Otkaži', 'Označi', 'Pomeri', 'Skrati', 'Koristi', 'Izađi', 'Pripremi', 'Sastavi', 'Preskoči', 'Prikaži', 'Pročitaj', 'Napusti', 'Uvećaj'];
const TI = new RegExp(`(?<!\\p{L})(si|ti|tebi|tebe|tvoj\\p{L}*|\\p{L}{2,}(?:aš|iš|eš|ćeš))(?!\\p{L})`, 'u');
const OPENING = new RegExp(`(?:^|[.!?:„]\\s*)(?:Ponovo\\s+|Najpre\\s+|Prvo\\s+)?(${IMPERATIVES.join('|')})(?!\\p{L})`, 'iu');

function literals(line) {
  const out = [];
  for (const m of line.matchAll(/'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)"|`((?:[^`\\]|\\.)*)`|>([^<>{}=]+)</g)) {
    const text = m[1] ?? m[2] ?? m[3] ?? m[4];
    if (text && /\p{L}/u.test(text) && !/^[@./\w-]+$/.test(text)) out.push(text);
  }
  return out;
}
function sourceFiles(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
    const full = path.join(dir, entry.name);
    return entry.isDirectory() ? sourceFiles(full) : /\.tsx?$/.test(entry.name) ? [full] : [];
  });
}
function received(file, line) {
  return RECEIVED_TEXT.some(rule => rule.file === file && (!rule.includes || line.includes(rule.includes)));
}

function findings(files) {
  const found = [];
  for (const full of files) {
    const file = path.relative(ROOT, full).split(path.sep).join('/');
    fs.readFileSync(full, 'utf8').split('\n').forEach((line, index) => {
      const code = line.trim();
      if (code.startsWith('//') || code.startsWith('*') || code.startsWith('/*') || received(file, line)) return;
      for (const text of literals(line)) {
        if (KEEP.has(text.trim())) continue;
        // A Ti imperative is a word of its own (a label) or opens a sentence; "da se prijavi" is the third person and stays.
        const opening = text.match(OPENING);
        const ti = /\s/.test(text.trim()) ? text.match(TI) : null;
        const word = ti && !NOT_A_VERB.has(ti[1]) ? ti[1] : opening ? opening[1] : null;
        if (word) found.push(`${file}:${index + 1} [${word}] ${text.slice(0, 120)}`);
      }
    });
  }
  return found;
}

test('WI-52: no string the app shows addresses the person with ti', () => {
  assert.deepEqual(findings(sourceFiles(path.join(ROOT, 'src'))), []);
});

test('WI-52: the detector still finds a Ti sentence, a Ti label and a Ti possessive (negative control)', () => {
  const dir = fs.mkdtempSync(path.join(require('node:os').tmpdir(), 'wi52-'));
  const probe = path.join(dir, 'Probe.tsx');
  fs.writeFileSync(probe, [
    "const a = 'Ne znamo da li je poslato. Proveri vezu.';",
    "const b = <T>Možeš da nastaviš kasnije.</T>;",
    "const c = { label: 'Sačuvaj' };",
    "const d = 'Prijava na tvoj zadatak';",
    "const e = 'Problem više ne može da se prijavi.';",
    "const f = 'Objavi zadatak';",
  ].join('\n'));
  const found = findings([probe]).map(line => line.replace(/^.*?\[/, '['));
  fs.rmSync(dir, { recursive: true, force: true });
  assert.equal(found.length, 4, found.join('\n'));
  assert.ok(found[0].startsWith('[Proveri]') && found[1].startsWith('[Možeš]') && found[2].startsWith('[Sačuvaj]') && found[3].startsWith('[tvoj]'));
});

test('WI-52: the two primary actions keep their exact words', () => {
  const all = sourceFiles(path.join(ROOT, 'src')).map(file => fs.readFileSync(file, 'utf8')).join('\n');
  for (const words of KEEP) assert.ok(all.includes(`'${words}'`) || all.includes(`"${words}"`) || all.includes(`>${words}<`), words);
});
