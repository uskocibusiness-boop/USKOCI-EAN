import { WORKER_SERVICE_LIMIT, WORKER_SERVICE_MODE_LIMIT } from './workerRegions.mjs';
// The interview call returns at most two small decisions besides its answer: in MENI TREBA whether the person finishes the
// task (NEED), in JA MOGU whether the biography is set or cleared. Neither is navigation, publication, Save or consent.
const record = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const safeText = (value, max) => typeof value === 'string' && value.length <= max
  && !/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/u.test(value);
const skillLabel = value => safeText(value, 120) && value.trim().length >= 3 && !/[<>\u0000-\u001f]/u.test(value);
export function withConversationIntentSchema(schema, worker = false) {
  return { ...schema, properties: {
    ...(worker ? { biographyAction: { type: 'STRING', enum: ['UNCHANGED', 'SET', 'CLEAR'],
      description: 'SET only when the user supplies their own biography text or explicitly accepts/edits an already shown proposal. Asking you to suggest a biography is not acceptance: show the proposal in assistantMessage, use UNCHANGED and omit patch.bio. CLEAR only when the user asks to remove it.' } }
      : { finishing: { type: 'BOOLEAN', description: 'True only when the user says the task description is complete (e.g. "to je to", "završi").' } }),
    ...schema.properties,
  }, required: [...(schema.required ?? []), worker ? 'biographyAction' : 'finishing'] };
}

export function takeConversationIntent(value) {
  if (!record(value)) return { output: value, finishing: false, biographyAction: undefined };
  const { finishing, biographyAction, ...output } = value;
  return { output, finishing: finishing === true, biographyAction };
}

/** Remove proposed writes before the ordinary strict field parsers/writers. */
export function guardInterviewIntentOutput(value, domain) {
  if (!record(value) || !['REVIEW', 'BLOCK'].includes(value.safety)) return value;
  const assistantMessage = value.assistantMessage;
  const safety = value.safety;
  if (domain === 'WORKER') {
    return { ...value, safety, assistantMessage, patch: {}, serviceChanges: [],
      ...(Object.hasOwn(value, 'serviceModeChanges') ? { serviceModeChanges: [] } : {}),
      ...(Object.hasOwn(value, 'serviceModeChangesJson') ? { serviceModeChangesJson: '[]' } : {}),
      ...(Object.hasOwn(value, 'providerCapacityChanges') ? { providerCapacityChanges: [] } : {}),
      ...(Object.hasOwn(value, 'providerCapacityChangesJson') ? { providerCapacityChangesJson: '[]' } : {}),
      ...(Object.hasOwn(value, 'taxonomyDecisions') ? { taxonomyDecisions: [] } : {}) };
  }
  return { ...value, safety, assistantMessage, facts: [],
    ...(Object.hasOwn(value, 'taxonomyDecisions') ? { taxonomyDecisions: [] } : {}),
    ...(Object.hasOwn(value, 'locationDecision') ? { locationDecision: { action: 'CONTINUE', proposalId: 'NONE',
      explicitConfirmation: false, hasCorrection: false, hasUncertainty: false } } : {}) };
}

export const workerServiceChangesSchema = { type: 'ARRAY', maxItems: WORKER_SERVICE_MODE_LIMIT,
  description: 'Explicit changes to offered services; [] preserves the current list.', items: {
  type: 'OBJECT', additionalProperties: false, required: ['action', 'service'], properties: {
    action: { type: 'STRING', enum: ['ADD', 'REMOVE', 'REPLACE'] },
    service: { type: 'STRING', description: 'New offer for ADD; exact owned service label for REMOVE or REPLACE.' },
    replacement: { type: 'STRING', description: 'New service label, only for REPLACE.' },
  },
} };



/**
 * The provider decides whether the current turn explicitly accepts, supplies,
 * changes or clears the biography independently of other current-user facts.
 * Only frozen requests whose original schema lacks biographyAction retain the
 * earlier description-only intent contract; never reinterpret a prepared call.
 */
export function guardWorkerBiographyOutput(output, decision, existingBio) {
  const unchanged = { output, authorized: false };
  if (!['ALLOW', 'CLARIFY'].includes(output.safety)) return unchanged;
  const patch = { ...output.patch };
  const bio = patch.bio;
  if (!['SET', 'CLEAR'].includes(decision.biographyAction)) {
    if (!Object.hasOwn(patch, 'bio')) return unchanged;
    delete patch.bio;
    return { ...unchanged, output: { ...output, patch } };
  }
  if (!safeText(bio, 4000) || (decision.biographyAction === 'SET' ? !bio.trim() : bio !== '')) {
    delete patch.bio;
    return { output: { ...output, patch }, authorized: false };
  }
  if (bio === existingBio) delete patch.bio;
  return { output: { ...output, patch }, authorized: true };
}

/** Apply the model's structured service edit against the owned draft list. */
export function applyWorkerServiceChanges(output, changes, candidate, currentText, decision) {
  if (!['ALLOW', 'CLARIFY'].includes(output.safety)) return { output, valid: true };
  const base = candidate?.skills;
  const { skills: providerSkills, ...independent } = output.patch;
  const rejected = () => {
    // The preceding biography admission accepts only the user's separate,
    // explicit SET/CLEAR choice. A rejected service edit cannot revoke that
    // independent choice; old requests without biographyAction remain closed.
    const { bio: _unconfirmedBio, ...otherFields } = independent;
    const patch = ['SET', 'CLEAR'].includes(decision.biographyAction) ? independent : otherFields;
    const assistantMessage = output.assistantMessage;
    return { valid: false, output: { ...output, safety: 'CLARIFY', patch, assistantMessage } };
  };
  if (!Array.isArray(base) || base.length > 2 * WORKER_SERVICE_LIMIT || base.some(service => typeof service !== 'string')
      || !Array.isArray(changes) || changes.length > WORKER_SERVICE_MODE_LIMIT) return rejected();
  // Old or malformed provider output must not bypass the explicit change plan.
  if (providerSkills !== undefined) return rejected();
  // The service edit plan is the single operation contract. A conversational
  // label is advisory; it does not require a redundant ADD/REMOVE/REPLACE.
  if (!changes.length) return { output, valid: true };
  // The typed edit plan owns each service operation. The primary conversation
  // intent can be CONTINUE or CORRECTION for the same valid edit (or a question
  // can accompany it); it must not classify each action a second time.

  const next = [...base], touched = new Set();
  // The model names a service; the server may mutate only an exact owned
  // identity. It must not infer a different service from spelling or synonyms.
  const findSkillIndex = (list, target) => list.indexOf(target);
  for (const change of changes) {
    if (!record(change) || !Object.hasOwn(change, 'action') || !Object.hasOwn(change, 'service')
        || Object.keys(change).some(key => !['action', 'service', 'replacement', 'evidence'].includes(key))
        || !['ADD', 'REMOVE', 'REPLACE'].includes(change.action) || !skillLabel(change.service)
        || Object.hasOwn(change, 'evidence') && !safeText(change.evidence, 500)
        || touched.has(change.service)) return rejected();
    touched.add(change.service);
    // The replacement is meaningful only for REPLACE. Accept the omitted
    // value and the old explicit empty-string wire shape without changing the edit.
    const replacement = Object.hasOwn(change, 'replacement') ? change.replacement : '';
    if (change.action === 'ADD') {
      if (replacement !== '') return rejected();
      const index = findSkillIndex(next, change.service);
      if (index === -1) next.push(change.service);
    } else {
      const index = findSkillIndex(base, change.service), current = findSkillIndex(next, change.service);
      if (index < 0 || current < 0) return rejected();
      if (change.action === 'REMOVE') {
        if (replacement !== '') return rejected();
        next.splice(current, 1);
      } else {
        if (!skillLabel(change.replacement)
            || findSkillIndex(next, change.replacement) !== -1 || touched.has(change.replacement)) return rejected();
        next[current] = change.replacement;
        touched.add(change.replacement);
      }
    }
  }
  if (next.length > 2 * WORKER_SERVICE_LIMIT || new Set(next).size !== next.length) return rejected();
  // The profile holds at most WORKER_SERVICE_LIMIT services (review/Save bound). Growth beyond it is not written:
  // say so and let the person choose; a reduction is always admitted, also from an older over-limit draft.
  if (next.length > WORKER_SERVICE_LIMIT && next.length > base.length) {
    const { bio: _unconfirmedBio, ...otherFields } = independent;
    const patch = ['SET', 'CLEAR'].includes(decision.biographyAction) ? independent : otherFields;
    return { valid: false, output: { ...output, safety: 'CLARIFY', patch,
      assistantMessage: `U profilu može biti najviše ${WORKER_SERVICE_LIMIT} usluga, a sada ih ima ${base.length}. Koju postojeću uslugu želite da uklonite ili zamenite novom?` } };
  }
  return { valid: true, output: { ...output, patch: { ...independent, skills: next } } };
}
