const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

// Owner decision 22.11.2026: the Agreements screen is a clean list; "Čeka Vas" is a filter, never a section heading.
const src = fs.readFileSync(path.join(__dirname, '..', 'src/ui/v2/AgreementCollectionPresentation.tsx'), 'utf8');

test('the active list draws no "Čeka Vas" heading; waiting items stay on top in server order', () => {
  assert.match(src, /upcoming && upcomingStarted \|\| group\.key === 'waiting' \? \[\]/);
  assert.doesNotMatch(src, /group\.key === 'waiting' \? stale/);
});

test('"Čeka Vas" preserves the existing active-only authority and does not invent a second section', () => {
  // V17 moves choices into the draft panel; mounted tests cover Apply and dismissal. The authoritative active-only filter is unchanged.
  assert.match(src, /const filtering = section === 'active' && confirmationOnly/);
  assert.match(src, /!filtering \|\| task\.items\.some\(item => agreementAttention\(item\) !== null\)/);
  assert.match(src, /help="Dogovori koji čekaju Vašu potvrdu\."/);
});
