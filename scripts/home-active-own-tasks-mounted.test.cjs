'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');

const accountId = '10000000-0000-4000-8000-000000000001';
const taskId = n => `20000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const known = value => ({ kind: 'known', value });
const at = '2026-11-19T10:00:00Z';
const task = (n, status, covered, selectable) => {
  const created = `2026-11-${String(19 - n).padStart(2, '0')}T10:00:00Z`;
  return { id: taskId(n), sortAt: created, created_at: created, updated_at: created, published_at: created,
    status, title: `Zadatak ${n}`, description: '', category: 'Pomoć u kući', revision: 1,
    required_slots: 2, covered_slots: covered, selectable_application_count: selectable,
    marketplace_responses: Array.from({ length: selectable }, (_, i) => ({ id: taskId(100 + n * 10 + i) })),
    mode: 'OFFERS', requester_price_rsd: null, price_basis: null, public_photo_paths: [],
    schedule_kind: 'FLEXIBLE', starts_at: null, ends_at: null, task_country_code: 'RS', task_timezone: 'Europe/Belgrade',
    execution_location_mode: 'STATIONARY', approximate_city: 'Novi Sad', approximate_area: 'Liman',
    approximate_lat: 45.24, approximate_lng: 19.83, need_geography: null, need_requirement_details: null,
    required_skills: [], required_tools: [], required_vehicles: [], required_licenses: [],
    verified_identity_required: false, minimum_experience_years: null };
};

test('Home displays server-owned tasks in choosing, partly filled and agreed phases', async () => {
  const rows = [task(1, 'PUBLISHED', 0, 2), task(2, 'SELECTION', 1, 0), task(3, 'ACTIVE', 2, 0)];
  const payload = { schemaVersion: 1, accountId, asOf: at,
    counts: { total: 3, active: 3, drafts: 0, history: 0, waiting: 1 }, items: rows, freshDraft: null };
  const session = { user: { id: accountId }, accountRevision: 1 };
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({ rpc: () => ({ abortSignal: async () => ({ data: payload, error: null }) }) }) },
    'src/ui/agreements/AgreementTaskCard.tsx': { AgreementTaskCard: 'AgreementTaskCard' },
    'src/ui/system/Skeleton.tsx': { SkeletonList: 'SkeletonList' },
  });
  const service = h.load('src/data/needClientService.ts').needClientService;
  const { composeHome } = h.load('src/data/homeSnapshot.ts');
  let section;
  try { section = known(await service.mojePotrebeZaPocetnu()); }
  catch { section = { kind: 'unavailable' }; }
  const home = composeHome({ needs: section, applications: known([]), agreements: known([]) },
    known({ rows: [], more: 0, asOf: at, ratings: { due: 0, agreementId: null } }), Date.parse(at));
  const noop = () => {};
  const HomePresentation = h.load('src/ui/home/HomePresentation.tsx').HomePresentation;
  const render = overview => mount(HomePresentation,
    { home: overview, active: true, loading: false, refreshing: false, error: false,
      onPublish: noop, onEarn: noop, onProfile: noop, onOpen: noop, onRatings: noop, onMyTasks: noop,
      onMyApplications: noop, onRefresh: noop });
  const tree = await render(home);
  try {
    assert.deepEqual(nodes(tree, node => node.type === 'OwnTaskCard').map(node => node.props.item.stanje),
      ['CEKA_PRIJAVE', 'DELIMICNO_POPUNJENA', 'POPUNJENA']);
    assert.equal(home.partial, false, 'valid active statuses do not turn the Home overview into a failed read');
  } finally { await unmount(tree); }
  const fallback = composeHome({ needs: known(section.value.items), applications: known([]), agreements: known([]) },
    known({ rows: [], more: 0, asOf: at, ratings: { due: 0, agreementId: null } }), Date.parse(at));
  const fallbackTree = await render(fallback);
  try {
    assert.deepEqual(nodes(fallbackTree, node => node.type === 'OwnTaskCard').map(node => node.props.item.stanje),
      ['CEKA_PRIJAVE', 'DELIMICNO_POPUNJENA', 'POPUNJENA'], 'the ungated owner-list route keeps the same active cards');
  } finally { await unmount(fallbackTree); }
});
