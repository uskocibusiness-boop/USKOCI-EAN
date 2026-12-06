import { normalizedClassificationIdentity, reviewClassificationProposal } from './classificationEngine.mjs';
import { decodeServiceHandoff } from './serviceHandoff.mjs';
import { clarificationQuestion } from './conversationIntent.mjs';

const record = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const uuid = value => typeof value === 'string' && /^[a-f\d]{8}(-[a-f\d]{4}){3}-[a-f\d]{12}$/i.test(value);
const mode = value => value === 'REMOTE' || value === 'ON_SITE';
const label = value => typeof value === 'string' && value.trim().length >= 3 && value.length <= 120 && !/[<>\u0000-\u001f]/.test(value);
const exact = (value, keys) => record(value) && Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key));

/** Owned SQL context only. Catalog execution modes describe a category, never a worker's choices. */
export function readWorkerServiceModeContext(context) {
  const data = context.serviceModeContext;
  if (!exact(data, ['schemaVersion', 'revision', 'savedServices', 'draftServices', 'unresolvedServices'])
      || data.schemaVersion !== 'WORKER_SERVICE_MODE_CONTEXT_V1'
      || !Number.isSafeInteger(data.revision) || data.revision !== context.revision
      || !Array.isArray(context.candidate?.skills)) throw new Error('WORKER_MODE_CONTEXT_INVALID');
  const offered = new Set(context.candidate.skills.map(normalizedClassificationIdentity));
  for (const entries of [data.savedServices, data.draftServices]) {
    if (!Array.isArray(entries) || entries.length > 24) throw new Error('WORKER_MODE_CONTEXT_INVALID');
    const seen = new Set();
    for (const entry of entries) {
      const key = normalizedClassificationIdentity(entry?.service);
      const identity = key + '|' + entry?.mode;
      if (!exact(entry, ['service', 'mode', 'categoryId', ...(Object.hasOwn(entry??{}, 'handoff') ? ['handoff'] : [])]) || !label(entry.service) || !mode(entry.mode)
          || (Object.hasOwn(entry, 'handoff') && (entry.mode !== 'REMOTE' || !decodeServiceHandoff(entry.handoff)))
          || !uuid(entry.categoryId) || !offered.has(key) || seen.has(identity)) throw new Error('WORKER_MODE_CONTEXT_INVALID');
      seen.add(identity);
    }
  }
  if (!Array.isArray(data.unresolvedServices) || data.unresolvedServices.length > 50
      || data.unresolvedServices.some(service => !label(service) || !offered.has(normalizedClassificationIdentity(service))))
    throw new Error('WORKER_MODE_CONTEXT_INVALID');
  return data;
}

export function workerServiceModeSchema(schema) {
  return { ...schema, properties: { ...schema.properties, serviceModeChangesJson: { type: 'STRING' } } };
}

export function workerServiceModeInstruction(context, includeContext = true, includeClassification = true) {
  return 'Per-service modes/handoff: draftServices replace savedServices for that service; otherwise preserve saved choices. Catalog modes and unrelated bio/area/calendar edits do not authorize changes or activation. '
    + 'serviceModeChangesJson is a STRING array of {service,modes,evidence,handoff?}, or "[]" for no change. service exactly matches an offered skill; modes is its COMPLETE intended REMOTE/ON_SITE set. evidence: verbatim USER quote (3–1000 characters) stating initial scope or a mode/handoff change. A standalone choice such as "Uživo", "Lično", "Onlajn" or "Oba" is valid evidence only for the immediately previous question that uniquely names this service and offers online/on-site alternatives at the same server revision. Return exactly the selected mode set and the actual USER quote, including its original script; never pad or invent a quote. A mode-only reply does not authorize a new handoff, so omit handoff and preserve any saved one. An ambiguous "Da", "Ne" or "Može" is not a mode choice. Obvious initial work ALWAYS establishes mode automatically without asking the user (physical crafts, moving, cleaning, yard work, repairs = ["ON_SITE"]; purely digital work = ["REMOTE"]): whenever a user offers or adds such an obvious service, you MUST include its entry in serviceModeChangesJson citing their current statement as evidence, and NEVER ask whether a physical craft is online or on-site; a multi-service statement gives each service the same quote. '
    + 'handoff requires REMOTE. Handoff-only changes preserve modes; omitted handoff preserves its prior value. '
    + (includeClassification ? 'Its handoff must equal the new REMOTE classification proposal. ' : 'Declare handoff here once; the server attaches it to classification. ')
    + 'Unchanged server draft choices need no repeated declaration. Changing an existing owned mode/handoff requires CURRENT USER evidence; an older quote can only preserve the same owned choices or recover a service with no owned choices. unresolvedServices means there is no current validated mode metadata, NOT that the person has not answered: a rejected catalog plan or later edit can leave savedServices/draftServices empty while earlier USER answers remain in the owned history. Before asking about a mode, read that history. For each still-offered service whose mode is explicit there, reconstruct serviceModeChangesJson with its complete intended set and the original verbatim USER quote, even when the CURRENT message only clarifies another service or says to retain everything else. A historical group answer covers only the services it clearly referred to at that point; never extend it to a later addition, override a later correction, or infer execution from a catalog category. Classify each reconstructed choice afresh; absent metadata does not authorize reuse of an old rejected category ID. Never cite assistant/catalog/bio/unrelated text as consent or invent it. Unclear mode: ask about execution, never default BOTH. '
    + (includeClassification ? 'Keep classificationShadowJson full snapshot consistent with these choices. ' : '')
    + 'These remain draft choices until explicit Save.'
    + (includeContext ? ' Server-owned service mode context: ' + JSON.stringify(context) + '.' : '');
}

// Elliptical choices belong to the immediately previous service-specific
// question on the same SQL-owned revision. Length and punctuation must not
// change their authority. This is not a second classifier or an activation.
const questionWords = value => (typeof value === 'string'
  ? value.match(/[\p{L}\p{N}]+/gu) ?? [] : [])
  .map(word => normalizedClassificationIdentity(word))
  .filter(word => typeof word === 'string' && word.length >= 4);
function questionNamesService(words, service) {
  const terms = questionWords(service);
  if (!terms.length) return false;
  return terms.filter(term => words.some(word => word === term
    || (word.length >= 5 && term.length >= 5 && word.slice(0, 4) === term.slice(0, 4))))
    .length >= Math.min(2, terms.length);
}
const modeReplyKey = evidence => {
  const text = evidence.trim().replace(/[\s.!?…]+$/u, '');
  // The service normalizer deliberately requires three characters. Preserve
  // two-letter yes/no here only to reject them; do not change service identity.
  if (/^(?:da|ne|да|не)$/iu.test(text)) return 'AMBIGUOUS';
  return normalizedClassificationIdentity(text)?.normalize('NFD').replace(/[\u0300-\u036f]/g, '') ?? null;
};
const modeReplyChoices = new Map([
  ['uzivo', ['ON_SITE']], ['licno', ['ON_SITE']],
  ['na lokaciji', ['ON_SITE']], ['na terenu', ['ON_SITE']],
  ['onlajn', ['REMOTE']], ['online', ['REMOTE']], ['na daljinu', ['REMOTE']],
  ['oba', ['REMOTE', 'ON_SITE']], ['oboje', ['REMOTE', 'ON_SITE']],
  ['obadva', ['REMOTE', 'ON_SITE']], ['oba nacina', ['REMOTE', 'ON_SITE']],
  ['na oba nacina', ['REMOTE', 'ON_SITE']], ['i jedno i drugo', ['REMOTE', 'ON_SITE']],
]);
const foldSameScriptQuote = value => typeof value === 'string'
  ? value.normalize('NFKC').toLowerCase()
    .replace(/[čć]/gu, 'c').replace(/š/gu, 's').replace(/ž/gu, 'z').replace(/đ/gu, 'dj')
    .replace(/[.,!?;:"„”«»()]/gu, ' ').replace(/\s+/gu, ' ').trim()
  : '';
const textContainsQuote = (body, quote) => typeof body === 'string' && typeof quote === 'string' && !!quote.trim()
  && (body.includes(quote) || (!!foldSameScriptQuote(quote) && foldSameScriptQuote(body).includes(foldSameScriptQuote(quote))));

function boundedModeReply(change, context, offered, expected) {
  if (change.modes.length !== expected.length || !expected.every(value => change.modes.includes(value))
      // A short choice says nothing about shipping or physical exchange.
      || Object.hasOwn(change, 'handoff')
      || !Number.isSafeInteger(context.revision)
      || context.serviceModeContext?.revision !== context.revision
      || !Array.isArray(context.messages) || context.messages.length < 2) return false;
  const user = context.messages.at(-1), assistant = context.messages.at(-2);
  if (user?.role !== 'USER' || assistant?.role !== 'ASSISTANT'
      || typeof user.body !== 'string' || typeof assistant.body !== 'string'
      || (user.body.trim() !== change.evidence.trim() && foldSameScriptQuote(user.body) !== foldSameScriptQuote(change.evidence))
      || (assistant.body.match(/\?/g) ?? []).length !== 1) return false;
  const words = questionWords(assistant.body);
  const remote = words.some(word => ['onlajn', 'online', 'daljinu'].includes(word));
  const onsite = words.some(word => ['uživo', 'uzivo', 'terenu', 'lokaciji', 'lično', 'licno'].includes(word));
  if (!remote || !onsite) return false;
  const named = [...offered.values()].filter(service => questionNamesService(words, service));
  return named.length === 1 && normalizedClassificationIdentity(named[0]) === normalizedClassificationIdentity(change.service);
}
function modeEvidenceAllowed(change, context, offered, userTexts) {
  if (typeof change.evidence !== 'string' || !change.evidence.trim()
      || change.evidence.length > 1000 || !userTexts.some(body => textContainsQuote(body, change.evidence))) return false;
  const key = modeReplyKey(change.evidence);
  if (key === 'AMBIGUOUS' || key === 'moze' || key === 'vazi') return false;
  const expected = modeReplyChoices.get(key);
  // Apply the same context check to "Uživo" and "Uživo."/"Onlajn", not only
  // strings shorter than six characters. Longer complete statements retain
  // the existing quote contract and all downstream signed-review checks.
  return expected ? boundedModeReply(change, context, offered, expected) : change.evidence.trim().length >= 3;
}

// History may repair missing metadata, but it cannot undo a newer owned
// choice during an unrelated turn. Draft choices replace the entire saved
// mode set for that service, including removal of one half of BOTH. This
// validates provenance/continuity; it does not infer consent from keywords.
function historicalModeEvidencePreservesOwned(change, context) {
  const current = context.messages.at(-1);
  if (current?.role === 'USER' && typeof current.body === 'string'
      && textContainsQuote(current.body, change.evidence)) return true;
  const key = normalizedClassificationIdentity(change.service);
  const matching = entries => Array.isArray(entries)
    ? entries.filter(entry => normalizedClassificationIdentity(entry?.service) === key) : [];
  const draft = matching(context.serviceModeContext?.draftServices);
  const owned = draft.length ? draft : matching(context.serviceModeContext?.savedServices);
  if (!owned.length) return true;
  const modes = new Set(owned.map(entry => entry.mode));
  if (change.modes.length !== modes.size || !change.modes.every(mode => modes.has(mode))) return false;
  if (!Object.hasOwn(change, 'handoff')) return true;
  const previous = owned.find(entry => entry.mode === 'REMOTE');
  return JSON.stringify(decodeServiceHandoff(change.handoff))
    === JSON.stringify(decodeServiceHandoff(previous?.handoff));
}

/** Quote checks bind a model proposal to owned USER text, not semantic proof of consent.
 * The existing signed review and explicit Save remain the authority for every mode change.
 */
export function inspectWorkerModeRequests(serviceModeChangesJson, context, offered) {
  const userTexts = context.messages.filter(row => row.role === 'USER' && typeof row.body === 'string').map(row => row.body);
  let changes = [];
  // Parse once for both accepted requests and rejected declarations. An invalid
  // declaration must not disappear and look like an unrelated profile edit.
  if (typeof serviceModeChangesJson === 'string' && serviceModeChangesJson.trim() !== '') {
    if (new TextEncoder().encode(serviceModeChangesJson).byteLength > 12288)
      return { requests: new Map(), invalidServices: new Set(offered.keys()), discardedHistoricalServices: new Set() };
    try {
      const value = JSON.parse(serviceModeChangesJson);
      if (!Array.isArray(value) || value.length > 12)
        return { requests: new Map(), invalidServices: new Set(offered.keys()), discardedHistoricalServices: new Set() };
      changes = value;
    } catch {
      return { requests: new Map(), invalidServices: new Set(offered.keys()), discardedHistoricalServices: new Set() };
    }
  }
  const requests = new Map(), declared = new Set(), discardedHistoricalServices = new Set();
  for (const change of changes) {
    const key = normalizedClassificationIdentity(change?.service);
    if (!key || !offered.has(key)) continue;
    // Count BEFORE validating the row: a valid row plus a malformed duplicate
    // is still ambiguous. Keep the key poisoned for every later occurrence.
    if (declared.has(key)) { requests.delete(key); discardedHistoricalServices.delete(key); continue; }
    declared.add(key);
    if (!exact(change, ['service', 'modes', 'evidence', ...(Object.hasOwn(change??{}, 'handoff') ? ['handoff'] : [])]) || !label(change.service)
        || !Array.isArray(change.modes) || change.modes.length < 1 || change.modes.length > 2
        || !change.modes.every(mode) || new Set(change.modes).size !== change.modes.length
        || (Object.hasOwn(change, 'handoff') && (!change.modes.includes('REMOTE') || !decodeServiceHandoff(change.handoff)))
        || !modeEvidenceAllowed(change, context, offered, userTexts)) continue;
    // A well-formed historical declaration that contradicts owned choices is
    // obsolete, not a new unresolved user edit. Preserve the current owned
    // draft through normal catalog validation into the next revision; omitting
    // its hint could otherwise revive an older saved mode on the next turn.
    if (!historicalModeEvidencePreservesOwned(change, context)) {
      discardedHistoricalServices.add(key); continue;
    }
    requests.set(key, change);
  }
  return { requests, invalidServices: new Set([...declared].filter(key => !requests.has(key) && !discardedHistoricalServices.has(key))),
    discardedHistoricalServices };
}

// Retain the existing Map API for supported preservation/recovery callers.
export function workerModeRequests(serviceModeChangesJson, context, offered) {
  return inspectWorkerModeRequests(serviceModeChangesJson, context, offered).requests;
}

/** Finishing adds no execution choice. Keep owned modes; only an unresolved
 * service may recover a quote from earlier USER history, with normal admission
 * still applied by the builder. The current finish phrase is never evidence.
 */
export function workerFinishModeChanges(serviceModeChangesJson, context, currentText) {
  const modes = context.serviceModeContext;
  const owned = new Set([...(modes?.savedServices ?? []), ...(modes?.draftServices ?? [])]
    .map(entry => normalizedClassificationIdentity(entry?.service)));
  const messages = Array.isArray(context.messages) ? context.messages : [];
  const current = messages.at(-1);
  if (current?.role !== 'USER' || current.body !== currentText
      || typeof serviceModeChangesJson !== 'string'
      || new TextEncoder().encode(serviceModeChangesJson).byteLength > 12288) return '[]';
  let changes;
  try { changes = JSON.parse(serviceModeChangesJson); } catch { return '[]'; }
  if (!Array.isArray(changes) || changes.length > 12) return '[]';
  const priorTexts = messages.slice(0, -1).filter(row => row?.role === 'USER' && typeof row.body === 'string').map(row => row.body);
  const blocked = new Set();
  for (const change of changes) {
    const key = normalizedClassificationIdentity(change?.service);
    if (!key || owned.has(key) || typeof change?.evidence !== 'string' || !change.evidence.trim()
        || currentText.includes(change.evidence) || !priorTexts.some(body => body.includes(change.evidence))) blocked.add(key);
  }
  return JSON.stringify(changes.filter(change => !blocked.has(normalizedClassificationIdentity(change?.service))));
}

/** Recover only a wrong CREATE action for an already-existing exact identity.
 * This changes neither offered work nor execution intent and cannot invent an
 * alias, ID or mode. A fresh global EXACT proof and the normal engine gate are
 * required; the caller re-inspects the entire resulting snapshot before capture.
 */
export function recoverWorkerExistingIdentity({ raw, inspection, context, modeContext, catalog }) {
  const unchanged = { output: raw, recoveredCount: 0 };
  if (!['ALLOW', 'CLARIFY'].includes(raw?.safety)
      || modeContext?.revision !== context?.revision
      || catalog?.navigation?.kind !== 'SERVER_QUERIES'
      || !/^[a-f0-9]{32}$/.test(catalog.catalogFingerprint ?? '')
      || !Number.isSafeInteger(catalog.catalogVersion)
      || typeof raw.classificationShadowJson !== 'string'
      || new TextEncoder().encode(raw.classificationShadowJson).byteLength > 24576)
    return unchanged;
  let proposals;
  try {
    proposals = JSON.parse(raw.classificationShadowJson);
  } catch {
    return unchanged;
  }
  if (!Array.isArray(proposals) || proposals.length > 24) return unchanged;
  const skills = Array.isArray(raw.patch?.skills) ? raw.patch.skills : context.candidate.skills;
  const offered = new Map(skills.filter(label).map(service => [normalizedClassificationIdentity(service), service]));
  const requests = workerModeRequests(raw.serviceModeChangesJson, context, offered);
  const duplicate = new Set(), seen = new Set();
  for (const p of proposals) {
    const key = normalizedClassificationIdentity(p?.service) + '|' + p?.mode;
    if (seen.has(key)) duplicate.add(key);
    seen.add(key);
  }
  let recoveredCount = 0;
  const next = proposals.map(p => {
    const identity = normalizedClassificationIdentity(p?.service);
    if (!p || !['CREATE_CHILD', 'CREATE_NEW_BRANCH'].includes(p.action)
        || !mode(p.mode) || !offered.has(identity)
        || p.catalogVersion !== catalog.catalogVersion || duplicate.has(identity + '|' + p.mode)
        || !Array.isArray(p.proposedPath)
        || normalizedClassificationIdentity(p.proposedPath.at(-1)) !== identity
        || !inspection?.issues?.some(issue => issue.code === 'EXISTING_IDENTITY_REQUIRES_REVIEW'
          && issue.action === p.action && issue.mode === p.mode
          && normalizedClassificationIdentity(issue.service) === identity)) return p;
    const exactChecks = catalog.navigation.identityChecks?.filter(check => check.service === identity) ?? [];
    if (exactChecks.length !== 1 || exactChecks[0].categoryIds?.length !== 1) return p;
    const categoryId = exactChecks[0].categoryIds[0];
    const nodes = catalog.categories.filter(node => node.id === categoryId);
    if (nodes.length !== 1 || !nodes[0].modes?.includes(p.mode)) return p;
    const requested = requests.get(identity);
    if (requested) {
      if (!requested.modes.includes(p.mode) || Object.hasOwn(requested, 'handoff')
          && JSON.stringify(decodeServiceHandoff(p.handoff)) !== JSON.stringify(decodeServiceHandoff(requested.handoff))) return p;
    } else {
      // A catalog mode alone is never evidence of a person's execution choice.
      const prior = [...modeContext.savedServices, ...modeContext.draftServices]
        .filter(entry => entry.categoryId === categoryId && entry.mode === p.mode);
      if (prior.length === 0 || prior.some(entry =>
        JSON.stringify(decodeServiceHandoff(entry.handoff)) !== JSON.stringify(decodeServiceHandoff(p.handoff)))) return p;
    }
    const replacement = { ...p, action: 'REUSE_EXISTING', categoryId, parentId: '', proposedPath: [] };
    const verified = reviewClassificationProposal(
      { purpose: 'WORKER_CAPABILITY', service: p.service, mode: p.mode }, catalog,
      { ...replacement, parentId: null });
    if (!verified.accepted || verified.status !== 'REUSE_CANDIDATE') return p;
    recoveredCount++;
    return replacement;
  });
  return recoveredCount
    ? { output: { ...raw, classificationShadowJson: JSON.stringify(next) }, recoveredCount }
    : unchanged;
}

export function preserveWorkerServiceModes({ raw, hints, context, modeContext, catalog }) {
  const { serviceModeChangesJson, ...output } = raw;
  if (!['ALLOW', 'CLARIFY'].includes(output.safety)) return { output, hints: [], preserved: false, preservedServices: [], unresolvedChanges: [] };
  const skills = Array.isArray(output.patch?.skills) ? output.patch.skills : context.candidate.skills;
  const offered = new Map(skills.filter(label).map(service => [normalizedClassificationIdentity(service), service]));
  const requests = workerModeRequests(serviceModeChangesJson, context, offered);
  const knownService = (service, entry) => reviewClassificationProposal({ purpose: 'WORKER_CAPABILITY', service, mode: entry.mode }, catalog,
    { action: 'REUSE_EXISTING', categoryId: entry.categoryId, parentId: null, proposedPath: [],
      reason: 'Preserve the same server-registered service identity.', catalogVersion: catalog.catalogVersion }).accepted;
  const baseline = new Map();
  // Unconfirmed draft hints may include the very drift being corrected. They
  // inform the conversation but must never become preservation authority.
  for (const entries of [modeContext.savedServices]) {
    for (const [key, service] of offered) {
      if (baseline.has(key)) continue;
      // A model replacing an offered label with a registered alias must not
      // turn the same canonical service into an unbounded new capability.
      const prior = entries.filter(entry => normalizedClassificationIdentity(entry.service) === key || knownService(service, entry));
      const unique = [...new Map(prior.map(entry => [entry.categoryId + '|' + entry.mode, entry])).values()];
      if (unique.length) baseline.set(key, unique);
    }
  }
  let preserved = false;
  const result = [], preservedServices = [], unresolvedChanges = [];
  // A quoted change to modes alone must not silently widen a saved physical
  // handoff. The explicit handoff update is separately bound to the same hint.
  const applyRequest = (proposed, request, previous = []) => {
    if (!request || !request.modes.every(value => proposed.some(hint => hint.mode === value))) return null;
    if (Object.hasOwn(request, 'handoff') && !proposed.some(hint => hint.mode === 'REMOTE'
        && JSON.stringify(decodeServiceHandoff(hint.handoff)) === JSON.stringify(decodeServiceHandoff(request.handoff)))) return null;
    return proposed.filter(hint => request.modes.includes(hint.mode)).map(hint => {
      if (hint.mode !== 'REMOTE' || Object.hasOwn(request, 'handoff')) return hint;
      const saved = previous.find(entry => entry.mode === 'REMOTE');
      if (!saved) return hint;
      const { handoff: _proposal, ...rest } = hint;
      return { ...rest, ...(Object.hasOwn(saved, 'handoff') ? { handoff: decodeServiceHandoff(saved.handoff) } : {}) };
    });
  };
  for (const [key] of offered) {
    if (baseline.has(key)) continue;
    const proposed = hints.filter(hint => normalizedClassificationIdentity(hint.service) === key);
    const requested = requests.get(key);
    if (!requested) result.push(...proposed);
    else { const changed = applyRequest(proposed, requested); if (changed) result.push(...changed);
      else unresolvedChanges.push(offered.get(key)); }
  }
  for (const [key, previous] of baseline) {
    // Saved modes for one concrete service must share one canonical leaf.
    // Neither a model hint nor per-mode catalog validation may choose which
    // divergent saved ID to keep. Leave the saved context untouched and make
    // this service unresolved while preserving unrelated services below.
    if (new Set(previous.map(entry => entry.categoryId.toLowerCase())).size !== 1) {
      unresolvedChanges.push(offered.get(key));
      preserved = true;
      continue;
    }
    const proposed = hints.filter(hint => normalizedClassificationIdentity(hint.service) === key);
    const requested = requests.get(key);
    const changed = applyRequest(proposed, requested, previous);
    if (changed) {
      result.push(...changed);
      continue;
    }
    if (requested) unresolvedChanges.push(offered.get(key));
    const service = offered.get(key);
    const retained = previous.map(entry => ({ service, mode: entry.mode, action: 'REUSE_EXISTING', categoryId: entry.categoryId,
      parentId: '', proposedPath: [], reason: 'Preserve the existing service-specific delivery choice during an unrelated profile edit.', catalogVersion: catalog.catalogVersion,
      ...(Object.hasOwn(entry,'handoff') ? {handoff:decodeServiceHandoff(entry.handoff)} : {}) }));
    // Revalidate retained identities against this catalog too. A withdrawn category must not be revived by continuity.
    const valid = retained.every(entry => reviewClassificationProposal({ purpose: 'WORKER_CAPABILITY', service, mode: entry.mode }, catalog,
      { action: entry.action, categoryId: entry.categoryId, parentId: null, proposedPath: [], reason: entry.reason, catalogVersion: entry.catalogVersion }).accepted);
    if (valid) {
      result.push(...retained);
      // Feedback may dismiss an obsolete provider issue only with this actual
      // saved-context provenance, after fresh identity/mode validation. An
      // unsatisfied explicit mode-change request must remain unresolved.
      if (!requested) preservedServices.push(service);
    }
    preserved ||= !valid || proposed.length !== retained.length || proposed.some(hint => !retained.some(entry => entry.mode === hint.mode && entry.categoryId === hint.categoryId
      && JSON.stringify(decodeServiceHandoff(entry.handoff)) === JSON.stringify(decodeServiceHandoff(hint.handoff))));
  }
  return { output, hints: result, preserved, preservedServices, unresolvedChanges };
}

// STAGED: per-service declaration contract for the existing worker interview.
// No live schema or prompt changes until SQL context, signed review and client
// are paired. These functions do not create a declaration or grant eligibility.
export function workerProviderCapacitySchema(schema) {
  return {...schema, properties:{...schema.properties, providerCapacityChangesJson:{type:'STRING'}},
    required:[...new Set([...(schema.required??[]),'providerCapacityChangesJson'])]};
}

export function workerProviderCapacityInstruction() {
  return 'Per-service provider capacity (user declaration, not verified registration): PRIVATE means the user offers this service outside their business or professional activity; BUSINESS means the user offers it in the course of business or professional activity (trader). UNKNOWN is unresolved, never a declaration. '
    + 'Understand the conversation in either Serbian script and ask naturally only for missing or ambiguous facts. An explicit statement can cover multiple services if its scope is clear; do not ask again for services already answered. Never infer capacity from the kind of work, price, experience, frequency, company name, tools, or execution mode. '
    + 'Use the owned saved and draft context; preserve unmentioned declarations. For a new or replaced service, obtain its own explicit declaration; an earlier group answer does not cover later additions. If the user corrects an existing declaration, the latest clear statement wins. Do not claim an APR or identity check. '
    + 'Return providerCapacityChangesJson as a STRING JSON array of {service,capacity,evidence}, or "[]" if none. service exactly matches an effective offered skill; capacity is PRIVATE or BUSINESS; evidence is a verbatim quote from the CURRENT USER message establishing the declaration, in its original script. For a short reply use the immediately preceding scoped question to understand it. Older admitted declarations are already in the owned draft context. Multiple clearly covered services may cite the same quote. No fabricated quotes or declarations. '
    + 'Never put capacity into bio, taxonomy name, or execution mode; never invent a category ID. If a declaration is missing, ask one useful question instead of claiming readiness. Ask it naturally and not in every reply: once you have asked and the user goes on with other details without answering, answer what they said and do not append the same question again; ask once more, for all services still without a declaration, when they want to finish or review, when nothing else is missing, or when a newly added service needs it and you have not asked since. If your previous message already asked it and the user now changes something else (an area, a correction, a detail), only confirm that change in this reply, without the question. It stays required before the profile can be saved. This is a draft; only the existing signed review and explicit Save can confirm it. No automatic activation.';
}

export function inspectWorkerProviderCapacityChanges(raw, context, effectiveSkills, owned = []) {
  // Structural/provenance admission only, not a second semantic classifier.
  // Canonical category binding and stale revision checks belong to SQL.
  if(!Array.isArray(effectiveSkills)||!effectiveSkills.every(s=>typeof s==='string'&&s.trim()&&s.length<=120)
     ||new Set(effectiveSkills).size!==effectiveSkills.length||effectiveSkills.length>12
     ||!Array.isArray(context?.messages)||!Array.isArray(owned))
    return {changes:[],invalidServices:[],valid:false};
  const offered=new Set(effectiveSkills);
  const invalidAll=()=>({changes:[],invalidServices:[...offered],valid:false});
  if(typeof raw!=='string'||raw.length>24000) return invalidAll();
  let rows;
  try { rows=JSON.parse(raw); } catch { return invalidAll(); }
  if(!Array.isArray(rows)||rows.length>12) return invalidAll();
  const current=context.messages.at(-1);
  if(current?.role!=='USER'||typeof current.body!=='string'||!current.body.trim())return invalidAll();
  const changes=new Map(), seen=new Set(), invalid=new Set();
  let malformed=false;
  for(const row of rows){
    if(!row||typeof row!=='object'||Array.isArray(row)||!offered.has(row.service)){malformed=true;continue;}
    const service=row.service;
    if(seen.has(service)){changes.delete(service);invalid.add(service);continue;}
    seen.add(service);
    if(Object.keys(row).length!==3||!Object.hasOwn(row,'capacity')||!Object.hasOwn(row,'evidence')
       ||!['PRIVATE','BUSINESS'].includes(row.capacity)||typeof row.evidence!=='string'
       ||!row.evidence.trim()||row.evidence.length>1000){invalid.add(service);continue;}
    const currentQuote=current.body.includes(row.evidence);
    // The normal path already has current evidence. Only a historical quote
    // needs to inspect earlier messages and the owned declaration.
    if(!currentQuote){
      const previous=context.messages.slice(0,-1).filter(m=>m?.role==='USER'&&typeof m.body==='string'&&m.body.includes(row.evidence));
      const prior=owned.filter(x=>x?.service===service&&['PRIVATE','BUSINESS'].includes(x.capacity));
      if(previous.length!==1||prior.some(x=>x.capacity!==row.capacity)){invalid.add(service);continue;}
    }
    changes.set(service,{service,capacity:row.capacity,evidence:row.evidence});
  }
  return {changes:[...changes.values()],invalidServices:[...invalid],valid:!malformed&&!invalid.size};
}

// The field is issued only by the paired server source. Old prepared turns
// continue with their frozen legacy shape; no independent client-side rollout.
export function readWorkerProviderCapacityContext(context) {
  const raw=context?.providerCapacityContext;
  if(!raw||raw.schemaVersion!=='WORKER_PROVIDER_CAPACITY_CONTEXT_V1'||raw.revision!==context.revision||
     !Array.isArray(raw.services)||raw.services.length>12||!Array.isArray(context.candidate?.skills)||
     raw.services.length!==context.candidate.skills.length)return null;
  const seen=new Set();
  for(const row of raw.services){
    if(!row||typeof row.service!=='string'||!context.candidate.skills.includes(row.service)||seen.has(row.service)||
      !['PRIVATE','BUSINESS','UNKNOWN'].includes(row.capacity)||(row.categoryId!==null&&!uuid(row.categoryId))||
      !Number.isSafeInteger(row.previousRevision)||row.previousRevision<0||row.previousRevision>2147483647)return null;
    seen.add(row.service);
  }
  return raw;
}
/** Provider-only projection: keep service identity and declaration, not SQL revision
 * or transport envelope. The original owned context remains the binding authority. */
export function workerProviderCapacityPromptContext(owned) {
  return owned.services.map(({service, categoryId, capacity}) => ({service, categoryId, capacity}));
}

export function bindWorkerProviderCapacityProposals(raw, context, effectiveSkills, owned) {
  const result=inspectWorkerProviderCapacityChanges(raw,context,effectiveSkills,owned.services);
  // Only current USER evidence can create/change a declaration. A repeated
  // historical quote for an identical, already confirmed owned identity is a
  // no-op, not a new declaration and not a reason to discard independent edits.
  const current=context.messages.at(-1);
  const invalid=new Set(result.invalidServices);
  const changes=[];
  for(const item of result.changes){
    const baseline=owned.services.find(x=>x.service===item.service);
    if(current?.role==='USER'&&current.body.includes(item.evidence)){
      changes.push({...item,categoryId:baseline?.categoryId??null,previousRevision:baseline?.previousRevision??0});
    }else if(!(baseline?.capacity===item.capacity&&uuid(baseline.categoryId)
      &&Number.isSafeInteger(baseline.previousRevision)&&baseline.previousRevision>0)){
      invalid.add(item.service);
    }
  }
  return {changes,valid:result.valid&&!invalid.size,invalidServices:[...invalid]};
}

/** A validation failure is not a new business question from the assistant. */
export function workerProviderCapacityFailureMessage(invalidServices) {
  const service=invalidServices.find(label);
  return (service ? 'Nisam uspeo da potvrdim da li uslugu „'+service+'“ nudite privatno ili poslovno.'
    : 'Nisam uspeo da potvrdim podatak o privatnom ili poslovnom pružanju usluge.')
    +' Ostale jasne izmene ostaju u nacrtu.';

}

const MODE_QUESTION = /(?:^|[^\p{L}])(?:način\p{L}*|daljin\p{L}*|online|onlajn|internet\p{L}*|uživo|licu mesta|dolaz\p{L}*|kod klijent\p{L}*|kod Vas|radionic\p{L}*|predaj\p{L}*|preda\p{L}*|preuzim\p{L}*|preuze\p{L}*|dostav\p{L}*|pošt\p{L}*|kurir\p{L}*)(?=$|[^\p{L}])/iu;

/** WI-30: a rejected mode/handoff change cannot be confirmed, but Gemini's own question about the way of working stays.
 * Any preceding (unconfirmed) claim is dropped; an unrelated question keeps the honest status. */
export function workerModeRejectedReply(message) {
  const question = typeof message === 'string' ? clarificationQuestion(message) : null;
  return question && MODE_QUESTION.test(question) ? question
    : 'Promena načina rada ili predaje nije potvrđena. Ostali jasni podaci ostaju u nacrtu.';
}
