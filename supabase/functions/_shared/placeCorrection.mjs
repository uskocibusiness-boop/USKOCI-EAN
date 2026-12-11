// The private lookup text belongs to the public place it was recorded with.
// A changed place cannot keep seeding the map from that older lookup. This is
// a structural dependency, not an attempt to interpret Serbian place names.
const placeIdentity = point => ['label', 'area', 'city', 'countryCode', 'placeId']
  .map(key => String(point?.[key] ?? '').trim().toLocaleLowerCase('sr')).join('\u0000');

/** @returns {null | { key: 'need.exact_address', value: string, displayValue: string, confidence: number, evidence: string }} */
export function realignLookupOnPlaceChange(proposals, activeFacts) {
  if (!Array.isArray(proposals) || !Array.isArray(activeFacts)) return null;
  if (proposals.some(p => p?.key === 'need.exact_address')) return null;
  const geography = proposals.find(p => p?.key === 'need.task_geography');
  const next = geography?.value;
  const known = key => activeFacts.find(f => f?.fact_key === key && f.status !== 'UNKNOWN')?.fact_value;
  const prior = known('need.task_geography');
  const exact = known('need.exact_address');
  if (next?.mode !== 'STATIONARY' || prior?.mode !== 'STATIONARY' || typeof exact !== 'string' || !exact.trim()
    || placeIdentity(next.start) === placeIdentity(prior.start)) return null;
  const parts = [];
  for (const piece of [next.start?.label, next.start?.area, next.start?.city]) {
    const value = typeof piece === 'string' ? piece.trim() : '';
    if (value && !parts.some(existing => existing.toLocaleLowerCase('sr') === value.toLocaleLowerCase('sr'))) parts.push(value);
  }
  const value = parts.join(', ').slice(0, 1000);
  if (!value) return null;
  return { key: 'need.exact_address', value, displayValue: value,
    confidence: typeof geography.confidence === 'number' ? geography.confidence : 0.9,
    evidence: typeof geography.evidence === 'string' && geography.evidence.trim() ? geography.evidence : value };
}
