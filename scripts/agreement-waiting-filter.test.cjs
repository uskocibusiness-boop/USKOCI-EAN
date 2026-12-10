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

test('"Čeka Vas" is the filter chip and covers every action that waits for me', () => {
  // The rendered filter is the "Čeka Vas" capsule (WI-60: the older chip JSX was never rendered and was removed).
  assert.match(src, /\{ key: 'waiting', label: 'Čeka Vas', selected: section === 'active' && confirmationOnly,\s*onPress: \(\) => \{ props\.onSection\('active'\); props\.onConfirmationOnly\(!\(section === 'active' && confirmationOnly\)\); \} \}/);
  assert.match(src, /<DiscoveryChipRow chips=\{capsules\}/);
  assert.match(src, /!filtering \|\| task\.items\.some\(item => agreementAttention\(item\) !== null\)/);
  assert.doesNotMatch(src, /Čeka Vašu potvrdu/);
});
