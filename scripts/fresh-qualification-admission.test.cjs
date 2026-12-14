'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { admit, scenarioFor, REPOSITORY, REF, MARKER, RESUME_REF, RESUME_MARKER, CANDIDATE_REF, CANDIDATE_MARKER, RETENTION_REF, RETENTION_MARKER, PROFILE_REF, PROFILE_MARKER, R10_REF, R10_MARKER, AGREEMENT_REF, AGREEMENT_MARKER } = require('./lab/fresh-install-20261211/admit.cjs');
const sha = '1234567890abcdef1234567890abcdef12345678';
const push = () => ({ eventName: 'push', repository: REPOSITORY, ref: REF, sha, head: sha,
  event: { repository: { full_name: REPOSITORY }, ref: REF, after: sha,
    head_commit: { id: sha, message: MARKER }, deleted: false } });

test('isolated qualification admits only the exact reviewed branch, commit and marker', () => {
  assert.equal(admit(push()), true);
  const dispatch = push();
  dispatch.eventName = 'workflow_dispatch';
  dispatch.event.inputs = { reviewed_sha: sha };
  assert.equal(admit(dispatch), true);
  const resume = push();
  resume.ref = resume.event.ref = RESUME_REF;
  resume.event.head_commit.message = RESUME_MARKER;
  assert.equal(admit(resume), true);
  resume.eventName = 'workflow_dispatch';
  resume.event.inputs = { reviewed_sha: sha };
  assert.equal(admit(resume), true);
});

test('each qualification marker is bound to its own branch', () => {
  const original = push();
  original.event.head_commit.message = RESUME_MARKER;
  assert.equal(admit(original), false);
  const resume = push();
  resume.ref = resume.event.ref = RESUME_REF;
  assert.equal(admit(resume), false);
});

test('the isolated WI70 candidate is a separate exact branch/marker and cannot claim current LAB qualification', () => {
  const input = push(); input.ref = input.event.ref = CANDIDATE_REF; input.event.head_commit.message = CANDIDATE_MARKER;
  assert.equal(admit(input), true); assert.equal(scenarioFor(CANDIDATE_REF), 'wi70-candidate');
  assert.equal(scenarioFor(REF), 'current-lab'); assert.equal(scenarioFor(RESUME_REF), 'current-lab');
  assert.equal(scenarioFor('refs/heads/main'), null);
  for (const ref of [REF, RESUME_REF, 'refs/heads/work/wi70-large-export-20261213']) {
    const other = structuredClone(input); other.ref = other.event.ref = ref; assert.equal(admit(other), false);
  }
  for (const marker of [MARKER, RESUME_MARKER, CANDIDATE_MARKER + '\n', 'Checkpoint WI70']) {
    const other = structuredClone(input); other.event.head_commit.message = marker; assert.equal(admit(other), false);
  }
  input.eventName = 'workflow_dispatch'; input.event.inputs = { reviewed_sha: sha };
  assert.equal(admit(input), true); input.head = 'f'.repeat(40); assert.equal(admit(input), false);
});

test('ordinary checkpoints, forks, ref drift, stale checkout and unreviewed dispatch cannot start qualification', () => {
  const mutations = [
    x => { x.repository = 'someone/USKOCI-EAN'; },
    x => { x.event.repository.full_name = 'someone/USKOCI-EAN'; },
    x => { x.ref = 'refs/heads/main'; },
    x => { x.event.ref = 'refs/heads/main'; },
    x => { x.head = 'a'.repeat(40); },
    x => { x.sha = 'short'; },
    x => { x.event.after = 'a'.repeat(40); },
    x => { x.event.head_commit.id = 'a'.repeat(40); },
    x => { x.event.head_commit.message = 'Checkpoint reviewed source'; },
    x => { x.event.head_commit.message += '\n'; },
    x => { x.event.head_commit.message = MARKER + ' extra'; },
    x => { x.event.deleted = true; },
    x => { x.eventName = 'pull_request'; },
    x => { x.eventName = 'workflow_dispatch'; },
    x => { x.eventName = 'workflow_dispatch'; x.event.inputs = { reviewed_sha: 'a'.repeat(40) }; },
    x => { delete x.event.repository; },
    x => { delete x.event.head_commit; },
  ];
  for (const mutate of mutations) {
    const input = push(); mutate(input); assert.equal(admit(input), false);
  }
});

test('terminal task retention uses its exact reviewed source event without claiming the hosted LAB or prior WI70 scenario', () => {
  const input = push(); input.ref = input.event.ref = RETENTION_REF; input.event.head_commit.message = RETENTION_MARKER;
  assert.equal(admit(input), true); assert.equal(scenarioFor(RETENTION_REF), 'need-retention-candidate');
  for (const ref of [REF, RESUME_REF, CANDIDATE_REF, 'refs/heads/work/retention-o10-contract-20261213']) {
    const other = structuredClone(input); other.ref = other.event.ref = ref; assert.equal(admit(other), false);
  }
  for (const marker of [MARKER, RESUME_MARKER, CANDIDATE_MARKER, RETENTION_MARKER + '\n', 'Checkpoint retention']) {
    const other = structuredClone(input); other.event.head_commit.message = marker; assert.equal(admit(other), false);
  }
  input.eventName = 'workflow_dispatch'; input.event.inputs = { reviewed_sha: sha };
  assert.equal(admit(input), true); input.head = 'f'.repeat(40); assert.equal(admit(input), false);
});


test('profile retirement admits only its exact marker and795 scenario, preserving other qualification branches', () => {
  const input = push(); input.ref = input.event.ref = PROFILE_REF; input.event.head_commit.message = PROFILE_MARKER;
  assert.equal(admit(input), true); assert.equal(scenarioFor(PROFILE_REF), 'profile-retired-candidate');
  for (const ref of [REF, RESUME_REF, CANDIDATE_REF, RETENTION_REF, 'refs/heads/work/profile-retired-final-20261213']) {
    const other = structuredClone(input); other.ref = other.event.ref = ref; assert.equal(admit(other), false);
  }
  for (const marker of [MARKER, RESUME_MARKER, CANDIDATE_MARKER, RETENTION_MARKER, PROFILE_MARKER + '\n']) {
    const other = structuredClone(input); other.event.head_commit.message = marker; assert.equal(admit(other), false);
  }
  input.eventName = 'workflow_dispatch'; input.event.inputs = { reviewed_sha: sha };
  assert.equal(admit(input), true); input.head = 'f'.repeat(40); assert.equal(admit(input), false);
});


test('R10 followup requires its own exact branch, source and marker while prior scenarios remain distinct', () => {
  const input = push(); input.ref = input.event.ref = R10_REF; input.event.head_commit.message = R10_MARKER;
  assert.equal(admit(input), true); assert.equal(scenarioFor(R10_REF), 'r10-followup-candidate');
  for (const [ref, marker, scenario] of [
    [REF, MARKER, 'current-lab'], [RESUME_REF, RESUME_MARKER, 'current-lab'],
    [CANDIDATE_REF, CANDIDATE_MARKER, 'wi70-candidate'], [RETENTION_REF, RETENTION_MARKER, 'need-retention-candidate'],
    [PROFILE_REF, PROFILE_MARKER, 'profile-retired-candidate'],
  ]) {
    const wrongBranch = structuredClone(input); wrongBranch.ref = wrongBranch.event.ref = ref;
    assert.equal(admit(wrongBranch), false);
    const wrongMarker = structuredClone(input); wrongMarker.event.head_commit.message = marker;
    assert.equal(admit(wrongMarker), false);
    wrongBranch.event.head_commit.message = marker;
    assert.equal(admit(wrongBranch), true); assert.equal(scenarioFor(ref), scenario);
  }
  for (const mutate of [
    x => { x.event.head_commit.message += '\n'; },
    x => { x.event.ref = PROFILE_REF; },
    x => { x.head = 'f'.repeat(40); },
    x => { x.event.after = 'f'.repeat(40); },
    x => { x.event.head_commit.id = 'f'.repeat(40); },
    x => { x.event.deleted = true; },
    x => { x.event.repository.full_name = 'other/USKOCI-EAN'; },
  ]) { const invalid = structuredClone(input); mutate(invalid); assert.equal(admit(invalid), false); }
  input.eventName = 'workflow_dispatch'; input.event.inputs = { reviewed_sha: sha };
  assert.equal(admit(input), true);
  input.event.inputs.reviewed_sha = 'f'.repeat(40); assert.equal(admit(input), false);
});

test('Agreement native proof requires its exact push marker and cannot start from scoped or dependency markers', () => {
  const input = push(); input.ref = input.event.ref = AGREEMENT_REF; input.event.head_commit.message = AGREEMENT_MARKER;
  assert.equal(admit(input), true);
  assert.equal(scenarioFor(AGREEMENT_REF), 'r10-agreement-content-candidate');
  for (const marker of [
    'Qualify R10 agreement content retention 20261214',
    'Prepare isolated native PostgreSQL dependency lock 20261214',
    R10_MARKER, AGREEMENT_MARKER + '\n', 'Checkpoint Agreement content',
  ]) {
    const invalid = structuredClone(input); invalid.event.head_commit.message = marker;
    assert.equal(admit(invalid), false);
  }
  for (const mutate of [
    x => { x.ref = x.event.ref = R10_REF; },
    x => { x.event.ref = PROFILE_REF; },
    x => { x.head = 'f'.repeat(40); },
    x => { x.event.after = 'f'.repeat(40); },
    x => { x.event.head_commit.id = 'f'.repeat(40); },
    x => { x.event.deleted = true; },
    x => { x.repository = 'other/USKOCI-EAN'; },
    x => { x.event.repository.full_name = 'other/USKOCI-EAN'; },
    x => { x.eventName = 'pull_request'; },
    x => { x.eventName = 'workflow_dispatch'; x.event.inputs = { reviewed_sha: sha }; },
  ]) { const invalid = structuredClone(input); mutate(invalid); assert.equal(admit(invalid), false); }
});
