'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { sqlFixture, id } = require('./r09-public-profiles-batch-fixture.cjs');
const { React, createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');

const read = name => fs.readFileSync(path.join(__dirname, 'sql', name), 'utf8');
const previous = read('wi55_public_profile_no_city_20261205.sql');
const forward = read('wi55_account_completed_count_candidate.sql');
const rollback = read('wi55_account_completed_count_candidate.rollback.sql');
const currentSchema = fs.readFileSync(path.join(__dirname, '../supabase/schema/current/public.rpc_get_public_profile__2fc431d036d8077a.sql'), 'utf8');
const functionDefinition = sql => {
  const match = sql.match(/CREATE OR REPLACE FUNCTION public\.rpc_get_public_profile\(p_profile_id uuid\)[\s\S]*?\bend;\s*\$function\$;?/);
  assert.ok(match, 'complete public profile function must be present');
  return match[0];
};
const bodyMd5 = async db => (await db.query(`select md5(pg_get_functiondef(to_regprocedure('public.rpc_get_public_profile(uuid)'))) as hash`)).rows[0].hash;
const readerAcl = async f => (await f.metadata('public.rpc_get_public_profile(uuid)')).acl;
const expectedAcl = '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}';

test('WI-55 candidate preimage is the checked-in current-schema public reader', () => {
  assert.equal(functionDefinition(currentSchema).replace(/;$/, ''), functionDefinition(previous).replace(/;$/, ''));
});

test('WI-55 forward refuses changed reader body or ACL before replacing it', async () => {
  const f = await sqlFixture({ apply: false });
  try {
    await f.db.exec(functionDefinition(previous));
    assert.equal(await readerAcl(f), expectedAcl);
    await f.db.exec('grant execute on function public.rpc_get_public_profile(uuid) to anon');
    await assert.rejects(f.db.exec(forward), /WI55_ACCOUNT_COMPLETED_PREIMAGE_DRIFT/);
    assert.equal(await bodyMd5(f.db), 'f5a223892782370b4ec7a12fb9e23b62');
    await f.db.exec('revoke execute on function public.rpc_get_public_profile(uuid) from anon');
    await f.db.exec(functionDefinition(previous).replace('v_completed bigint := 0;', 'v_completed bigint := 1;'));
    await assert.rejects(f.db.exec(forward), /WI55_ACCOUNT_COMPLETED_PREIMAGE_DRIFT/);
    await f.db.exec(functionDefinition(previous));
    assert.equal(await readerAcl(f), expectedAcl);
  } finally { await f.db.close(); }
});

test('WI-55 account completed count is the same in both roles; rollback restores the exact prior reader', async () => {
  const f = await sqlFixture({ apply: false });
  try {
    await f.db.exec(functionDefinition(previous));
    assert.equal(await bodyMd5(f.db), 'f5a223892782370b4ec7a12fb9e23b62');
    await f.db.exec(`
      insert into public.app_profiles(id,account_id,profile_status,kind,display_name)
        values ('${id(151)}','${id(10001)}','ACTIVE','WORKER','Ista osoba');
      insert into public.agreements(id,requester_profile_id,worker_profile_id,status)
        values
          ('${id(25001)}','${id(3)}','${id(151)}','COMPLETED'),
          ('${id(25002)}','${id(1)}','${id(151)}','COMPLETED'),
          ('${id(25003)}','${id(1)}','${id(151)}','ACTIVE');
    `);
    await f.asRole('authenticated');
    const beforeRequester = await f.one(id(1));
    const beforeWorker = await f.one(id(151));
    assert.equal(beforeRequester.trust.completedCount, 4);
    assert.equal(beforeWorker.trust.completedCount, 2);
    await f.asRole('postgres');
    await f.db.exec(forward);
    assert.equal(await readerAcl(f), expectedAcl);
    const reader = await f.metadata('public.rpc_get_public_profile(uuid)');
    assert.equal(reader.definer, true);
    assert.deepEqual(reader.config, ['search_path=pg_catalog']);
    await f.asRole('anon');
    await assert.rejects(f.one(id(1)), /permission denied/);
    await f.asRole('service_role', null);
    await assert.rejects(f.one(id(1)), /AUTH_REQUIRED/);
    await f.asRole('authenticated');
    const requester = await f.one(id(1));
    const worker = await f.one(id(151));
    assert.equal(requester.trust.completedCount, 5, 'one agreement involving both roles counts once, not twice');
    assert.equal(worker.trust.completedCount, 5);
    assert.equal((await f.one(id(2))).trust.completedCount, 3);
    assert.equal(requester.trust.ratingAverage, worker.trust.ratingAverage);
    assert.equal(requester.trust.reviewCount, worker.trust.reviewCount);
    await f.asRole('postgres');
    await f.db.exec('grant execute on function public.rpc_get_public_profile(uuid) to anon');
    await assert.rejects(f.db.exec(rollback), /WI55_ACCOUNT_COMPLETED_ROLLBACK_DRIFT/,
      'rollback must refuse a changed public-reader ACL before touching the function');
    await f.db.exec('revoke execute on function public.rpc_get_public_profile(uuid) from anon');
    await f.db.exec(functionDefinition(forward).replace('v_completed bigint := 0;', 'v_completed bigint := 1;'));
    await assert.rejects(f.db.exec(rollback), /WI55_ACCOUNT_COMPLETED_ROLLBACK_DRIFT/,
      'rollback must refuse a changed function body');
    await f.db.exec(functionDefinition(forward));
    await f.asRole('authenticated');
    const session = { user: { id: id(10001) }, accountRevision: 1 };
    const h = createHarness({
      'expo-router': { useFocusEffect: effect => React.useEffect(effect, [effect]) },
      'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
      'src/data/publicProfileClientService.ts': { publicProfileClientService: { javniProfil: async profileId => ({
        profilId: profileId, uloga: 'narucilac', poverenje: { zavrseniBroj: requester.trust.completedCount },
      }) } },
      'src/data/workTrustClientService.ts': { workTrustClientService: { myStats: async () => ({ ok: true, podatak: {
        hasWorkerProfile: true, profileId: id(151), agreementsCompleted: 2,
      } }) } },
      'src/ui/profile/ProfileFigures.tsx': { FigureCell: p => React.createElement('FigureCell', p),
        FigureCellError: p => React.createElement('FigureCellError', p), FigureCellPlaceholder: p => React.createElement('FigureCellPlaceholder', p),
        finishedFigure: count => ({ value: String(count), label: 'završenih' }) },
      'src/ui/profile/ProfileStats.tsx': { ReliabilityFigure: p => React.createElement('ReliabilityFigure', p) },
    });
    h.native.AppState = { currentState: 'active', addEventListener: () => ({ remove() {} }) };
    const C = h.load('src/ui/profile/ProfileWorkSummary.tsx').ProfileWorkSummary;
    const ui = await mount(C, { requesterProfileId: id(1), workerProfileId: id(151) });
    try {
      assert.equal(nodes(ui, node => node.props.testID === 'profile-work-summary')[0].props.figure.value, '5',
        'own profile must not add WORKER completed count to the account-wide public count');
    } finally { await unmount(ui); }
    await f.asRole('postgres');
    await f.db.exec(rollback);
    assert.equal(await readerAcl(f), expectedAcl);
    await f.asRole('authenticated');
    assert.equal((await f.one(id(1))).trust.completedCount, 4);
    assert.equal((await f.one(id(151))).trust.completedCount, 2);
  } finally { await f.db.close(); }
});
