import { WORKER_SERVICE_LIMIT, WORKER_SERVICE_MODE_LIMIT } from './workerRegions.mjs';
// One structured decision from the existing interview call. It is a proposal
// for the current turn, never navigation, publication, profile Save or consent.
export const INTERVIEW_INTENT_HEADER = 'x-uskoci-interview-intent';
export const INTERVIEW_INTENT_CAPABILITY = 'v1';
export const INTERVIEW_INTENT_SCHEMA = 'AI_CONVERSATION_INTENT_V1';
export const CONVERSATION_INTENT_KINDS = [
  'NEED_REQUEST', 'NEED_EDIT', 'NEED_FINISH', 'WORKER_OFFER', 'WORKER_ADD_SERVICE',
  'WORKER_REMOVE_SERVICE', 'WORKER_EDIT_SERVICE',
  'WORKER_AREA', 'CORRECTION', 'CONTINUE', 'QUESTION', 'MIXED', 'UNCLEAR',
];
const record = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const exact = (value, keys) => record(value) && Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key));
const safeText = (value, max) => typeof value === 'string' && value.length <= max
  && !/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/u.test(value);
const skillLabel = value => safeText(value, 120) && value.trim().length >= 3 && !/[<>\u0000-\u001f]/u.test(value);
export function withConversationIntentSchema(schema, workerFinish = false) {
  return { ...schema, properties: {
    ...(workerFinish ? { biographyAction: { type: 'STRING', enum: ['UNCHANGED', 'SET', 'CLEAR'],
      description: 'SET only when the user supplies their own biography text or explicitly accepts/edits an already shown proposal. Asking you to suggest a biography is not acceptance: show the proposal in assistantMessage, use UNCHANGED and omit patch.bio. CLEAR only for an explicit decision to remove/decline the biography. Otherwise UNCHANGED.' } } : {}),
    conversationIntent: { type: 'OBJECT', additionalProperties: false,
      properties: { kind: { type: 'STRING', enum: workerFinish ? [...CONVERSATION_INTENT_KINDS, 'WORKER_FINISH', 'WORKER_BIO'] : CONVERSATION_INTENT_KINDS } },
      required: ['kind'] },
    ...schema.properties,
  }, required: [...(schema.required ?? []), 'conversationIntent', ...(workerFinish ? ['biographyAction'] : [])] };
}


export function takeConversationIntent(value, currentText) {
  if (!record(value)) return { output: value, intent: { kind: 'UNCLEAR', evidence: '' }, valid: false };
  const { conversationIntent, claimsUnperformedAction: _retired, biographyAction, ...output } = value;
  const valid = (exact(conversationIntent, ['kind']) || exact(conversationIntent, ['kind', 'evidence']))
    && (CONVERSATION_INTENT_KINDS.includes(conversationIntent.kind) || ['WORKER_FINISH', 'WORKER_BIO'].includes(conversationIntent.kind))
    && typeof currentText === 'string'
    && (!Object.hasOwn(conversationIntent, 'evidence') || safeText(conversationIntent.evidence, 500));
  return { output, intent: valid ? { ...conversationIntent } : { kind: 'UNCLEAR' }, valid, biographyAction };
}

// The authenticated interview endpoint owns the domain. Model intent describes
// an operation in that conversation; Serbian word patterns cannot select a role.
export function intentAllowsDomain(decision, domain) {
  if (!['NEED', 'WORKER'].includes(domain)) return false;
  const kind = decision?.intent?.kind ?? 'UNCLEAR';
  return domain === 'NEED' ? !kind.startsWith('WORKER_') : !kind.startsWith('NEED_');
}

/** Remove proposed writes before the ordinary strict field parsers/writers. */
export function guardInterviewIntentOutput(value, decision, domain) {
  if (!record(value) || !['ALLOW', 'CLARIFY', 'REVIEW', 'BLOCK'].includes(value.safety)) return value;
  const safetyHold = ['REVIEW', 'BLOCK'].includes(value.safety);
  if (!safetyHold && intentAllowsDomain(decision, domain)) return value;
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
    dialogue: { taskRelation: 'CONTINUE', schedulePattern: 'UNSPECIFIED', scheduleLimits: 'KEEP' },
    ...(Object.hasOwn(value, 'locationDecision') ? { locationDecision: { action: 'CONTINUE', proposalId: 'NONE',
      explicitConfirmation: false, hasCorrection: false, hasUncertainty: false } } : {}) };
}

/** Attach same-domain or neutral advisory metadata only after the exact SQL receipt succeeds.
 * V1 clients used opposite-domain kinds as navigation suggestions; omit those
 * optional hints rather than revive the retired cross-interview handoff.
 */
export function conversationIntentHint(decision, safety, domain) {
  if (!decision?.valid || !['NEED', 'WORKER'].includes(domain)) return null;
  const kind = decision.intent.kind;
  if (domain === 'NEED' && kind.startsWith('WORKER_')
    || domain === 'WORKER' && kind.startsWith('NEED_')) return null;
  return ['ALLOW', 'CLARIFY'].includes(safety)
    ? { schemaVersion: INTERVIEW_INTENT_SCHEMA, ...decision.intent,
      // V1 APKs already understand CONTINUE. Finish is server-internal and
      // must not create a new client action or bypass signed review.
      kind: ['NEED_FINISH', 'WORKER_FINISH', 'WORKER_BIO'].includes(decision.intent.kind) ? 'CONTINUE' : decision.intent.kind } : null;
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
export function guardWorkerBiographyOutput(output, decision, existingBio, otherChanges = false, independentBiography = false) {
  const unchanged = { output, authorized: false };
  if (!intentAllowsDomain(decision, 'WORKER') || !['ALLOW', 'CLARIFY'].includes(output.safety)) return unchanged;
  const patch = { ...output.patch };
  const bio = patch.bio;
  // Only frozen requests without the independent biography field use the
  // earlier description-only contract. On the current schema SET/CLEAR is
  // independent of service, mode, area and other current-user facts.
  const descriptionOnly = !independentBiography && decision.intent.kind === 'WORKER_BIO';
  const selected = independentBiography ? ['SET', 'CLEAR'].includes(decision.biographyAction) : descriptionOnly;
  if (!selected) {
    if (!Object.hasOwn(patch, 'bio')) return unchanged;
    delete patch.bio;
    if (bio === existingBio) return { ...unchanged, output: { ...output, patch } };
    return { output: { ...output, safety: 'CLARIFY', patch }, authorized: false };
  }
  if (!safeText(bio, 4000) || descriptionOnly && (Object.keys(patch).some(key => key !== 'bio') || otherChanges)
      || independentBiography && (decision.biographyAction === 'SET' ? !bio.trim() : bio !== '')) {
    delete patch.bio;
    return { output: { ...output, safety: 'CLARIFY', patch: descriptionOnly ? {} : patch,
      assistantMessage: decision.replySafe ? output.assistantMessage
        : 'Opis nije promenjen. Napišite opis koji želite ili potvrdite poslednji predlog.' },
      authorized: false };
  }
  if (bio === existingBio) delete patch.bio;
  return { output: { ...output, patch }, authorized: true };
}

/** Apply the model's structured service edit against the owned draft list. */
export function applyWorkerServiceChanges(output, changes, candidate, currentText, decision) {
  if (!intentAllowsDomain(decision, 'WORKER') || !['ALLOW', 'CLARIFY'].includes(output.safety)) return { output, valid: true };
  const base = candidate?.skills;
  const { skills: providerSkills, ...independent } = output.patch;
  const kind = decision.intent.kind;
  const rejected = () => {
    // The preceding biography admission accepts only the user's separate,
    // explicit SET/CLEAR choice. A rejected service edit cannot revoke that
    // independent choice; old requests without biographyAction remain closed.
    const { bio: _unconfirmedBio, ...otherFields } = independent;
    const patch = ['SET', 'CLEAR'].includes(decision.biographyAction) ? independent : otherFields;
    // A rejected structured edit does not make a separately truthful Gemini
    // answer invalid. Keep that answer instead of replacing it with a generic
    // service question. Only isolate a final question when the model itself
    // marked its prose as claiming an action that did not happen.
    const assistantMessage = decision.replySafe ? output.assistantMessage
      : clarificationQuestion(output.assistantMessage, true) ?? (['WORKER_OFFER', 'WORKER_ADD_SERVICE'].includes(kind)
        ? 'Koju uslugu konkretno želite da ponudite?'
        : 'Koju uslugu želite da promenite ili uklonite?');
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
