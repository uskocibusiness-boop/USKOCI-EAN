import { formatFullCatalogHierarchy, normalizedClassificationIdentity } from './backgroundTaxonomyArchitect.mjs';

const actions = ['REUSE_EXISTING', 'EXTEND_MODE', 'CREATE_CHILD', 'CREATE_NEW_BRANCH', 'NEEDS_CLARIFICATION', 'AMBIGUOUS'];
const fields = ['service', 'mode', 'action', 'categoryId', 'parentId', 'proposedPath', 'ambiguityPrompt', 'reason'];
const record = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const uuidOrEmpty = value => typeof value === 'string' && (value === '' || /^[a-f\d]{8}(-[a-f\d]{4}){3}-[a-f\d]{12}$/i.test(value));
const boundedText = (value, maximum) => typeof value === 'string' && value.length <= maximum && !/[<>\u0000-\u001f]/u.test(value);

// Provider-only metadata. The owned turn writer resolves it to catalog IDs;
// profile activation and task publication still require the business Save.
export function withSinglePassTaxonomySchema(schema) {
  return { ...schema, properties: { ...schema.properties, taxonomyDecisions: {
    type: 'ARRAY', maxItems: 24, items: { type: 'OBJECT', required: fields, properties: {
      service: { type: 'STRING' },
      mode: { type: 'STRING', enum: ['ON_SITE', 'REMOTE', 'UNKNOWN'] },
      action: { type: 'STRING', enum: actions },
      categoryId: { type: 'STRING' }, parentId: { type: 'STRING' },
      proposedPath: { type: 'ARRAY', maxItems: 12, items: { type: 'STRING' } },
      ambiguityPrompt: { type: 'STRING' }, reason: { type: 'STRING' },
    } },
  } }, required: [...(schema.required ?? []), 'taxonomyDecisions'] };
}

export function singlePassTaxonomyInstruction(catalog, purpose, mixedExecution = false) {
  const rules = 'CLASSIFICATION in this response: private taxonomyDecisions only, never assistantMessage/title/description/bio. Server resolves catalog IDs at turn completion; that is not Publish/Save or proof of either write. '
    + 'SEMANTIC MATCHING: infer actual work from current USER message, owned history and confirmed facts; compare meaning across the WHOLE catalog. REUSE/EXTEND_MODE only for equivalent competency (including synonyms), never merely a similar label. LEAF means no children yet, not sufficient specificity. For a broader family when a distinction changes who can perform the work, choose its deepest suitable parent and CREATE_CHILD with the concrete reusable service; otherwise CREATE_NEW_BRANCH if no family fits. Keep subject/language/material technique/equipment distinctions that change competency. Translation and proofreading are different competencies. Size, place, date, price, purpose, delivery or skill level alone do not create children unless competency changes. Examples: bedroom/living-room painting reuse Krečenje i moleraj; car painting differs. Teaching English and teaching French are separate competencies under Časovi stranih jezika. Washer repair is not general appliance repair; washer servicing can reuse equivalent washer repair. Never broaden consent or duplicate branches. decision.service exactly matches effective need.category/offered skill after correction; reusable labels exclude personal/contact/address/price/date data. '
    + 'REUSE_EXISTING: real leaf categoryId with requested mode. EXTEND_MODE: same leaf ID, missing requested mode. Both: parentId="", proposedPath=[]. CREATE_CHILD: deepest suitable real parentId, categoryId="", proposedPath = only the NEW labels below that parent, ending in service, never the parent or its ancestors (parent „Potrčko“ → ["Statiranje"], not ["Potrčko","Statiranje"]; 3–120 characters each). CREATE_NEW_BRANCH: empty IDs, complete new path ending in service. Never invent UUIDs. '
    + 'NEEDS_CLARIFICATION/AMBIGUOUS: only a real work distinction; ambiguityPrompt is the ONE plain-language question also asked in assistantMessage. Otherwise ambiguityPrompt="". Never turn a technical failure into a request to repeat known facts. reason is internal: one short clause, 10–140 characters (longer text is discarded). ';
  const scope = purpose === 'WORKER_CAPABILITY'
    ? 'One decision per new, changed or unresolved offered service/mode; BOTH = ON_SITE + REMOTE with one ID/path. Omit taxonomyDecisions entries for unchanged owned saved or draft identities; the server revalidates and carries them forward. serviceModeChangesJson follows intended modes; mode/handoff edits retain the same valid category ID. Never restore removed services. UNKNOWN only for clarification. '
      + 'Keep distinct competencies separate in serviceChanges, serviceModeChangesJson and taxonomyDecisions (English + French = two offers). Preserve unchanged owned identity, not a broad mistake the CURRENT USER corrects. Scope correction: REPLACE exact old label + ADD each additional explicitly offered competency, verbatim current USER evidence; keep unrelated services and exclusions. Use WORKER_EDIT_SERVICE for combined corrections; no conflicting edits or patch.skills. Never infer omitted modes/expand consent using old quotes. Genuine umbrella ambiguity: one natural work question, not known facts or catalog names. '
    : 'Classify one effective service using typed task_geography, not city alone. The effective need.category must name the specific work, not its family; include the competency-changing detail in that label and taxonomyDecisions. Handoff/location/time/price stay in facts, not taxonomy metadata. Unknown mode: ask about execution and return no decision. '
      + 'Existing category is context, not a ban on correction. Either Serbian script: return decisions for changed work/scope/execution/handoff now, no catalog question. With known service/mode return one decision per turn for server binding unless runtime permits empty taxonomyDecisions for unchanged exact identity. Otherwise reuse same valid ID/path; correct an overbroad family using existing evidence. Never switch branches merely to fill the array. ';
  const effectiveScope = purpose === 'NEED_SERVICE' && mixedExecution ? scope.replace('return one decision per turn for server binding', 'return one decision per allowed execution mode for server binding') + ' For explicitly interchangeable online or physical work, acceptsRemote=true requires ON_SITE and REMOTE for the same service and exactly the same category ID or new path. Never classify different services as one mixed task. Mandatory physical work stays ON_SITE.' : scope;
  if (!catalog?.verifiedComplete) return rules + effectiveScope
    + 'Catalog unavailable: taxonomyDecisions=[]; keep useful facts, do not assume missing categories or promise classification readiness.';
  return rules + effectiveScope + `Complete server catalog, version ${catalog.catalogVersion}. Indented tree nodes: [categoryId LEAF MODES] label ~ aliases. Indentation defines the hierarchy. Use only these existing IDs:\n`
    + formatFullCatalogHierarchy(catalog);
}

export function takeSinglePassTaxonomy(value) {
  if (!record(value)) return { output: value, decisions: [] };
  const { taxonomyDecisions, ...output } = value;
  // A missing/malformed hint must not discard valid conversation facts or cause
  // another paid inference. Missing evidence remains unresolved for review.
  if (!Array.isArray(taxonomyDecisions) || taxonomyDecisions.length > 24
      || new TextEncoder().encode(JSON.stringify(taxonomyDecisions)).length > 49152)
    return { output, decisions: [] };
  const decisions = taxonomyDecisions.filter(item => record(item)
    && Object.keys(item).length === fields.length && fields.every(field => Object.hasOwn(item, field))
    && boundedText(item.service, 120) && item.service.trim().length >= 3
    && ['ON_SITE', 'REMOTE', 'UNKNOWN'].includes(item.mode) && actions.includes(item.action)
    && (item.mode !== 'UNKNOWN' || ['NEEDS_CLARIFICATION', 'AMBIGUOUS'].includes(item.action))
    && uuidOrEmpty(item.categoryId) && uuidOrEmpty(item.parentId)
    && Array.isArray(item.proposedPath) && item.proposedPath.length <= 12
    && item.proposedPath.every(label => boundedText(label, 120) && label.trim().length > 0)
    && boundedText(item.ambiguityPrompt, 500) && boundedText(item.reason, 1000) && item.reason.trim().length >= 10);
  // Do not turn conflicting duplicates into one accepted decision by filtering
  // out the malformed half. Keep useful facts; reject the incomplete metadata.
  return { output, decisions: decisions.length === taxonomyDecisions.length ? decisions : [] };
}

// Already validated model output only; no provider, retry, new authority or
// partial truncation. Leave room for jsonb overhead under the existing 18KB
// capture contract. Oversize metadata must not discard useful dialogue facts.
/** Two alternatives for one task, never two distinct competencies. */
export function needMixedPlanIdentity(proposals) {
  if (!Array.isArray(proposals) || proposals.length !== 2) return false;
  const [a,b]=proposals;
  if (!a || !b || typeof a.service !== 'string' || a.service !== b.service
    || !['ON_SITE','REMOTE'].includes(a.mode) || !['ON_SITE','REMOTE'].includes(b.mode) || a.mode===b.mode) return false;
  const remote = a.mode==='REMOTE'?a:b;
  const onsite = a.mode==='ON_SITE'?a:b;
  if (!remote.handoff || Object.hasOwn(onsite,'handoff')) return false;
  if (['REUSE_EXISTING','EXTEND_MODE'].includes(a.action) && ['REUSE_EXISTING','EXTEND_MODE'].includes(b.action))
    return typeof a.categoryId==='string' && a.categoryId.length===36 && a.categoryId.toLowerCase()===String(b.categoryId).toLowerCase();
  return ['CREATE_CHILD','CREATE_NEW_BRANCH'].includes(a.action) && a.action===b.action &&
    a.parentId===b.parentId && Array.isArray(a.proposedPath) && a.proposedPath.length>0 &&
    JSON.stringify(a.proposedPath)===JSON.stringify(b.proposedPath);
}

export function singlePassCapturePlan(built, catalog) {
  if (!Number.isSafeInteger(built?.catalogVersion) || built.catalogVersion < 1
      || !Array.isArray(built.proposals) || built.proposals.length < 1 || built.proposals.length > 24
      || catalog?.verifiedComplete !== true || catalog.catalogVersion !== built.catalogVersion
      || !Array.isArray(catalog.categories)) return null;
  // Anchors come from the server snapshot, never model-supplied labels. They
  // let SQL validate the referenced identities despite unrelated catalog edits.
  const anchors = [];
  const seen = new Set();
  for (const proposal of built.proposals) {
    let id = ['REUSE_EXISTING', 'EXTEND_MODE'].includes(proposal.action) ? proposal.categoryId
      : proposal.action === 'CREATE_CHILD' ? proposal.parentId : null;
    // Include ancestors so moving/renaming a branch during inference cannot
    // silently change the meaning of an otherwise unchanged leaf ID.
    for (let depth = 0; id && !seen.has(id); depth++) {
      if (depth >= 32) return null;
      const nodes = catalog.categories.filter(node => node.categoryId === id);
      if (nodes.length !== 1 || !boundedText(nodes[0].label, 120)) return null;
      anchors.push({ categoryId: id, label: nodes[0].label, parentId: nodes[0].parentId ?? null });
      seen.add(id);
      id = nodes[0].parentId;
    }
  }
  const trimmedProposals = built.proposals.map(p => ({
    ...p,
    reason: typeof p.reason === 'string' ? p.reason.slice(0, 140) : p.reason,
  }));
  const plan = { catalogVersion: built.catalogVersion, proposals: trimmedProposals, anchors };
  return new TextEncoder().encode(JSON.stringify(plan)).length <= 18000 ? plan : null;
}

// need.category is the owner's human service label. A catalog UUID, a dotted /
// snake_case key or a code is a technical identifier and never a service name
// (DEV 05.11.2026: need.category held a category UUID, so the review fell back to
// an exact-label lookup of that ID and stayed PENDING_CLASSIFICATION).
// Keep in sync with src/features/ai/intake/intakeReviewReadiness.ts.
const TECHNICAL_ID_RE = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
export function humanServiceLabel(value) {
  if (typeof value !== 'string') return null;
  const label = value.trim();
  if (label.length < 3 || label.length > 120 || /[<>{}[\]\\\u0000-\u001f]/u.test(label)) return null;
  if (TECHNICAL_ID_RE.test(label) || !/\p{L}{2}/u.test(label)) return null;
  if (/^[\p{L}\d]+(?:[_.:/#][\p{L}\d]+)+$/u.test(label)) return null;
  if (/^[A-Z\d_-]+$/u.test(label) && /[\d_]/u.test(label)) return null;
  return label;
}

// The one concrete question when a ready NEED interview still has no resolved
// service decision. Never a dead end and never a request to repeat known facts.
export function serviceConfirmationQuestion(service) {
  const label = humanServiceLabel(service);
  return label
    ? `Da li je „${label}“ tačan opis posla koji Vam treba? Ako nije, opišite posao svojim rečima.`
    : 'Kako biste jednom rečenicom opisali posao koji Vam treba?';
}

// Shared by the request-local reminder and the post-provider fallback. Exact
// means the same normalized label or registered alias, never array order or a
// lossy spelling heuristic. The returned identity is still a proposal to SQL.
export function needCatalogIdentity(catalog, service) {
  const key = normalizedClassificationIdentity(service);
  const matches = catalog?.verifiedComplete && key ? catalog.byNormalizedKey?.get(key) ?? [] : [];
  return { leaf: matches.length === 1 && matches[0].isLeaf === true ? matches[0] : null, ambiguous: matches.length > 1 };
}

// Per-turn runtime reminder (request-local, never cached). The server can bind
// an unchanged, unambiguous existing identity without redundant provider output.
// A changed scope or an unresolved semantic choice still requires a decision.
export function needClassificationReminder(category, mode, catalog, allowReuse = true) {
  if (typeof category !== 'string' || category.trim().length < 3) return '';
  const label = humanServiceLabel(category);
  if (!label) return 'Sačuvana need.category je tehnički identifikator, ne naziv usluge. U ovom odgovoru predložite need.category kao prirodan naziv posla iz opisa (nikada ID ili šifru).' + (catalog?.verifiedComplete ? ' Za nju vratite taxonomyDecisions.' : ' Katalog je nedostupan; taxonomyDecisions=[].');
  if (!catalog?.verifiedComplete || !['ON_SITE','REMOTE','BOTH'].includes(mode)) return '';
  const modes = mode === 'BOTH' ? ['ON_SITE','REMOTE'] : [mode];
  const { leaf } = needCatalogIdentity(catalog, label);
  if (allowReuse && modes.every(m => leaf?.modes?.includes(m)))
    return `Usluga ovog zadatka je „${label}“ (${mode}) sa jednoznačnim poklapanjem u katalogu. Ako se usluga, obim, način rada i predaja ne menjaju, vratite taxonomyDecisions=[]; server će ponovo proveriti poklapanje. Ako se menjaju, vratite novu odluku.`;
  return mode === 'BOTH' ? `Usluga ovog zadatka je „${label}“. Vratite dve odluke, ON_SITE i REMOTE, za isti ID ili putanju. Ako se ništa nije promenilo, ponovite istu odluku za oba načina.`
    : `Usluga ovog zadatka je „${label}“ (${mode}). taxonomyDecisions u ovom odgovoru mora da sadrži tačno jednu odluku za nju; ako se ništa nije promenilo, ponovite istu odluku.`;
}

const PREMATURE_READINESS_OR_SAVE_RE = /sve je spremno|spremno za|vaš profil je sačuvan|profil je sačuvan|profil je aktiviran|zadatak je objavljen|želite li da objavite|odgovarajuću kategoriju|opis ostaje u nacrtu|^proverite sledeći korak\.$/iu;

// Missing classification cannot turn a model's acknowledgement into a ready
// card invitation. Keep real questions and every guarded business fact. This
// message grants no authority: signed server review still owns actual readiness.
// `serviceHint` (Need only): the effective service. A known description needs
// technical status, not another human confirmation of the same description.
export function withUnresolvedSinglePassReply(turn, built, plan, serviceHint, technicalMessage = '') {
  if (!['ALLOW', 'CLARIFY'].includes(turn?.safety) || plan &&
      !built?.clarifications?.length && !built?.failures?.length && !built?.unresolvedServices?.length) return turn;
  // Only the Worker builder emits this list, after validating current quoted
  // requests and saved/draft choices. A catalog/provider failure is not a
  // reason to make the person repeat an already stated mode. Ask one exact
  // service so its next short answer can bind to that service alone.
  const unconfirmedService = Array.isArray(built?.unconfirmedModeServices)
    ? built.unconfirmedModeServices.find(service => boundedText(service, 120) && service.trim().length >= 3) : null;
  // Need passes a string (possibly empty when its stored category was a
  // technical ID); Worker passes nothing and keeps its own fallback.
  const knownService = humanServiceLabel(serviceHint);
  const serviceQuestion = typeof serviceHint === 'string' && !knownService ? serviceConfirmationQuestion(serviceHint) : null;
  const question = built?.clarifications?.[0]?.ambiguityPrompt
    || (unconfirmedService ? `Da li uslugu „${unconfirmedService}“ pružate na lokaciji, onlajn ili na oba načina?` : null);
  // An ordinary question can still collect a missing business fact. An internal
  // REVIEW invitation, however natural the prose, cannot certify an absent plan.
  // A validated work distinction takes precedence over a generic invitation.
  if (!question && turn.dialogue?.next === 'ANSWER') return turn;
  if (!question && turn.dialogue?.next !== 'REVIEW' && turn.assistantMessage.includes('?')) return turn;
  // A complete semantic proposal still awaits SQL's catalog decision. Neither
  // READY nor failure is known here. This reply is stored/delivered only after
  // the durable completion; acknowledge conversation data, never profile Save.
  const pendingSemanticOnly = Array.isArray(plan?.proposals)
    && Array.isArray(built?.clarifications) && built.clarifications.length === 0
    && Array.isArray(built?.failures) && built.failures.length === 0
    && Array.isArray(built?.unconfirmedModeServices) && built.unconfirmedModeServices.length === 0
    && Array.isArray(built?.unresolvedServices) && built.unresolvedServices.length > 0
    && built.unresolvedServices.every(service => plan.proposals.some(proposal => proposal.service === service
      && ['REUSE_EXISTING', 'EXTEND_MODE'].includes(proposal.action)));
  const cleanMessage = typeof turn.assistantMessage === 'string' ? turn.assistantMessage.trim() : '';
  if (!question && pendingSemanticOnly && turn.dialogue?.next !== 'REVIEW'
      && cleanMessage.length > 0 && !PREMATURE_READINESS_OR_SAVE_RE.test(cleanMessage)) {
    return turn.dialogue ? { ...turn, dialogue: { ...turn.dialogue, next: 'ACK', questionKey: 'NONE' } } : turn;
  }
  // An absent or failed plan does not prove that a human fact is missing.
  // Preserve the known description and the signed review gate.
  const knownServiceFailure = knownService
    ? 'Povezivanje usluge zahteva dodatnu proveru. Ne morate ponavljati opis posla.' : '';
  if (!question && !pendingSemanticOnly && (technicalMessage || knownServiceFailure)) {
    return { ...turn, assistantMessage: technicalMessage || knownServiceFailure,
      ...(turn.dialogue ? { dialogue: { ...turn.dialogue, next: 'ACK', questionKey: 'NONE' } } : {}) };
  }
  const fallbackQuestion = !question && !pendingSemanticOnly ? serviceQuestion : null;
  return { ...turn, assistantMessage: question || (pendingSemanticOnly ? 'U redu, zabeležio sam 🙂 Ako želite još nešto da dodate ili promenite, slobodno recite.'
    : fallbackQuestion ?? 'Hvala, sve sam zapisao 🙂 Pregled još nije spreman, ali ne morate ništa da ponavljate.'),
    ...(turn.dialogue ? { dialogue: { ...turn.dialogue, next: question || fallbackQuestion ? 'CLARIFY' : 'ACK', questionKey: 'NONE' } } : {}) };
}

// The public/mobile completion envelope stays unchanged. A resolved catalog ID
// is not a published task, an activated profile or saved worker consent.
export function singlePassCompletion(envelope) {
  if (!record(envelope) || Object.keys(envelope).length !== 2
      || !Object.hasOwn(envelope, 'completion') || !record(envelope.firstPlan)
      || !record(envelope.completion)) throw new Error('AI_FIRST_PLAN_RECEIPT_INVALID');
  const turn = envelope.completion.turn ?? envelope.completion;
  const receipt = envelope.firstPlan;
  if (turn.state === 'SUCCEEDED') {
    const resolved = Object.keys(receipt).length === 3 && receipt.state === 'RESOLVED'
      && receipt.authority === 'CATALOG_ONLY';
    const deferred = Object.keys(receipt).length === 4 && receipt.state === 'DEFERRED'
      && receipt.authority === 'NONE' && ['SAFETY_UNRESOLVED', 'CATALOG_CHANGED',
        'CATALOG_CONFLICT', 'CATALOG_SAFETY', 'MODE_UNRESOLVED'].includes(receipt.code);
    if ((!resolved && !deferred) || receipt.applicability !== 'NOT_EVALUATED')
      throw new Error('AI_FIRST_PLAN_RECEIPT_INVALID');
  } else if (Object.keys(receipt).length !== 2 || receipt.state !== 'NOT_ELIGIBLE' || receipt.authority !== 'NONE') {
    throw new Error('AI_FIRST_PLAN_RECEIPT_INVALID');
  }
  return envelope.completion;
}
