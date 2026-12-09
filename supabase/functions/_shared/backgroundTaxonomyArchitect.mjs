// Catalog validation for the single interview response: no provider calls here.
// Both intake handlers pass the same complete snapshot and model decisions.
// SQL resolves catalog IDs; business review/Save admits tasks and capabilities.

import { normalizedClassificationIdentity } from './classificationEngine.mjs';
export { normalizedClassificationIdentity };
import { decodeServiceHandoff } from './serviceHandoff.mjs';
import { inspectWorkerModeRequests } from './workerServiceModeContext.mjs';
import { validateBoundCatalogTreeV2 } from './catalogTreeV2.mjs';

// Bounded same-isolate hints/fences, never a substitute for the SQL lifecycle.
// One map slot per conversation/revision, including pending/consumed markers.
const clarificationHintSlots = new Map();
const CLARIFICATION_TTL_MS = 5 * 60 * 1000;
const CLARIFICATION_MAX_SLOTS = 128;
const hintMemoryKey = (conversationId, draftRevision) => JSON.stringify([conversationId, draftRevision]);
function pruneClarificationHints(now = Date.now()) {
  for (const [key, entry] of clarificationHintSlots) {
    if (now < entry.timestamp || now - entry.timestamp >= CLARIFICATION_TTL_MS) clarificationHintSlots.delete(key);
  }
}
function setHintMemorySlot(entry) {
  pruneClarificationHints();
  const key = hintMemoryKey(entry.conversationId, entry.draftRevision);
  clarificationHintSlots.delete(key);
  clarificationHintSlots.set(key, Object.freeze(entry));
  while (clarificationHintSlots.size > CLARIFICATION_MAX_SLOTS) {
    clarificationHintSlots.delete(clarificationHintSlots.keys().next().value);
  }
  return entry;
}
function hintMemorySlot(conversationId, draftRevision) {
  pruneClarificationHints();
  return clarificationHintSlots.get(hintMemoryKey(conversationId, draftRevision));
}
const executionMode = value => value === 'ON_SITE' || value === 'REMOTE';
function recordFailure(failure, failures) {
  failures.push(failure);
  console.warn('TAXONOMY_DECISION_REJECTED', failure.status, failure.code);
}
// PostgreSQL char_length counts codepoints; UTF-16 slice can split an emoji.
const boundedCodepoints = (value, limit) => Array.from(value).slice(0, limit).join('');
function validClarification(decision) {
  return ['NEEDS_CLARIFICATION', 'AMBIGUOUS'].includes(decision?.action)
    && typeof decision.ambiguityPrompt === 'string' && Array.from(decision.ambiguityPrompt.trim()).length >= 8
    && typeof decision.reason === 'string' && decision.reason.trim().length >= 10;
}
function decisionFailure(decision) {
  return ['REUSE_EXISTING', 'EXTEND_MODE'].includes(decision?.action)
    ? { status: 'PROVIDER_PERMANENT_FAILURE', code: 'SEMANTIC_REUSE_ADMISSION_UNAVAILABLE' }
    : { status: 'RETRYABLE_PROVIDER', code: 'PROVIDER_INVALID_DECISION' };
}

/**
 * Semantic reuse is an untrusted proposal for the owned atomic completion
 * and catalog resolver. The complete server snapshot proves an ID and supported mode
 * exist, NOT that the model understood the work correctly. The server-owned
 * resolver validates catalog identity; business review/Save still owns task
 * publication and worker capabilities. This local hint alone is not READY,
 * a global alias or a binder instruction.
 */
function semanticReuseHint(decision, service, mode, catalog) {
  const key = normalizedClassificationIdentity(service);
  if (!['REUSE_EXISTING', 'EXTEND_MODE'].includes(decision?.action) || !key || !executionMode(mode)
      || catalog?.verifiedComplete !== true || !Array.isArray(catalog.categories)
      || decision.parentId !== '' || typeof decision.categoryId !== 'string'
      || normalizedClassificationIdentity(decision.service) !== key
      || decision.mode !== mode || typeof decision.reason !== 'string'
      || decision.reason.trim().length < 10 || decision.reason.length > 1000) return null;
  const matches = catalog.categories.filter(node => node.categoryId === decision.categoryId);
  if (matches.length !== 1 || matches[0].isLeaf !== true
      || !Array.isArray(matches[0].modes)) return null;
  const hasMode = matches[0].modes.includes(mode);
  if (decision.action === 'REUSE_EXISTING' ? !hasMode : hasMode) return null;
  // In one-call intake the model chose an actual ID from the complete tree.
  // A natural label or an ambiguous alias is not a second semantic authority.
  // Saved/draft worker identities are protected separately. The owned SQL turn
  // resolves catalog proposals; profile Save still owns capability admission.
  if (!Array.isArray(decision.proposedPath) || decision.proposedPath.length !== 0) return null;
  return { categoryId: matches[0].categoryId, action: decision.action, reason: decision.reason.trim().slice(0, 900) };
}


/**
 * Deterministic repair of one model taxonomy decision against the verified catalog
 * snapshot, before it becomes a turn hint. The SQL turn resolver defers (and never
 * retries) a hint whose path collides with the catalog, which left reviews in
 * PENDING_CLASSIFICATION forever (DEV 20.11.2026: CREATE_CHILD repeated its parent
 * label as proposedPath[0] → CATALOG_CONFLICT). Repairs, in order:
 *  1. CREATE_*: a service that already exists as exactly one leaf (label/alias,
 *     anywhere) is REUSE_EXISTING, or EXTEND_MODE when only the mode is missing.
 *  2. CREATE_CHILD: drop a leading run of labels naming parentId or its ancestors.
 *  3. CREATE_*: when an intermediate label is an existing node, re-anchor below the
 *     deepest such node (CREATE_CHILD) so no existing label is walked twice.
 *  4. REUSE_EXISTING/EXTEND_MODE: align the action with the leaf's actual modes.
 * Pure and local: no model call, catalog write or new authority. SQL still validates
 * IDs, modes, risk triage and the catalog version; owner review still owns publish.
 */
export function normalizeTaxonomyDecision(decision, catalog) {
  if (!decision || typeof decision !== 'object' || !Array.isArray(catalog?.categories)) return decision;
  const byId = new Map(catalog.categories.map(node => [node.categoryId, node]));
  const keyed = identity => (catalog.byNormalizedKey?.get(identity)
    ?? catalog.categories.filter(node => normalizedClassificationIdentity(node.label) === identity
      || (node.aliases ?? []).some(alias => normalizedClassificationIdentity(alias) === identity)));
  const modeAction = (node, mode) => node.modes.includes(mode) ? 'REUSE_EXISTING' : 'EXTEND_MODE';
  const asReuse = node => ({ ...decision, action: modeAction(node, decision.mode), categoryId: node.categoryId,
    parentId: '', proposedPath: [] });
  const executable = decision.mode === 'ON_SITE' || decision.mode === 'REMOTE';
  if (['REUSE_EXISTING', 'EXTEND_MODE'].includes(decision.action)) {
    const node = byId.get(decision.categoryId);
    return executable && node?.isLeaf === true && Array.isArray(node.modes) && decision.action !== modeAction(node, decision.mode)
      ? { ...decision, action: modeAction(node, decision.mode) } : decision;
  }
  if (!['CREATE_CHILD', 'CREATE_NEW_BRANCH'].includes(decision.action) || !Array.isArray(decision.proposedPath)) return decision;
  const serviceKey = normalizedClassificationIdentity(decision.service);
  if (!serviceKey) return decision;
  const existing = keyed(serviceKey);
  if (existing.length === 1 && existing[0].isLeaf === true && Array.isArray(existing[0].modes) && executable) return asReuse(existing[0]);
  if (existing.length) return decision; // An ambiguous or grouping identity stays for SQL to refuse.
  let parentId = decision.action === 'CREATE_CHILD' ? decision.parentId : '';
  let path = decision.proposedPath.filter(label => typeof label === 'string');
  if (path.length !== decision.proposedPath.length) return decision;
  if (parentId) {
    const chain = new Set();
    for (let id = parentId, depth = 0; id && byId.has(id) && depth < 32; depth++) {
      const identity = normalizedClassificationIdentity(byId.get(id).label);
      if (identity) chain.add(identity);
      id = byId.get(id).parentId ?? null;
    }
    let start = 0;
    while (start < path.length - 1 && chain.has(normalizedClassificationIdentity(path[start]))) start++;
    path = path.slice(start);
  }
  // Deepest existing intermediate node becomes the parent; its descendants in the
  // path must also be new. A label naming several nodes is ambiguous: leave it.
  for (let i = path.length - 2; i >= 0; i--) {
    const nodes = keyed(normalizedClassificationIdentity(path[i]));
    if (!nodes.length) continue;
    if (nodes.length !== 1) return decision;
    parentId = nodes[0].categoryId; path = path.slice(i + 1);
    break;
  }
  if (path.length === decision.proposedPath.length && parentId === (decision.action === 'CREATE_CHILD' ? decision.parentId : '')) return decision;
  return { ...decision, action: parentId ? 'CREATE_CHILD' : 'CREATE_NEW_BRANCH', categoryId: '', parentId, proposedPath: path };
}

/** Compatibility name used by the first CREATE_CHILD repair. */
export const normalizeCreateChildDecision = normalizeTaxonomyDecision;

// Model-generated structural paths are proposals; SQL validates every node.
// Reject malformed paths instead of silently shortening them.
function checkedNewPath(decision, service) {
  const raw = decision?.proposedPath;
  if (!Array.isArray(raw) || raw.length === 0) return null;
  const expected = normalizedClassificationIdentity(service);
  if (!expected) return null;
  const path = [], seen = new Set();
  for (const part of raw) {
    if (typeof part !== 'string') return null;
    const label = part.trim(), identity = normalizedClassificationIdentity(label);
    if (!identity || Array.from(label).length > 120
        || /[<>\u0000-\u001f]/u.test(label) || seen.has(identity)) return null;
    seen.add(identity);
    path.push(label);
  }
  if (normalizedClassificationIdentity(path[path.length - 1]) !== expected
      || new TextEncoder().encode(JSON.stringify(path)).length > 16000) return null;
  return path;
}

export function hintDraftRevision(value) {
  return Number.isSafeInteger(value) && value >= 0 ? value : null;
}

export function taskTaxonomyMode(geography) {
  if (geography && Object.hasOwn(geography,'acceptsRemote')) {
    if (typeof geography.acceptsRemote !== 'boolean') return null;
    if (geography.acceptsRemote) return ['STATIONARY','AREA_BASED'].includes(geography.mode) ? 'BOTH' : null;
  }
  if (geography?.mode === 'REMOTE') return 'REMOTE';
  if (['STATIONARY', 'POINT_TO_POINT', 'MULTI_STOP', 'AREA_BASED'].includes(geography?.mode)) return 'ON_SITE';
  return null;
}

export function taskTaxonomyScope({ priorCategory, category, priorDescription, proposedDescription }) {
  if (typeof proposedDescription === 'string') return proposedDescription;
  // A new service must not be classified using the old task's scope. A scope
  // already gathered before the first category is still useful.
  if (typeof priorCategory === 'string' && typeof category === 'string' &&
      normalizedClassificationIdentity(priorCategory) !== normalizedClassificationIdentity(category)) return '';
  return typeof priorDescription === 'string' ? priorDescription : '';
}

function stableTaxonomyValue(value) {
  if (Array.isArray(value)) return value.map(stableTaxonomyValue);
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort()
    .map((key) => [key, stableTaxonomyValue(value[key])]));
  return value;
}

export function taskClassificationFingerprint({ service, scopeSummary, mode, handoff }) {
  const normalizedService = normalizedClassificationIdentity(service);
  if (!normalizedService || !['ON_SITE','REMOTE','BOTH'].includes(mode)) return null;
  const normalizedScope = typeof scopeSummary === 'string'
    ? scopeSummary.normalize('NFKC').trim().replace(/\s+/gu,' ').toLocaleLowerCase('sr') : '';
  const normalizedHandoff = mode === 'REMOTE' || mode === 'BOTH' ? (decodeServiceHandoff(handoff) ?? null) : null;
  return JSON.stringify(stableTaxonomyValue({ service: normalizedService, scope: normalizedScope, mode, handoff: normalizedHandoff }));
}

export function workerSkillsFingerprint(skills) {
  if (!Array.isArray(skills)) return null;
  return [...new Set(skills.map(normalizedClassificationIdentity).filter(Boolean))].sort().join('|');
}

export function storeClarificationHint(conversationId, draftRevision, hint) {
  if (!conversationId) return;
  draftRevision = hintDraftRevision(draftRevision);
  if (draftRevision === null) return;
  setHintMemorySlot({
    service: hint.service, mode: hint.mode, ambiguityPrompt: hint.ambiguityPrompt, reason: hint.reason,
    conversationId,
    draftRevision,
    consumed: false,
    timestamp: Date.now(),
  });
}

export function getUnconsumedClarificationHint(conversationId, draftRevision) {
  if (!conversationId) return null;
  draftRevision = hintDraftRevision(draftRevision);
  if (draftRevision === null) return null;
  const found = hintMemorySlot(conversationId, draftRevision);
  if (!found || found.consumed) return null;
  const key = hintMemoryKey(conversationId, draftRevision);
  clarificationHintSlots.delete(key);
  clarificationHintSlots.set(key, found); // LRU only; never renew the timestamp.
  return found;
}

export function consumeClarificationHint(conversationId, draftRevision, service) {
  if (!conversationId) return;
  draftRevision = hintDraftRevision(draftRevision);
  if (draftRevision === null) return;
  const previous = hintMemorySlot(conversationId, draftRevision);
  // Replace the fence even when the named service differs. Confirmed consume
  // drops the private text; an unrelated current hint keeps its original age.
  setHintMemorySlot(previous && !previous.consumed && service && previous.service !== service
    ? { ...previous }
    : { conversationId, draftRevision, consumed: true, timestamp: Date.now() });
}

const trimSqlSpaces = value => typeof value === 'string' ? value.replace(/^ +| +$/g, '') : value;

// In-memory clarification hints (0 database roundtrips per turn).
// DB RPC calls (rpc_taxonomy_*_turn_hint_*) are retired to eliminate turn latency.
export async function persistClarificationHint(_rpc, hint) {
  if (!hint?.conversationId) return false;
  const draftRevision = hintDraftRevision(hint.draftRevision);
  if (draftRevision === null) return false;
  const reason = typeof hint.reason === 'string'
    ? trimSqlSpaces(boundedCodepoints(trimSqlSpaces(hint.reason), 300)) || null
    : hint.reason ?? null;
  const normalizedHint = {
    ...hint,
    draftRevision,
    service: trimSqlSpaces(hint.service),
    mode: hint.mode ?? null,
    ambiguityPrompt: trimSqlSpaces(hint.ambiguityPrompt),
    reason,
  };
  setHintMemorySlot({
    ...normalizedHint,
    consumed: false,
    timestamp: Date.now(),
  });
  return true;
}

export async function persistConsumeClarificationHint(_rpc, conversationId, draftRevision, service) {
  draftRevision = hintDraftRevision(draftRevision);
  if (!conversationId || draftRevision === null) return false;
  consumeClarificationHint(conversationId, draftRevision, service);
  return true;
}

export async function fetchUnconsumedClarificationHint(_rpc, conversationId, draftRevision) {
  return getUnconsumedClarificationHint(conversationId, draftRevision);
}

export function runInBackground(promise) {
  const safe = Promise.resolve(promise).catch(() => {
    // Exception text may contain provider/user data. Logging must also remain
    // non-fatal: this promise is deliberately detached from the foreground.
    try { console.warn('BG_TAXONOMY_ARCHITECT_WARN', 'FAILED'); } catch { /* Non-fatal telemetry. */ }
  });
  if (typeof globalThis.EdgeRuntime?.waitUntil === 'function') {
    globalThis.EdgeRuntime.waitUntil(safe);
    return Promise.resolve();
  }
  return safe;
}

export function indexFullCatalog(catalogVersion, catalogFingerprint, categories, verifiedComplete = false) {
  const byNormalizedKey = new Map();
  for (const cat of categories) {
    const labelKey = normalizedClassificationIdentity(cat.label);
    if (labelKey) {
      const list = byNormalizedKey.get(labelKey) ?? [];
      list.push(cat);
      byNormalizedKey.set(labelKey, list);
    }
    for (const alias of cat.aliases ?? []) {
      const aliasKey = normalizedClassificationIdentity(alias);
      if (aliasKey) {
        const list = byNormalizedKey.get(aliasKey) ?? [];
        if (!list.includes(cat)) list.push(cat);
        byNormalizedKey.set(aliasKey, list);
      }
    }
  }

  return {
    catalogVersion,
    catalogFingerprint,
    categories,
    byNormalizedKey,
    verifiedComplete,
  };
}

// Isolate-local RAM cache; a verified snapshot is immutable and formatted once.
// Generation fences ensure that invalidation cannot resurrect a retired snapshot.
let memoryCachedCatalog = null;
let catalogLoadingFlight = null;
let catalogGeneration = 0;
const catalogHierarchies = new WeakMap();
const CATALOG_RAM_CACHE_TTL_MS = 60 * 60 * 1000; // 1 hour

function verifiedCatalogFromNodes(catalogVersion, catalogFingerprint, nodes) {
  const snapshot = Object.freeze(nodes.map(node => Object.freeze({
    ...node,
    ...Object.fromEntries(['aliases', 'modes', 'path', 'pathIds']
      .filter(key => Array.isArray(node[key]))
      .map(key => [key, Object.freeze([...node[key]])])),
  })));
  const hierarchy = formatFullCatalogHierarchy({ verifiedComplete: true, categories: snapshot });
  const catalog = Object.freeze(indexFullCatalog(catalogVersion, catalogFingerprint, snapshot, true));
  catalogHierarchies.set(catalog, hierarchy);
  return catalog;
}

export function invalidateCatalogCache() {
  catalogGeneration += 1;
  memoryCachedCatalog = null;
  catalogLoadingFlight = null;
}

export async function loadFullCatalogTree(rpc, signal, { conditionalSnapshot = false } = {}) {
  const assertActive = () => {
    if (signal?.aborted) throw new Error('FULL_CATALOG_ABORTED');
  };
  // One retry for an invalidated generation or a different caller's cancellation.
  // No unbounded retry loop, partial tree, or stale fallback.
  for (let attempt = 0; attempt < 2; attempt++) {
    assertActive();
    const now = Date.now();
    if (!conditionalSnapshot && memoryCachedCatalog && (now - memoryCachedCatalog.cachedAt < CATALOG_RAM_CACHE_TTL_MS)) {
      return memoryCachedCatalog.catalog;
    }
    const generation = catalogGeneration;
    let flight = catalogLoadingFlight;
    if (!flight) {
      flight = { generation, signal, conditionalSnapshot, promise: null };
      const previous = memoryCachedCatalog;
      const ownFlight = flight;
      flight.promise = (async () => {
        try {
          const result = conditionalSnapshot
            ? await fetchConditionalCatalogTree(rpc, signal, previous)
            : { catalog: await fetchFullCatalogTreeFromDb(rpc, signal), contentStamp: null };
          assertActive();
          if (result.catalog?.verifiedComplete && generation === catalogGeneration) {
            memoryCachedCatalog = { ...result, cachedAt: Date.now() };
          }
          return result.catalog;
        } finally {
          if (catalogLoadingFlight === ownFlight) catalogLoadingFlight = null;
        }
      })();
      catalogLoadingFlight = flight;
    }
    try {
      const indexed = await flight.promise;
      assertActive();
      if (generation === catalogGeneration && (!conditionalSnapshot || flight.conditionalSnapshot)) return indexed;
    } catch (error) {
      assertActive();
      if (generation === catalogGeneration && !(flight.signal?.aborted && flight.signal !== signal)) throw error;
    }
  }
  throw new Error('FULL_CATALOG_RELOAD_REQUIRED');
}

function decodeFullCatalogSnapshot(snap) {
  if (snap?.schema === 'CATALOG_TREE_V2') {
    const tree = validateBoundCatalogTreeV2(snap);
    const typedEnvelope = Object.freeze({ ...snap, snapshot: Object.freeze({ ...snap.snapshot,
      nodes: Object.freeze([...tree.byId.values()]) }) });
    // Same isolate cache and existing callers. No V1 alias or leaf identity is
    // constructed for a typed catalog; categoryId is just the stored ID.
    const categories = Object.freeze([...tree.byId.values()].map(n => Object.freeze({
      categoryId:n.id, parentId:n.parentId, kind:n.kind, label:n.label, modes:n.modes,
    })));
    return Object.freeze({ catalogVersion:tree.version, catalogFingerprint:tree.catalogFingerprint,
      categories, verifiedComplete:true, typedEnvelope, byNormalizedKey:new Map() });
  }
  if (!snap || !Number.isSafeInteger(snap.catalogVersion) || snap.catalogVersion < 1
      || typeof snap.catalogFingerprint !== 'string' || !snap.catalogFingerprint
      || !Array.isArray(snap.categories) || !Number.isSafeInteger(snap.count)
      || snap.count !== snap.categories.length) throw new Error('FULL_CATALOG_SNAPSHOT_INVALID');
  const ids = new Set();
  for (const item of snap.categories) {
    if (!item || typeof item.categoryId !== 'string' || !item.categoryId || ids.has(item.categoryId)) {
      throw new Error('FULL_CATALOG_SNAPSHOT_INVALID');
    }
    ids.add(item.categoryId);
  }
  return verifiedCatalogFromNodes(snap.catalogVersion, snap.catalogFingerprint, snap.categories);
}

export function restorePreparedCatalog(catalog) {
  if (!catalog) return null;
  return catalog.schema==='CATALOG_TREE_V2' ? decodeFullCatalogSnapshot(catalog)
    : indexFullCatalog(catalog.catalogVersion,catalog.catalogFingerprint,catalog.categories,true);
}
export function preparedCatalogEnvelope(catalog) {
  return catalog ? catalog.typedEnvelope ?? {catalogVersion:catalog.catalogVersion,catalogFingerprint:catalog.catalogFingerprint,categories:catalog.categories} : null;
}

// With the paired server contract enabled, each new non-recovery turn checks
// the complete content identity; unchanged replies carry no categories at all.
// Never treat admission metadata or a failed check as freshness evidence.
async function fetchConditionalCatalogTree(rpc, signal, previous) {
  const known = previous?.catalog?.verifiedComplete && /^[a-f0-9]{64}$/.test(previous.contentStamp ?? '')
    ? previous.contentStamp : null;
  try {
    const res = await rpc('rpc_taxonomy_fetch_snapshot_if_changed_v1',
      { p_known_content_stamp: known }, signal, 2500);
    if (signal?.aborted) throw new Error('FULL_CATALOG_ABORTED');
    const value = res?.ok ? res.data : res;
    if (value?.schemaVersion !== 'TAXONOMY_CATALOG_CONDITIONAL_SNAPSHOT_V1'
        || typeof value.contentStamp !== 'string' || !/^[a-f0-9]{64}$/.test(value.contentStamp)
        || typeof value.notModified !== 'boolean') throw new Error('FULL_CATALOG_CONDITIONAL_INVALID');
    if (value.notModified) {
      if (!known || value.contentStamp !== known || value.snapshot !== null) {
        throw new Error('FULL_CATALOG_CONDITIONAL_INVALID');
      }
      return { catalog: previous.catalog, contentStamp: known };
    }
    if (value.contentStamp === known) throw new Error('FULL_CATALOG_CONDITIONAL_INVALID');
    const catalog=decodeFullCatalogSnapshot(value.snapshot);
    if (catalog.typedEnvelope && catalog.catalogFingerprint!==value.contentStamp) throw new Error('FULL_CATALOG_CONDITIONAL_INVALID');
    return { catalog, contentStamp: value.contentStamp };
  } catch {
    if (signal?.aborted) throw new Error('FULL_CATALOG_ABORTED');
    if (previous?.catalog?.typedEnvelope) throw new Error('FULL_CATALOG_TYPED_UNAVAILABLE');
    // A mismatched deployment or transient failure may use a freshly verified
    // legacy snapshot. It may not reuse the previous, unverified cache.
    return { catalog: await fetchFullCatalogTreeFromDb(rpc, signal), contentStamp: null };
  }
}

async function fetchFullCatalogTreeFromDb(rpc, signal) {
  const assertActive = () => {
    if (signal?.aborted) throw new Error('FULL_CATALOG_ABORTED');
  };
  assertActive();
  // A snapshot is complete only when its own count matches its actual items;
  // metadata equality alone cannot certify a complete current tree.
  try {
    const snapRes = await rpc('rpc_taxonomy_fetch_snapshot_v1', { p_generation: 1 }, signal, 2500);
    assertActive();
    return decodeFullCatalogSnapshot(snapRes?.ok ? snapRes.data : snapRes);
  } catch {
    // Caller cancellation is not permission to start another catalog read.
    assertActive();
    // Snapshot RPC unavailable, malformed or not yet deployed: use a complete
    // paged walk. Neither path may return an unverified partial result.
  }

  assertActive();
  const metaRes = await rpc('rpc_taxonomy_query_catalog_service', {
    p_query: { operation: 'META', scope: 'ALL', limit: 1 },
  }, signal, 3000);
  assertActive();
  const meta = metaRes?.ok ? metaRes.data : metaRes;
  // Admission metadata omits display/alias labels. An equal pair cannot certify
  // unchanged model input or authorize stale fallback after a failed snapshot.
  // Until the server supplies a complete content stamp, drain the current pages.

  // Fallback: drain EVERY ROOTS and CHILDREN cursor. Limits refuse work instead
  // of silently cutting off a catalog and declaring an absent service new.
  const PAGE_LIMIT = 100, MAX_PAGES = 2048, MAX_NODES = 20000, BATCH = 16;
  let pageReads = 0, catalogVersion = null, catalogFingerprint = null;
  const allNodes = new Map(), queue = [];
  const readPages = async (operation, categoryId = null) => {
    const result = [], cursors = new Set();
    let cursor = null;
    do {
      assertActive();
      if (++pageReads > MAX_PAGES) throw new Error('FULL_CATALOG_PAGE_LIMIT');
      const p_query = { operation, scope: 'ALL', limit: PAGE_LIMIT };
      if (categoryId !== null) {
        p_query.categoryId = categoryId;
        p_query.catalogVersion = catalogVersion;
        p_query.catalogFingerprint = catalogFingerprint;
      }
      if (cursor !== null) p_query.cursor = cursor;
      const response = await rpc('rpc_taxonomy_query_catalog_service', { p_query }, signal, 4000);
      assertActive();
      const page = response?.ok ? response.data : response;
      if (!page || !Array.isArray(page.items)
          || !Number.isSafeInteger(page.catalogVersion) || page.catalogVersion < 1
          || typeof page.catalogFingerprint !== 'string' || !page.catalogFingerprint
          || page.operation !== operation || page.scope !== 'ALL'
          || !Number.isSafeInteger(page.count) || page.count !== page.items.length
          || !Object.hasOwn(page, 'nextCursor')
          || (page.nextCursor !== null
              && (typeof page.nextCursor !== 'string' || !page.nextCursor))) {
        throw new Error('FULL_CATALOG_PAGE_INVALID');
      }
      if (catalogVersion === null) {
        catalogVersion = page.catalogVersion;
        catalogFingerprint = page.catalogFingerprint;
      } else if (page.catalogVersion !== catalogVersion
          || page.catalogFingerprint !== catalogFingerprint) {
        throw new Error('FULL_CATALOG_VERSION_CHANGED');
      }
      for (const item of page.items) {
        if (!item || typeof item.categoryId !== 'string' || !item.categoryId
            || typeof item.isLeaf !== 'boolean'
            || (operation === 'ROOTS' && item.parentId !== null)
            || (operation === 'CHILDREN' && item.parentId !== categoryId)) {
          throw new Error('FULL_CATALOG_ITEM_INVALID');
        }
        result.push(item);
      }
      const next = page.nextCursor;
      if (next !== null) {
        if (cursors.has(next) || page.items.length === 0) {
          throw new Error('FULL_CATALOG_CURSOR_STALLED');
        }
        cursors.add(next);
      }
      cursor = next;
    } while (cursor !== null);
    return result;
  };

  const roots = await readPages('ROOTS');
  assertActive();
  if (meta && Number.isSafeInteger(meta.catalogVersion)
      && (meta.catalogVersion !== catalogVersion
          || meta.catalogFingerprint !== catalogFingerprint)) {
    throw new Error('FULL_CATALOG_META_STALE');
  }
  const accept = item => {
    if (allNodes.has(item.categoryId)) throw new Error('FULL_CATALOG_DUPLICATE_ID');
    if (allNodes.size >= MAX_NODES) throw new Error('FULL_CATALOG_NODE_LIMIT');
    allNodes.set(item.categoryId, item);
    if (!item.isLeaf) queue.push(item.categoryId);
  };
  for (const root of roots) accept(root);
  while (queue.length > 0) {
    assertActive();
    const batch = queue.splice(0, BATCH);
    // Concurrent reads, deterministic insertion in parent/batch order.
    const childLists = await Promise.all(batch.map(id => readPages('CHILDREN', id)));
    assertActive();
    for (let i = 0; i < childLists.length; i++) {
      if (childLists[i].length === 0) throw new Error('FULL_CATALOG_NONLEAF_EMPTY');
      for (const child of childLists[i]) accept(child);
    }
  }

  // A paged walk also needs coherent ancestry before it can claim completeness.
  const completeNodes = [...allNodes.values()];
  assertActive();
  return verifiedCatalogFromNodes(catalogVersion, catalogFingerprint, completeNodes);
}

/**
 * The classifier must see the same parent/child structure regardless of the
 * order in a snapshot or in paged ROOTS/CHILDREN responses. Never infer a
 * hierarchy from indentation on an arbitrary (e.g. alphabetical) list.
 *
 * This is only model input: it grants NO authority to create/reuse a category,
 * change modes, or skip the signed review/save admission.
 */
export function formatFullCatalogHierarchy(catalog) {
  // Only snapshots verified and frozen by this module are memoized. Prepared
  // recovery and arbitrary fixture objects still undergo full validation.
  const cached = catalogHierarchies.get(catalog);
  if (cached !== undefined) return cached;
  if (catalog?.verifiedComplete !== true || !Array.isArray(catalog.categories)
      || catalog.categories.length === 0 || catalog.categories.length > 20000) {
    throw new Error('FULL_CATALOG_HIERARCHY_UNVERIFIED');
  }
  const byId = new Map(), children = new Map();
  for (const node of catalog.categories) {
    const id = node?.categoryId;
    const parentId = node?.parentId ?? null;
    if (typeof id !== 'string' || !id || byId.has(id)
        || !Object.hasOwn(node, 'parentId')
        || (parentId !== null && (typeof parentId !== 'string' || !parentId || parentId === id))
        || typeof node?.label !== 'string' || !node.label.trim()
        || typeof node?.isLeaf !== 'boolean'
        || !Array.isArray(node?.aliases) || !Array.isArray(node?.modes)
        || !node.aliases.every(alias => typeof alias === 'string')
        || !node.modes.every(mode => typeof mode === 'string')) {
      throw new Error('FULL_CATALOG_HIERARCHY_INVALID');
    }
    byId.set(id, { ...node, parentId });
    const siblings = children.get(parentId) ?? [];
    siblings.push(id);
    children.set(parentId, siblings);
  }
  for (const { parentId } of byId.values()) {
    if (parentId !== null && !byId.has(parentId)) throw new Error('FULL_CATALOG_HIERARCHY_ORPHAN');
  }
  const roots = children.get(null) ?? [];
  if (roots.length === 0) throw new Error('FULL_CATALOG_HIERARCHY_CYCLE');
  for (const ids of children.values()) ids.sort();
  const seen = new Set(), lines = [];
  const stack = roots.slice().reverse().map(id => ({ id, pathIds: [], depth: 0 }));
  let totalBytes = 0;
  const encoder = new TextEncoder();
  while (stack.length > 0) {
    const { id, pathIds, depth } = stack.pop();
    if (seen.has(id) || pathIds.length >= 32) throw new Error('FULL_CATALOG_HIERARCHY_CYCLE');
    seen.add(id);
    const node = byId.get(id), nested = children.get(id) ?? [];
    if (node.isLeaf && nested.length !== 0) throw new Error('FULL_CATALOG_HIERARCHY_LEAF_PARENT');
    const nextPathIds = [...pathIds, id];
    const indent = '  '.repeat(depth);
    const modesStr = node.modes && node.modes.length ? node.modes.join(',') : '';
    const leafStr = node.isLeaf ? ' LEAF' : '';
    const aliasStr = node.aliases && node.aliases.length ? ' ~ ' + node.aliases.join(', ') : '';
    const line = `${indent}[${id}${leafStr}${modesStr ? ' ' + modesStr : ''}] ${node.label}${aliasStr}`;
    totalBytes += encoder.encode(line).length + 1;
    if (totalBytes > 350000) throw new Error('FULL_CATALOG_HIERARCHY_TOO_LARGE');
    lines.push(line);
    for (let i = nested.length - 1; i >= 0; i--) {
      stack.push({ id: nested[i], pathIds: nextPathIds, depth: depth + 1 });
    }
  }
  if (seen.size !== byId.size) throw new Error('FULL_CATALOG_HIERARCHY_ORPHAN_OR_CYCLE');
  return lines.join('\n');
}

/** Validate the foreground model's decisions against its exact catalog snapshot.
 * Never fetch a second tree or infer/classify again when evidence is absent.
 */
export async function buildFullTreeTaxonomyProposals({
  items,
  conversationId,
  draftRevision,
  suppliedCatalog: catalog,
  suppliedDecisions,
}) {
  if (!Array.isArray(items) || items.length === 0) return null;
  if (!catalog?.verifiedComplete || !Array.isArray(catalog.categories)) return null;
  if (catalog.typedEnvelope) {
    const proposals=[],clarifications=[],failures=[];
    const expectedItems=items.map(({service,mode})=>({service,mode}));
    const decisions=Array.isArray(suppliedDecisions)?suppliedDecisions:[];
    for(const item of items){
      // MENI TREBA classifies ONE effective service: the decision is paired with the
      // task's own slot by execution mode. The canonical service name chosen by Gemini
      // need not repeat the task's wording (09.12.2026: an exact-name match rejected
      // valid decisions as PROVIDER_INVALID_DECISION).
      const matches=decisions.filter(d=>d.mode===item.mode);
      const d=matches.length===1?matches[0]:null;
      const handoff=item.mode==='REMOTE'?decodeServiceHandoff(item.handoff):undefined;
      if(d&&['NEEDS_CLARIFICATION','AMBIGUOUS'].includes(d.action)&&d.ambiguityPrompt){
        clarifications.push({conversationId,draftRevision,service:item.service,mode:item.mode,action:'NEEDS_CLARIFICATION',
          ambiguityPrompt:d.ambiguityPrompt,reason:d.ambiguityPrompt,createdAt:new Date().toISOString()});
      } else if(d&&['REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH'].includes(d.action)
        && (item.mode!=='REMOTE'||handoff)){
        proposals.push({...d,service:item.service,...(handoff?{handoff}:{})});
      } else if(decisions.length){
        recordFailure({status:'RETRYABLE_PROVIDER',code:'PROVIDER_INVALID_DECISION',service:item.service,mode:item.mode},failures);
      }
    }
    return {catalogVersion:catalog.catalogVersion,purpose:'NEED_SERVICE',expectedItems,proposals,clarifications,
      clarificationHint:clarifications[0]??null,failures};
  }
  const validNodeIds = new Set(catalog.categories.map((c) => c.categoryId));

  const proposals = [];
  const unresolved = [];
  const clarifications = [];
  const failures = [];

  for (const item of items) {
    const service = typeof item?.service === 'string' ? item.service.trim() : '';
    const mode = item?.mode === 'REMOTE' ? 'REMOTE' : item?.mode === 'ON_SITE' ? 'ON_SITE' : null;
    if (!service || service.length < 3 || !mode) continue;
    const norm = normalizedClassificationIdentity(service);
    if (!norm) continue;
    // Unknown physical/digital handoff is not consent to digital delivery.
    const decodedHandoff = mode === 'REMOTE' ? decodeServiceHandoff(item.handoff) : undefined;

    unresolved.push({ service, mode, handoff: decodedHandoff });
  }

  if (unresolved.length > 0) {
    const aiDecisions = Array.isArray(suppliedDecisions) ? suppliedDecisions : [];
    for (const item of unresolved) {
      const norm = normalizedClassificationIdentity(item.service);
      const decisions = aiDecisions.filter(
        (d) => normalizedClassificationIdentity(d?.service) === norm && d?.mode === item.mode
      );
      const decision = decisions.length === 1 ? normalizeTaxonomyDecision(decisions[0], catalog) : null;
      const newPath = checkedNewPath(decision, item.service);
      const reusable = semanticReuseHint(decision, item.service, item.mode, catalog);
      if (validClarification(decision)) {
        const clarification = {
          conversationId: conversationId ?? null,
          draftRevision: draftRevision ?? null,
          service: item.service,
          mode: item.mode,
          action: 'NEEDS_CLARIFICATION',
          ambiguityPrompt: boundedCodepoints(decision.ambiguityPrompt.trim(), 500),
          reason: boundedCodepoints(decision.reason.trim(), 300),
          createdAt: new Date().toISOString(),
        };
        clarifications.push(clarification);
      } else if (reusable) {
        // Preserve the semantic ID for the owned SQL turn resolver.
        proposals.push({
          service: item.service, mode: item.mode, action: reusable.action,
          categoryId: reusable.categoryId, parentId: '', proposedPath: [],
          reason: reusable.reason, catalogVersion: catalog.catalogVersion,
          ...(item.handoff ? { handoff: item.handoff } : {}),
        });
      } else if (newPath && (
        decision?.action === 'CREATE_CHILD' && validNodeIds.has(decision.parentId)
          && decision.categoryId === ''
        || decision?.action === 'CREATE_NEW_BRANCH'
          && decision.parentId === '' && decision.categoryId === ''
      )) {
        // Only a verified existing parent or a deliberately new root is valid.
        // The owned SQL turn resolver, not this builder, performs the write.
        const parentId = decision.parentId;
        const rawReason = typeof decision?.reason === 'string' && decision.reason.trim().length >= 10
          ? decision.reason.trim().slice(0, 900)
          : `Nova specifična usluga „${item.service}“ raspoređena pod odgovarajuću granu kataloga.`;

        proposals.push({
          service: item.service,
          mode: item.mode,
          action: decision.action,
          categoryId: '',
          parentId,
          proposedPath: newPath,
          reason: rawReason,
          catalogVersion: catalog.catalogVersion,
          ...(item.handoff ? { handoff: item.handoff } : {}),
        });
      } else if (aiDecisions.length > 0) {
        recordFailure({ ...decisionFailure(decision), service: item.service, mode: item.mode }, failures);
      }
    }
  }

  return {
    catalogVersion: catalog.catalogVersion,
    proposals,
    clarifications,
    clarificationHint: clarifications[0] ?? null,
    failures,
  };
}

export async function buildWorkerFullTreeTaxonomyProposals({
  skills,
  messages,
  serviceModeContext,
  serviceModeChangesJson,
  conversationId,
  draftRevision,
  suppliedCatalog: catalog,
  suppliedDecisions,
}) {
  const cleanSkills = Array.isArray(skills)
    ? skills.filter((s) => typeof s === 'string' && s.trim().length >= 3).map((s) => s.trim())
    : [];
  if (cleanSkills.length === 0) return null;

  if (!catalog?.verifiedComplete || !Array.isArray(catalog.categories)) return null;
  const typed=Boolean(catalog.typedEnvelope);
  const validNodeIds = new Set(catalog.categories.map((c) => c.categoryId));
  const expectedItems=[];

  // Current-source, server-resolved draft IDs can survive the next question.
  // They remain draft intent: only profile Save grants worker capabilities.
  // A draft edit replaces the whole saved mode set for that service (including
  // an explicit removal of one half of BOTH), never unions old modes back in.
  const savedModes = Array.isArray(serviceModeContext?.savedServices) ? serviceModeContext.savedServices : [];
  const draftModes = Array.isArray(serviceModeContext?.draftServices) ? serviceModeContext.draftServices : [];
  const drafted = new Set(draftModes.map(item => normalizedClassificationIdentity(item?.service)));
  const priorModes = [...savedModes.filter(item => !drafted.has(normalizedClassificationIdentity(item?.service))), ...draftModes];
  const ownedMessages = Array.isArray(messages) ? messages : [];
  const offeredSkills = new Map(cleanSkills.map(service => [normalizedClassificationIdentity(service), service]));
  const { requests, invalidServices: invalidChanges, discardedHistoricalServices } = inspectWorkerModeRequests(
    serviceModeChangesJson, { messages: ownedMessages,
      revision: Number.isSafeInteger(draftRevision) ? draftRevision - 1 : null, serviceModeContext },
    offeredSkills);

  const savedEntriesValid = entries => entries.length > 0
    && new Set(entries.map(entry => entry.categoryId ?? (typed && entry.proposal
      ? JSON.stringify([entry.proposal.action,entry.proposal.parentId,entry.proposal.path]) : null))).size === 1
    && entries.every(entry => entry.categoryId || (typed && entry.proposal))
    && entries.every(entry => executionMode(entry.mode)
      && (!Object.hasOwn(entry, 'handoff') || entry.mode === 'REMOTE' && decodeServiceHandoff(entry.handoff)));
  // Revalidate saved identity against this fresh complete catalog. Unchanged
  // choices do not need a paid opinion (or a new consent inferred by a model).
  // A rejected fresh declaration must still block preservation, never look
  // like an unrelated edit. Preserved draft intent never grants saved authority.
  const preservedIdentities = new Map();
  for (const service of cleanSkills) {
    const norm = normalizedClassificationIdentity(service);
    if (!norm || invalidChanges.has(norm) || requests.has(norm)) continue;
    const matches = typed ? [] : catalog.byNormalizedKey.get(norm) ?? [];
    const saved = priorModes.filter(entry => normalizedClassificationIdentity(entry?.service) === norm);
    if (!savedEntriesValid(saved) || (typed && saved.some(entry=>entry.proposal))) continue;
    const identities = catalog.categories.filter(node => node.categoryId === saved[0].categoryId);
    const identity = identities.length === 1 ? identities[0] : null;
    // The server-owned saved category ID carries the confirmed meaning. A
    // natural service name need not become a global alias just to retain it.
    // Still refuse a removed/non-leaf category, a removed mode, or a catalog
    // name now claiming a different identity. This never grants a new mode.
    if (catalog.verifiedComplete && (typed ? identity?.kind==='SERVICE' : identity?.isLeaf === true)
        && Array.isArray(identity.modes) && saved.every(entry => identity.modes.includes(entry.mode))
        && matches.every(match => match.categoryId === identity.categoryId)) {
      preservedIdentities.set(norm, identity);
    }
  }
  const aiItems = Array.isArray(suppliedDecisions) ? suppliedDecisions : [];
  const failures = [];

  const proposals = [];
  const clarifications = [];
  const seenKeys = new Set();
  const unresolvedServices = [];
  const unconfirmedModeServices = [];
  const legacyUnresolved = new Set(
    (Array.isArray(serviceModeContext?.unresolvedServices) ? serviceModeContext.unresolvedServices : [])
      .map(item => normalizedClassificationIdentity(item))
      .filter(Boolean),
  );

  for (const service of cleanSkills) {
    const norm = normalizedClassificationIdentity(service);
    if (!norm) continue;

    // Ignore unsolicited provider entries for work deliberately not requested.
    const matchingAi = preservedIdentities.has(norm) ? []
      : aiItems.filter((item) => typed ? item?.service===service : normalizedClassificationIdentity(item?.service) === norm);
    const matchingPrior = priorModes.filter((item) => normalizedClassificationIdentity(item?.service) === norm);

    const inferredNewOnSite = !typed && !requests.has(norm) && !invalidChanges.has(norm)
      && matchingPrior.length === 0 && !legacyUnresolved.has(norm)
      && matchingAi.length === 1 && matchingAi[0].mode === 'ON_SITE'
      && ['REUSE_EXISTING', 'EXTEND_MODE', 'CREATE_CHILD', 'CREATE_NEW_BRANCH'].includes(matchingAi[0].action)
      && typeof matchingAi[0].reason === 'string' && matchingAi[0].reason.trim().length >= 10
      ? { service, modes: ['ON_SITE'] }
      : null;
    const requested = requests.get(norm) ?? inferredNewOnSite;
    if (invalidChanges.has(norm)) {
      // A rejected/duplicated fresh declaration is not an unrelated edit. Do
      // not silently resurrect the old mode while that change is unresolved.
      unresolvedServices.push(service);
      recordFailure({ status: 'RETRYABLE_PROVIDER', code: 'WORKER_MODE_REQUEST_INVALID', service }, failures);
      continue;
    }
    const savedValid = savedEntriesValid(matchingPrior);
    const chosenEntries = requested ? requested.modes.map(mode => {
      const saved = savedValid ? matchingPrior.find(entry => entry.mode === mode) : null;
      const handoff = mode === 'REMOTE'
        ? Object.hasOwn(requested, 'handoff') ? decodeServiceHandoff(requested.handoff) : decodeServiceHandoff(saved?.handoff)
        : undefined;
      return { mode, ...(handoff ? { handoff } : {}) };
    }) : savedValid ? matchingPrior : [];
    const addClarification = (decision, mode) => {
      // A question is NOT a completed mode. Keep its service visible to the
      // later review/recovery path, including one unresolved half of BOTH.
      unresolvedServices.push(service);
      clarifications.push({
        conversationId: conversationId ?? null,
        draftRevision: draftRevision ?? null,
        service, mode, action: 'NEEDS_CLARIFICATION',
        ambiguityPrompt: boundedCodepoints(decision.ambiguityPrompt.trim(), 500),
        reason: boundedCodepoints((typed?decision.ambiguityPrompt:decision.reason).trim(), 300), createdAt: new Date().toISOString(),
      });
    };
    if (chosenEntries.length === 0) {
      unresolvedServices.push(service);
      // A legacy skill can lack any owned execution choice. Keep that missing
      // business fact separate from an invalid provider decision or a catalog
      // failure: the user can answer a named-service question, not a status.
      // Conflicting prior identities already contain mode choices. Their
      // technical validation failure must not be reframed as a missing answer.
      if (matchingPrior.length === 0) unconfirmedModeServices.push(service);
      // A valid actual question is distinct from unavailable/malformed output.
      if (matchingAi.length === 1 && (typed ? ['NEEDS_CLARIFICATION','AMBIGUOUS'].includes(matchingAi[0].action)&&Boolean(matchingAi[0].ambiguityPrompt) : validClarification(matchingAi[0]))
          && ['UNKNOWN', 'ON_SITE', 'REMOTE'].includes(matchingAi[0].mode)) {
        addClarification(matchingAi[0], null);
      } else if (aiItems.length > 0) {
        recordFailure({ status: 'RETRYABLE_PROVIDER', code: 'WORKER_MODE_UNCONFIRMED', service }, failures);
      }
      continue;
    }

    for (const chosen of chosenEntries) {
      const dedupeKey = `${norm}|${chosen.mode}`;
      if (seenKeys.has(dedupeKey)) continue;
      seenKeys.add(dedupeKey);

      const decisions = matchingAi.filter(entry => entry.mode === chosen.mode);
      if (typed) {
        // Reuse the SAME owned mode/evidence admission above. The typed
        // branch only replaces lexical category selection, not consent.
        let decision=decisions.length===1?decisions[0]:null;
        const priorId=savedValid?matchingPrior[0].categoryId:null;
        // Reuse the exact previously captured, unconfirmed proposal, not a fake
        // canonical ID or a new classifier. A stale fingerprint requires a fresh
        // model decision; it never silently changes the category or mode.
        const previous=matchingPrior.find(entry=>entry.mode===chosen.mode)?.proposal;
        const hasStaleDraft=matchingPrior.some(entry=>entry.proposal &&
          (entry.proposal.version!==catalog.catalogVersion || entry.proposal.catalogFingerprint!==catalog.catalogFingerprint));
        if(!requested && decisions.length<=1 && previous
          && previous.version===catalog.catalogVersion
          && previous.catalogFingerprint===catalog.catalogFingerprint){
          decision={service,mode:chosen.mode,action:previous.action,
            categoryId:previous.categoryId??'',parentId:previous.parentId??'',
            path:previous.path??[],ambiguityPrompt:''};
        }
        const node=priorId?catalog.categories.find(n=>n.categoryId===priorId&&n.kind==='SERVICE'):null;
        if(decision&&['NEEDS_CLARIFICATION','AMBIGUOUS'].includes(decision.action)&&decision.ambiguityPrompt){
          addClarification(decision,chosen.mode);continue;
        }
        if(!decision&&decisions.length===0&&!previous&&!hasStaleDraft&&node?.modes.includes(chosen.mode)){
          decision={service,mode:chosen.mode,action:'REUSE_EXISTING',categoryId:node.categoryId,parentId:'',path:[],ambiguityPrompt:''};
        }
        if(!decision||!['REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH'].includes(decision.action)
          || (priorId&&(!['REUSE_EXISTING','EXTEND_MODE'].includes(decision.action)||decision.categoryId!==priorId))){
          unresolvedServices.push(service);
          if(aiItems.length||requested)recordFailure({status:'RETRYABLE_PROVIDER',code:'PROVIDER_INVALID_DECISION',service,mode:chosen.mode},failures);
          continue;
        }
        proposals.push({...decision,service,...(chosen.mode==='REMOTE'&&chosen.handoff?{handoff:chosen.handoff}:{})});
        continue;
      }
      const decision = decisions.length === 1 ? normalizeTaxonomyDecision(decisions[0], catalog) : null;
      if (validClarification(decision)) {
        addClarification(decision, chosen.mode);
        continue;
      }
      if (requested && (!['REUSE_EXISTING', 'EXTEND_MODE', 'CREATE_CHILD', 'CREATE_NEW_BRANCH'].includes(decision?.action)
          || typeof decision.reason !== 'string' || decision.reason.trim().length < 10)) {
        unresolvedServices.push(service);
        recordFailure({ status: 'RETRYABLE_PROVIDER', code: 'PROVIDER_INVALID_DECISION', service, mode: chosen.mode }, failures);
        continue;
      }
      // A requested mode/handoff edit is not a request to reclassify the same
      // saved service. Use its owned identity even when its natural label is
      // not a catalog alias; a replacement service is a separate skill change.
      if (requested && savedValid
          && (!['REUSE_EXISTING', 'EXTEND_MODE'].includes(decision.action)
            || decision.categoryId !== matchingPrior[0].categoryId)) {
        unresolvedServices.push(service);
        recordFailure({ status: 'RETRYABLE_PROVIDER', code: 'WORKER_SERVICE_CATEGORY_ID_CONFLICT', service }, failures);
        continue;
      }

      const preservedIdentity = preservedIdentities.get(norm);
      const matches = preservedIdentity ? [preservedIdentity] : catalog.byNormalizedKey.get(norm) ?? [];
      if (matches.length === 1 && !requested) {
        const match = matches[0];
        const hasMode = Array.isArray(match.modes) && match.modes.includes(chosen.mode);
        // Saved continuity cannot repair a changed catalog or extend a mode.
        if (chosen.categoryId !== match.categoryId || !hasMode) {
          unresolvedServices.push(service);
          continue;
        }
        proposals.push({
          service,
          mode: chosen.mode,
          action: 'REUSE_EXISTING',
          categoryId: match.categoryId,
          parentId: '',
          proposedPath: [],
          reason: `Sačuvan je isti serverski ID i način rada za uslugu „${service}“.`,
          catalogVersion: catalog.catalogVersion,
          ...(chosen.mode === 'REMOTE' && chosen.handoff ? { handoff: chosen.handoff } : {}),
        });
      } else {
        const isValidParent = decision?.parentId && validNodeIds.has(decision.parentId);
        // Match Need: a new child may reference an existing parent but never
        // claim an existing category identity in the same model decision.
        const isNewCategory = decision?.categoryId === '';
        const newPath = checkedNewPath(decision, service);
        const isNewRoot = decision?.action === 'CREATE_NEW_BRANCH'
          && decision.parentId === '' && decision.categoryId === '';
        const reusable = requested
          ? semanticReuseHint(decision, service, chosen.mode, catalog) : null;
        if (reusable) {
          // Only a USER-quoted mode can survive as a semantic ID proposal.
          // SQL resolves its catalog identity; profile Save admits capabilities.
          proposals.push({
            service, mode: chosen.mode, action: reusable.action,
            categoryId: reusable.categoryId, parentId: '', proposedPath: [],
            reason: reusable.reason, catalogVersion: catalog.catalogVersion,
            ...(chosen.mode === 'REMOTE' && chosen.handoff ? { handoff: chosen.handoff } : {}),
          });
          unresolvedServices.push(service);
        } else if (requested && newPath && (
          decision?.action === 'CREATE_CHILD' && isValidParent && isNewCategory || isNewRoot
        )) {
          const rawReason = typeof decision.reason === 'string' && decision.reason.trim().length >= 10
            ? decision.reason.trim().slice(0, 900)
            : `Nova specifična usluga „${service}“ raspoređena pod odgovarajuću granu kataloga.`;
          proposals.push({
            service,
            mode: chosen.mode,
            action: decision.action,
            categoryId: '',
            parentId: decision.parentId,
            proposedPath: newPath,
            reason: rawReason,
            catalogVersion: catalog.catalogVersion,
            ...(chosen.mode === 'REMOTE' && chosen.handoff ? { handoff: chosen.handoff } : {}),
          });
        } else {
          // Missing/invalid mode decisions cannot silently disappear when a
          // different mode for the same service already has a proposal.
          unresolvedServices.push(service);
          if (aiItems.length > 0) {
            recordFailure({ ...decisionFailure(decision), service, mode: chosen.mode }, failures);
          }
        }
      }
    }
    // One specific service cannot acquire different canonical IDs or parents
    // because the provider answered ON_SITE and REMOTE separately. Refuse the
    // conflicting hints together; valid unrelated services remain untouched.
    const claimed = proposals.filter(p => normalizedClassificationIdentity(p.service) === norm);
    const identities = claimed.map(p => p.categoryId
      ? JSON.stringify(['EXISTING', p.categoryId])
      : JSON.stringify(['NEW', p.action, p.parentId,
          ...(typed?[p.path]:p.proposedPath.map(normalizedClassificationIdentity))]));
    if (new Set(identities).size > 1) {
      for (let i = proposals.length - 1; i >= 0; i--) {
        if (normalizedClassificationIdentity(proposals[i].service) === norm) proposals.splice(i, 1);
      }
      unresolvedServices.push(service);
      recordFailure({ status: 'RETRYABLE_PROVIDER', code: 'WORKER_SERVICE_CATEGORY_ID_CONFLICT', service }, failures);
    } else if (claimed.length > 0 && chosenEntries.some(entry => !claimed.some(p => p.mode === entry.mode))) {
      // The existing capture RPC stores proposals only. A local unresolved flag
      // cannot protect that boundary: half of BOTH would look like a complete
      // single-mode proposal. Keep this service atomic until all its requested
      // modes are classified; retain its real clarification and other services.
      // This is not consent, a durable retry, or a canonical taxonomy write.
      for (let i = proposals.length - 1; i >= 0; i--) {
        if (normalizedClassificationIdentity(proposals[i].service) === norm) proposals.splice(i, 1);
      }
      unresolvedServices.push(service);
      recordFailure({ status: 'RETRYABLE_PROVIDER', code: 'WORKER_SERVICE_MODE_SET_INCOMPLETE', service }, failures);
    } else if(typed&&claimed.length===chosenEntries.length){
      expectedItems.push(...chosenEntries.map(entry=>({service,mode:entry.mode})));
    }
  }

  return {
    ...(typed?{purpose:'WORKER_CAPABILITY',expectedItems}:{}),
    catalogVersion: catalog.catalogVersion,
    proposals,
    clarifications,
    clarificationHint: clarifications[0] ?? null,
    failures,
    unresolvedServices: [...new Set(unresolvedServices)],
    unconfirmedModeServices: [...new Set(unconfirmedModeServices)],
    discardedHistoricalModeServices: [...discardedHistoricalServices].map(key => offeredSkills.get(key)),
  };
}
