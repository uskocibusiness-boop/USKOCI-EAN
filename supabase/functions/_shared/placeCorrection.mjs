// R45b / WI-14+WI-16: the last stated place wins. When the person corrects the public place of a stationary task
// ("Grbavica" -> "ne, Novo naselje"), the model often proposes only need.task_geography. The private
// need.exact_address then still names the rejected place, and the map search, seeded from it, lands back on the old
// neighbourhood. This guard acts only on literal evidence: the stored private text names the OLD public place and not
// the new one. It then proposes the new public place (the person's own words, already in the geography proposal) as the
// lookup text. It never derives a place from a street, a geocoder label or coordinates, and never touches routes.

const fold = value => String(value ?? '').normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/đ/gi, 'dj')
  .toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
const identities = point => [point?.label, point?.area].map(fold).filter(text => text.length >= 4);
const contains = (text, identity) => ` ${text} `.includes(` ${identity} `);

/** @returns {null | { key: 'need.exact_address', value: string, displayValue: string, confidence: number, evidence: string }} */
export function staleExactAddressRealignment(proposals, activeFacts) {
  if (!Array.isArray(proposals) || !Array.isArray(activeFacts)) return null;
  if (proposals.some(p => p?.key === 'need.exact_address')) return null; // the model already restated it
  const geography = proposals.find(p => p?.key === 'need.task_geography');
  const next = geography?.value;
  const known = key => activeFacts.find(f => f?.fact_key === key && f.status !== 'UNKNOWN')?.fact_value;
  const prior = known('need.task_geography');
  const exact = known('need.exact_address');
  if (!next || next.mode !== 'STATIONARY' || prior?.mode !== 'STATIONARY' || typeof exact !== 'string' || !exact.trim()) return null;
  const oldIds = identities(prior.start), newIds = identities(next.start);
  if (!oldIds.length || !newIds.length) return null;
  if (oldIds.some(id => newIds.includes(id))) return null; // same place, nothing was corrected
  const text = fold(exact);
  if (!oldIds.some(id => contains(text, id)) || newIds.some(id => contains(text, id))) return null;
  // Same city only: a different city is a bigger change that the conversation must restate itself.
  if (fold(prior.start?.city) && fold(next.start?.city) && fold(prior.start.city) !== fold(next.start.city)) return null;
  const parts = [];
  for (const piece of [next.start.label, next.start.area, next.start.city]) {
    const value = typeof piece === 'string' ? piece.trim() : '';
    if (value && !parts.some(existing => fold(existing) === fold(value) || contains(fold(existing), fold(value)))) parts.push(value);
  }
  const value = parts.join(', ').slice(0, 1000);
  if (!value) return null;
  return { key: 'need.exact_address', value, displayValue: value,
    confidence: typeof geography.confidence === 'number' ? geography.confidence : 0.9,
    evidence: typeof geography.evidence === 'string' && geography.evidence.trim() ? geography.evidence : value };
}
