import { WORKER_SERVICE_LIMIT, WORKER_SERVICE_MODE_LIMIT } from './workerRegions.mjs';
// One structured decision from the existing interview call. It is a proposal
// for the current turn, never navigation, publication, profile Save or consent.
export const INTERVIEW_INTENT_HEADER = 'x-uskoci-interview-intent';
export const INTERVIEW_INTENT_CAPABILITY = 'v1';
export const INTERVIEW_INTENT_SCHEMA = 'AI_CONVERSATION_INTENT_V1';
export const CONVERSATION_INTENT_KINDS = [
  'NEED_REQUEST', 'NEED_EDIT', 'WORKER_OFFER', 'WORKER_ADD_SERVICE',
  'WORKER_REMOVE_SERVICE', 'WORKER_EDIT_SERVICE',
  'WORKER_AREA', 'CORRECTION', 'CONTINUE', 'QUESTION', 'MIXED', 'UNCLEAR',
];
// Compatibility only: an old cached model response may still use this kind.
// It is never advertised to a new model or allowed to modify any facts.
const RETIRED_WORKER_INTENT = 'WORKER_AVAILABILITY';
const record = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const exact = (value, keys) => record(value) && Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key));
const safeText = (value, max) => typeof value === 'string' && value.length <= max
  && !/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/u.test(value);
const quoteText = value => value.normalize('NFKC').replace(/\s+/gu, ' ').trim();
const foldSameScript = value => value.normalize('NFKC').toLowerCase()
  .replace(/[čć]/gu, 'c').replace(/š/gu, 's').replace(/ž/gu, 'z').replace(/đ/gu, 'dj')
  .replace(/[.,!?;:"„”«»()]/gu, ' ').replace(/\s+/gu, ' ').trim();
// Same quote contract as the V1 client: NFKC and whitespace only.
// Label normalization is not evidence normalization.
const currentQuote = (evidence, currentText) => safeText(evidence, 500) && !!evidence.trim()
  && typeof currentText === 'string' && !!quoteText(evidence)
  && quoteText(currentText).includes(quoteText(evidence));
const ROLE_CYRILLIC = {
  а:'a', б:'b', в:'v', г:'g', д:'d', ђ:'dj', е:'e', ж:'z', з:'z', и:'i', ј:'j',
  к:'k', л:'l', љ:'lj', м:'m', н:'n', њ:'nj', о:'o', п:'p', р:'r', с:'s', т:'t',
  ћ:'c', у:'u', ф:'f', х:'h', ц:'c', ч:'c', џ:'dz', ш:'s',
};
const normalizeRoleText = value => Array.from(value.toLocaleLowerCase('sr'), char => ROLE_CYRILLIC[char] ?? char).join('')
  .replace(/đ/g, 'dj').normalize('NFD').replace(/[\u0300-\u036f]/g, '')
  .replace(/[^a-z0-9]+/g, ' ').trim();
const withoutQuotedRoleText = value => value.replace(/„[^“]*“|“[^”]*”|«[^»]*»|"[^"]*"/gu, ' ');
const ROLE_QUESTION = /(?:^| )(?:da li|je li|jel|kako|gde|sta|zasto|mogu li|smem li|treba li|trebaju li)(?: |$)/;
const ROLE_OFFER_PREDICATE = 'nudim|pruzam|pozelim da ponudim|zelim da (?:nudim|ponudim|pruzam|radim|se bavim)|hocu da (?:nudim|ponudim|pruzam|radim|se bavim)|(?:hteo|htela|zeleo|zelela|voleo|volela) bih da (?:nudim|ponudim|radim)|ja mogu da (?:radim|pruzam|pomognem)|radim kao|bavim se|drzim (?:privatne |online |onlajn )?casove|dajem (?:privatne )?casove';
const ROLE_POSITIVE_OFFER = new RegExp('(?:^| )(?:' + ROLE_OFFER_PREDICATE + ')(?: |$)');
const ROLE_NEGATED_OFFER = new RegExp('(?:^| )(?:ne|nisam|necu(?: da)?) (?:' + ROLE_OFFER_PREDICATE + ')(?: |$)');
const ROLE_PRICE_OFFER = /(?:^| )nudim (?:\d[\d ]*|cenu(?: od)? \d[\d ]*|iznos od \d[\d ]*) (?:rsd|din(?:ar|ara|arima)?|eur|evro|evra|evrima)(?: |$)/gu;
function explicitWorkerOffer(text) {
  if (!safeText(text, 4000) || !text.trim()) return false;
  const unquoted = withoutQuotedRoleText(text);
  const normalized = normalizeRoleText(unquoted);
  if (!normalized || /[?？]/u.test(unquoted) || ROLE_QUESTION.test(normalized) || ROLE_NEGATED_OFFER.test(normalized)) return false;
  return ROLE_POSITIVE_OFFER.test(normalized.replace(ROLE_PRICE_OFFER, ' '));
}
// Generic dialogue intent must not smuggle a service-list edit through bio.
// Keep this narrow: ordinary vehicle/equipment and availability facts are not service mutations.
function explicitWorkerServiceMutationSignal(text) {
  if (!safeText(text, 4000) || !text.trim()) return false;
  const normalized = normalizeRoleText(withoutQuotedRoleText(text));
  return explicitWorkerOffer(text)
    || /(?:^| )(?:dodaj|dodati|dodajem|ukloni|ukloniti|izbaci|izbaciti|zameni|zameniti|vise ne radim|vise ne nudim|necu vise da radim)(?: |$)/u.test(normalized);
}
const skillLabel = value => safeText(value, 120) && value.trim().length >= 3 && !/[<>\u0000-\u001f]/u.test(value);
// Preserve a useful local clarification, without retaining a prefixed claim
// of Save/publication/navigation. This is formatting admission, not an intent
// classifier; the structured decision still freezes all proposed writes.
export function clarificationQuestion(value) {
  if (!safeText(value, 500)) return null;
  // WI-30 (DEV probe 06.12.2026): an abbreviation ("npr.", "tj.") is not the end of a sentence; it cut a question in half
  // ("ulica ili bliža odrednica), i da li…"). Hide their dots while splitting, then put them back.
  const masked = value.trim().replace(/(^|[^\p{L}])(npr|tj|itd|ul|br|sl|odn|нпр|тј|итд|ул|бр)\./giu, '$1$2\u2024');
  const match = masked.match(/(?:^|[.!]\s+)([^.!?]+\?)$/u);
  const question = match?.[1]?.trim().replace(/\u2024/gu, '.');
  if (!question || /(?:sačuv|sacuv|objav|aktivir|prebac|preusmer|сачув|објав|активир|пребац|преусмер)/iu.test(question)) return null;
  return question;
}

export function withConversationIntentSchema(schema, workerFinish = false) {
  return { ...schema, properties: {
    conversationIntent: { type: 'OBJECT', additionalProperties: false,
      properties: { kind: { type: 'STRING', enum: workerFinish ? [...CONVERSATION_INTENT_KINDS, 'WORKER_FINISH', 'WORKER_BIO'] : CONVERSATION_INTENT_KINDS }, evidence: { type: 'STRING' } },
      required: ['kind', 'evidence'] },
    ...schema.properties,
  }, required: [...(schema.required ?? []), 'conversationIntent'] };
}


export function takeConversationIntent(value, currentText) {
  if (!record(value)) return { output: value, intent: { kind: 'UNCLEAR', evidence: '' }, valid: false };
  const { conversationIntent, ...output } = value;
  const valid = exact(conversationIntent, ['kind', 'evidence'])
    && (CONVERSATION_INTENT_KINDS.includes(conversationIntent.kind) || ['WORKER_FINISH', 'WORKER_BIO'].includes(conversationIntent.kind) || conversationIntent.kind === RETIRED_WORKER_INTENT)
    && safeText(conversationIntent.evidence, 500)
    && (currentQuote(conversationIntent.evidence, currentText)
      || ['CONTINUE', 'UNCLEAR'].includes(conversationIntent.kind) && conversationIntent.evidence === '');
  return { output, intent: valid ? { ...conversationIntent } : { kind: 'UNCLEAR', evidence: '' }, valid };
}

// The authenticated interview endpoint owns the domain. Model intent describes
// an operation in that conversation; Serbian word patterns cannot select a role.
export function intentAllowsDomain(decision, domain) {
  if (!decision?.valid || !['NEED', 'WORKER'].includes(domain)) return false;
  const kind = decision.intent.kind;
  if (['CONTINUE', 'CORRECTION'].includes(kind)) return true;
  return domain === 'NEED'
    ? ['NEED_REQUEST', 'NEED_EDIT'].includes(kind)
    : ['WORKER_OFFER', 'WORKER_ADD_SERVICE', 'WORKER_REMOVE_SERVICE', 'WORKER_EDIT_SERVICE',
        'WORKER_AREA', 'WORKER_FINISH', 'WORKER_BIO'].includes(kind);
}

/** Remove proposed writes before the ordinary strict field parsers/writers. */
export function guardInterviewIntentOutput(value, decision, domain) {
  if (!record(value) || !['ALLOW', 'CLARIFY', 'REVIEW', 'BLOCK'].includes(value.safety)) return value;
  const safetyHold = ['REVIEW', 'BLOCK'].includes(value.safety);
  if (!safetyHold && intentAllowsDomain(decision, domain)) {
    if (domain === 'WORKER' && decision.intent.kind === 'WORKER_FINISH') {
      // Finish is read-only for new facts. The Worker still revalidates any
      // earlier unresolved mode evidence against the owned conversation.
      return { ...value, patch: { availability: null }, serviceChanges: [],
        ...(Object.hasOwn(value, 'providerCapacityChangesJson') ? { providerCapacityChangesJson: '[]' } : {}) };
    }
    return value;
  }
  const kind = decision.intent.kind;
  // A validated QUESTION is read-only irrespective of incidental role phrases.
  // A MIXED turn also cannot write: retain a safe local clarification, not a
  // second lexical classification. Safety holds always retain their own reply.
  let assistantMessage = value.assistantMessage;
  if (!safetyHold && kind !== 'QUESTION') {
    // A role mismatch freezes edits; it never recommends another chat.
    // Keep the user in the selected domain. The fallback asks only about that domain.
    const localQuestion = domain === 'NEED' ? 'Koji zadatak Vam je potreban?' : kind === RETIRED_WORKER_INTENT
      ? 'Raspored rada se ne čuva u profilu. Koju uslugu želite da ponudite?' : 'Koju uslugu želite da ponudite?';
    assistantMessage = (decision.valid && (kind === 'MIXED' || kind === 'UNCLEAR'))
      ? clarificationQuestion(value.assistantMessage) || localQuestion
      : localQuestion;
  }
  const safety = safetyHold ? value.safety : kind === 'QUESTION' || kind.startsWith('NEED_') || kind.startsWith('WORKER_') ? value.safety : 'CLARIFY';
  if (domain === 'WORKER') return { ...value, safety, assistantMessage, patch: { availability: null },
    availabilityChange: { kind: 'NONE', evidence: '' }, serviceChanges: [],
    ...(Object.hasOwn(value, 'serviceModeChangesJson') ? { serviceModeChangesJson: '[]' } : {}),
    ...(Object.hasOwn(value, 'providerCapacityChangesJson') ? { providerCapacityChangesJson: '[]' } : {}),
    ...(Object.hasOwn(value, 'taxonomyDecisions') ? { taxonomyDecisions: [] } : {}) };
  return { ...value, safety, assistantMessage, facts: [],
    ...(Object.hasOwn(value, 'taxonomyDecisions') ? { taxonomyDecisions: [] } : {}),
    dialogue: { next: kind === 'QUESTION' || kind.startsWith('WORKER_') ? 'ANSWER' : 'CLARIFY',
      questionKey: 'NONE', taskRelation: 'CONTINUE', priceUnit: 'UNSPECIFIED', schedulePattern: 'UNSPECIFIED' },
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
  if (kind === RETIRED_WORKER_INTENT || domain === 'NEED' && kind.startsWith('WORKER_')
    || domain === 'WORKER' && kind.startsWith('NEED_')) return null;
  return ['ALLOW', 'CLARIFY'].includes(safety)
    ? { schemaVersion: INTERVIEW_INTENT_SCHEMA, ...decision.intent,
      // V1 APKs already understand CONTINUE. Finish is server-internal and
      // must not create a new client action or bypass signed review.
      kind: ['WORKER_FINISH', 'WORKER_BIO'].includes(decision.intent.kind) ? 'CONTINUE' : decision.intent.kind } : null;
}

export const workerServiceChangesSchema = { type: 'ARRAY', maxItems: WORKER_SERVICE_MODE_LIMIT, items: {
  type: 'OBJECT', additionalProperties: false, required: ['action', 'service', 'replacement', 'evidence'], properties: {
    action: { type: 'STRING', enum: ['ADD', 'REMOVE', 'REPLACE'] }, service: { type: 'STRING' },
    replacement: { type: 'STRING' }, evidence: { type: 'STRING' },
  },
} };

export function workerServiceChangesInstruction() {
  return 'serviceChanges is the ONLY service edit plan; NEVER output patch.skills. ADD new concrete work or EXACT existing label for an explicit re-offer (idempotent REUSE). Do NOT return [] for an explicit re-offer. REMOVE EXACT existing label; REPLACE EXACT old label with corrected work. {action,service,replacement,evidence}; replacement="" for ADD/REMOVE. Every operation needs verbatim CURRENT USER evidence (1–500 characters). '
    + 'Preserve unmentioned services. Description-only acceptance is WORKER_BIO; do not generate or rewrite patch.bio during service changes. No duplicate/conflicting targets, style renames, speculative additions or negative capabilities. An exclusion narrows only the relevant service; REPLACE the combined scope or clarify. Knowledge, equipment, examples, questions and another person’s skills are not offers. Suggestions require explicit current-user agreement. Area/mode contracts separate.';
}

// Use the same structural witness for display and later acceptance. A quoted
// example, historical description or ordinary acknowledgement is not a proposal
// merely because it contains the text. The semantic intent remains model-owned.
function displayedBiographyProposal(message, bio) {
  if (typeof message !== 'string' || !safeText(bio, 4000) || !bio.trim()) return false;
  const quoted = '„' + bio + '“';
  const index = message.indexOf(quoted);
  return index >= 0 && !!clarificationQuestion(message.slice(index + quoted.length).trim());
}

/**
 * New Worker requests separate a displayed bio proposal from an admitted edit.
 * The intent is semantic; the text witness is exact and owned. It cannot add a
 * service, mode, area or declaration. No lexical geography or equipment rule
 * is needed for a user-authored or immediately accepted description.
 * A frozen request with the old schema continues through its original guard.
 */
export function guardWorkerBiographyOutput(output, decision, currentText, messages, existingBio, otherChanges = false) {
  const unchanged = { output, authorized: false, followup: null };
  if (!intentAllowsDomain(decision, 'WORKER') || !['ALLOW', 'CLARIFY'].includes(output.safety)) return unchanged;
  const patch = { ...output.patch };
  const bio = patch.bio;
  if (decision.intent.kind !== 'WORKER_BIO') {
    if (!Object.hasOwn(patch, 'bio')) return unchanged;
    delete patch.bio;
    if (bio === existingBio) return { ...unchanged, output: { ...output, patch } };
    // A provider may accidentally include its displayed proposal in the patch.
    // Never persist it before consent. A quoted sentence can end in a period;
    // the actual question starts AFTER the closing quotation mark.
    const quotedProposal = output.safety === 'CLARIFY' && displayedBiographyProposal(output.assistantMessage, bio);
    const followup = quotedProposal ? null : clarificationQuestion(output.assistantMessage)
      || (typeof existingBio === 'string' && existingBio.trim()
        ? 'Postojeći opis je zadržan. Želite li da ga promenite?'
        : 'Želite li da sami napišete opis o sebi ili da Vam predložim opis na osnovu razgovora?');
    return { output: { ...output, safety: 'CLARIFY', patch }, authorized: false, followup };
  }
  const rows = Array.isArray(messages) ? messages : [];
  const last = rows.at(-1);
  const previous = last?.role === 'USER' && last.body === currentText ? rows.at(-2) : last;
  const direct = typeof currentText === 'string' && typeof bio === 'string' && !!bio.trim() && currentText.includes(bio);
  const shown = typeof bio === 'string' && !!bio.trim() && previous?.role === 'ASSISTANT'
    && displayedBiographyProposal(previous.body, bio);
  const explicitClear = bio === '';
  if (!safeText(bio, 4000) || Object.keys(patch).some(key => key !== 'bio') || otherChanges
      || !(direct || shown || explicitClear)) {
    return { output: { ...output, safety: 'CLARIFY', patch: {},
      assistantMessage: 'Opis nije promenjen. Napišite opis koji želite ili potvrdite poslednji predlog.' },
      authorized: false, followup: null };
  }
  return { output: { ...output, patch: bio === existingBio ? {} : { bio } }, authorized: true, followup: null };
}

/** Translate a quoted mutation plan into the existing writer's complete list. */
export function applyWorkerServiceChanges(output, changes, candidate, currentText, decision) {
  if (!intentAllowsDomain(decision, 'WORKER') || !['ALLOW', 'CLARIFY'].includes(output.safety)) return { output, valid: true };
  if (decision.intent.kind === 'WORKER_FINISH') return { output: { ...output, patch: {} }, valid: true };
  if (decision.intent.kind === 'WORKER_BIO') {
    // The dedicated biography guard owns exact text admission. Service
    // mutations are never admitted by the descriptive intent.
    if (!Array.isArray(changes) || changes.length || Object.keys(output.patch).some(key => key !== 'bio'))
      return { valid: false, output: { ...output, safety: 'CLARIFY', patch: {},
        assistantMessage: 'Opis nije promenjen. Usluge i opis menjamo odvojeno.' } };
    return { output, valid: true };
  }
  const base = candidate?.skills;
  const { skills: providerSkills, ...independent } = output.patch;
  const kind = decision.intent.kind;
  const serviceMutation = ['WORKER_OFFER', 'WORKER_ADD_SERVICE', 'WORKER_REMOVE_SERVICE', 'WORKER_EDIT_SERVICE'].includes(kind);
  const rejected = () => {
    // A biography may already claim the rejected service edit. Keep its prior
    // version together with the prior services; unrelated valid fields survive.
    const { bio: _unconfirmedBio, ...patch } = independent;
    const assistantMessage = ['WORKER_OFFER', 'WORKER_ADD_SERVICE'].includes(kind)
      ? 'Koju uslugu konkretno želite da ponudite?'
      : 'Koju uslugu želite da promenite ili uklonite?';
    return { valid: false, output: { ...output, safety: 'CLARIFY', patch, assistantMessage } };
  };
  if (!Array.isArray(base) || base.length > 2 * WORKER_SERVICE_LIMIT || base.some(service => typeof service !== 'string')
      || !Array.isArray(changes) || changes.length > WORKER_SERVICE_MODE_LIMIT) return rejected();
  // Old or malformed provider output must not bypass the explicit change plan.
  if (providerSkills !== undefined) return rejected();
  if (!changes.length) {
    // A generic CONTINUE/CORRECTION can update ordinary profile facts, but a
    // service-offer/edit statement cannot be copied into bio without its
    // matching explicit service operation. Preserve unrelated fields only.
    if (serviceMutation || Object.hasOwn(independent, 'bio')
        && explicitWorkerServiceMutationSignal(currentText)) return rejected();
    return { output, valid: true };
  }
  // Generic CONTINUE/CORRECTION may preserve the current conversation domain,
  // but they are not authorization to mutate the provider's service list.
  // Only an explicit service-intent kind may carry ADD/REMOVE/REPLACE writes.
  if (!serviceMutation) return rejected();

  const next = [...base], touched = new Set();
  // One identity comparison for both lookup and conflict detection.
  // A non-exact alias may resolve only to a unique owned label.
  const findSkillIndex = (list, target) => {
    const exactIdx = list.indexOf(target);
    if (exactIdx >= 0) return exactIdx;
    const key = foldSameScript(target);
    if (!key) return -1;
    const matches = list.map((item, index) => foldSameScript(item) === key ? index : -1).filter(index => index >= 0);
    return matches.length === 1 ? matches[0] : matches.length > 1 ? -2 : -1;
  };
  for (const change of changes) {
    if (!exact(change, ['action', 'service', 'replacement', 'evidence'])
        || !['ADD', 'REMOVE', 'REPLACE'].includes(change.action) || !skillLabel(change.service)
        || !currentQuote(change.evidence, currentText) || !foldSameScript(change.service)
        || touched.has(foldSameScript(change.service))
        || kind === 'WORKER_ADD_SERVICE' && change.action !== 'ADD'
        || kind === 'WORKER_REMOVE_SERVICE' && change.action !== 'REMOVE') return rejected();
    touched.add(foldSameScript(change.service));
    if (change.action === 'ADD') {
      if (change.replacement !== '') return rejected();
      const index = findSkillIndex(next, change.service);
      if (index === -2) return rejected();
      if (index === -1) next.push(change.service);
    } else {
      const index = findSkillIndex(base, change.service), current = findSkillIndex(next, change.service);
      if (index < 0 || current < 0) return rejected();
      if (change.action === 'REMOVE') {
        if (change.replacement !== '') return rejected();
        next.splice(current, 1);
      } else {
        if (!skillLabel(change.replacement) || !foldSameScript(change.replacement)
            || findSkillIndex(next, change.replacement) !== -1 || touched.has(foldSameScript(change.replacement))) return rejected();
        next[current] = change.replacement;
        touched.add(foldSameScript(change.replacement));
      }
    }
  }
  if (next.length > 2 * WORKER_SERVICE_LIMIT || new Set(next).size !== next.length) return rejected();
  // The profile holds at most WORKER_SERVICE_LIMIT services (review/Save bound). Growth beyond it is not written:
  // say so and let the person choose; a reduction is always admitted, also from an older over-limit draft.
  if (next.length > WORKER_SERVICE_LIMIT && next.length > base.length) {
    const { bio: _unconfirmedBio, ...patch } = independent;
    return { valid: false, output: { ...output, safety: 'CLARIFY', patch,
      assistantMessage: `U profilu može biti najviše ${WORKER_SERVICE_LIMIT} usluga, a sada ih ima ${base.length}. Koju postojeću uslugu želite da uklonite ili zamenite novom?` } };
  }
  return { valid: true, output: { ...output, patch: { ...independent, skills: next } } };
}
