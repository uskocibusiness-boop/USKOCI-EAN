'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), os = require('node:os');
const { execFileSync, spawnSync } = require('node:child_process');
const { admit, scenarioFor, eventScenario, REPOSITORY, REF, MARKER, RESUME_REF, RESUME_MARKER, CANDIDATE_REF, CANDIDATE_MARKER, RETENTION_REF, RETENTION_MARKER, PROFILE_REF, PROFILE_MARKER, R10_REF, R10_MARKER, AGREEMENT_MARKER, AGREEMENT_SCENARIO, PRIVACY_MARKER, PRIVACY_SCENARIO, OPERATIONAL_REF, OPERATIONAL_MARKER, OPERATIONAL_SCENARIO } = require('./lab/fresh-install-20261211/admit.cjs');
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

test('privacy850 clean install requires explicit continuation-branch dispatch and exact reviewed checkout', () => {
  const input = push(); input.eventName = 'workflow_dispatch'; input.ref = input.event.ref = RESUME_REF;
  input.event.inputs = { reviewed_sha: sha, scenario: 'privacy-clean-install' };
  assert.equal(admit(input), true);
  assert.equal(eventScenario(input.eventName, input.event, input.ref), 'privacy-clean-install');
  for (const mutate of [x => { x.head = 'f'.repeat(40); }, x => { x.event.inputs.reviewed_sha = 'f'.repeat(40); },
    x => { x.ref = x.event.ref = REF; }, x => { x.event.inputs.scenario += '\n'; },
    x => { x.repository = 'fork/USKOCI-EAN'; }]) {
    const invalid = structuredClone(input); mutate(invalid); assert.equal(admit(invalid), false);
  }
  input.eventName = 'push'; input.event.head_commit.message = 'privacy-clean-install';
  assert.equal(admit(input), false);
});

test('privacy850 push uses its exact continuation marker and cannot select a historical installer', () => {
  const input = push(); input.ref = input.event.ref = RESUME_REF;
  input.event.head_commit.message = PRIVACY_MARKER;
  assert.equal(admit(input), true);
  assert.equal(eventScenario('push', input.event, RESUME_REF), PRIVACY_SCENARIO);
  assert.equal(scenarioFor(RESUME_REF), 'current-lab', 'the historical branch default is unchanged');
  for (const ref of [REF, CANDIDATE_REF, RETENTION_REF, PROFILE_REF, R10_REF, OPERATIONAL_REF, 'refs/heads/main']) {
    const invalid = structuredClone(input); invalid.ref = invalid.event.ref = ref;
    assert.equal(admit(invalid), false); assert.equal(eventScenario('push', invalid.event, ref), null);
  }
  for (const marker of [PRIVACY_MARKER + '\n', PRIVACY_MARKER + '\r\n', PRIVACY_MARKER + ' ',
    ' ' + PRIVACY_MARKER, PRIVACY_MARKER.toLowerCase(), PRIVACY_SCENARIO, null, [PRIVACY_MARKER]]) {
    const invalid = structuredClone(input); invalid.event.head_commit.message = marker;
    assert.equal(admit(invalid), false); assert.equal(eventScenario('push', invalid.event, RESUME_REF), null);
  }
  for (const mutate of [x => { x.head = 'f'.repeat(40); }, x => { x.event.after = 'f'.repeat(40); },
    x => { x.event.head_commit.id = 'f'.repeat(40); }, x => { x.event.ref = REF; },
    x => { x.event.deleted = true; }, x => { x.event.repository.full_name = 'fork/USKOCI-EAN'; },
    x => { x.repository = 'fork/USKOCI-EAN'; }, x => { x.eventName = 'pull_request'; }]) {
    const invalid = structuredClone(input); mutate(invalid); assert.equal(admit(invalid), false);
  }
  input.event.inputs = { scenario: 'branch-default' };
  assert.equal(eventScenario('push', input.event, RESUME_REF), PRIVACY_SCENARIO,
    'a dispatch input cannot turn the exact privacy marker into current-lab773');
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

test('Agreement812 uses only its exact marker on the continuation branch without changing branch default', () => {
  const input = push(); input.ref = input.event.ref = RESUME_REF;
  input.event.head_commit.message = AGREEMENT_MARKER;
  assert.equal(admit(input), true);
  assert.equal(eventScenario('push', input.event, RESUME_REF), AGREEMENT_SCENARIO);
  assert.equal(scenarioFor(RESUME_REF), 'current-lab');
  assert.equal(scenarioFor(RESUME_REF, RESUME_MARKER), 'current-lab');
  assert.equal(scenarioFor(RESUME_REF, AGREEMENT_MARKER), AGREEMENT_SCENARIO);
  for (const ref of [REF, CANDIDATE_REF, RETENTION_REF, PROFILE_REF, R10_REF,
    'refs/heads/work/r10-agreement-content-20261214', 'refs/heads/main']) {
    const invalid = structuredClone(input); invalid.ref = invalid.event.ref = ref;
    assert.equal(admit(invalid), false); assert.equal(eventScenario('push', invalid.event, ref), null);
  }
  for (const marker of [AGREEMENT_MARKER + '\n', AGREEMENT_MARKER + '\r\n', AGREEMENT_MARKER + ' ',
    ' ' + AGREEMENT_MARKER, AGREEMENT_MARKER.toLowerCase(), 'Checkpoint Agreement content', null, [AGREEMENT_MARKER]]) {
    const invalid = structuredClone(input); invalid.event.head_commit.message = marker;
    assert.equal(admit(invalid), false); assert.equal(eventScenario('push', invalid.event, RESUME_REF), null);
  }
  for (const mutate of [x => { x.head = 'f'.repeat(40); }, x => { x.event.after = 'f'.repeat(40); },
    x => { x.event.head_commit.id = 'f'.repeat(40); }, x => { x.event.ref = R10_REF; },
    x => { x.event.deleted = true; }, x => { x.event.repository.full_name = 'fork/USKOCI-EAN'; }]) {
    const invalid = structuredClone(input); mutate(invalid); assert.equal(admit(invalid), false);
  }
  input.event.inputs = { scenario: 'branch-default' };
  assert.equal(eventScenario('push', input.event, RESUME_REF), AGREEMENT_SCENARIO, 'dispatch input cannot override a push marker');
});

test('dispatch explicitly selects Agreement812 only with the reviewed SHA and rejects malformed or unknown choices', () => {
  const input = push(); input.eventName = 'workflow_dispatch'; input.ref = input.event.ref = RESUME_REF;
  input.event.inputs = { reviewed_sha: sha, scenario: AGREEMENT_SCENARIO };
  assert.equal(admit(input), true); assert.equal(eventScenario(input.eventName, input.event, input.ref), AGREEMENT_SCENARIO);
  for (const requested of ['', null, false, 0, [], {}, 'agreement-content-candidate\n', 'agreement-content', 'current-lab']) {
    const invalid = structuredClone(input); invalid.event.inputs.scenario = requested;
    assert.equal(admit(invalid), false); assert.equal(eventScenario(input.eventName, invalid.event, invalid.ref), null);
  }
  for (const ref of [REF, CANDIDATE_REF, RETENTION_REF, PROFILE_REF, R10_REF]) {
    const invalid = structuredClone(input); invalid.ref = invalid.event.ref = ref;
    assert.equal(admit(invalid), false);
  }
  for (const mutate of [x => { delete x.event.inputs.reviewed_sha; }, x => { x.event.inputs.reviewed_sha = 'f'.repeat(40); },
    x => { x.head = 'f'.repeat(40); }, x => { x.repository = 'fork/USKOCI-EAN'; }]) {
    const invalid = structuredClone(input); mutate(invalid); assert.equal(admit(invalid), false);
  }
  for (const [ref, expected] of [[REF, 'current-lab'], [RESUME_REF, 'current-lab'], [CANDIDATE_REF, 'wi70-candidate'],
    [RETENTION_REF, 'need-retention-candidate'], [PROFILE_REF, 'profile-retired-candidate'], [R10_REF, 'r10-followup-candidate']]) {
    for (const explicit of [false, true]) {
      const original = structuredClone(input); original.ref = original.event.ref = ref;
      original.event.inputs = { reviewed_sha: sha, ...(explicit ? { scenario: 'branch-default' } : {}) };
      assert.equal(admit(original), true);
      assert.equal(eventScenario('workflow_dispatch', original.event, ref), expected);
    }
  }
  for (const event of ['pull_request', 'repository_dispatch', '']) assert.equal(eventScenario(event, input.event, RESUME_REF), null);
});

test('actual admission CLI emits one known scenario output only after successful event and checkout admission', () => {
  const root = path.resolve(__dirname, '..');
  const head = execFileSync('git', ['rev-parse', 'HEAD'], { cwd: root, encoding: 'utf8' }).trim();
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'uskoci-admission-event-'));
  try {
    for (const [eventName, marker, requested, expected] of [
      ['push', AGREEMENT_MARKER, undefined, AGREEMENT_SCENARIO],
      ['push', PRIVACY_MARKER, undefined, PRIVACY_SCENARIO],
      ['push', RESUME_MARKER, undefined, 'current-lab'],
      ['workflow_dispatch', RESUME_MARKER, AGREEMENT_SCENARIO, AGREEMENT_SCENARIO],
      ['workflow_dispatch', RESUME_MARKER, 'privacy-clean-install', 'privacy-clean-install'],
      ['workflow_dispatch', AGREEMENT_MARKER, 'branch-default', 'current-lab'],
      ['push', AGREEMENT_MARKER + '\n', undefined, null],
      ['workflow_dispatch', AGREEMENT_MARKER, AGREEMENT_SCENARIO + '\nscenario=current-lab', null],
    ]) {
      const eventPath = path.join(directory, 'event.json'), outputPath = path.join(directory, 'output');
      fs.writeFileSync(eventPath, JSON.stringify({ repository: { full_name: REPOSITORY }, ref: RESUME_REF,
        after: head, deleted: false, head_commit: { id: head, message: marker },
        inputs: { reviewed_sha: head, ...(requested === undefined ? {} : { scenario: requested }) } }));
      fs.writeFileSync(outputPath, '');
      const result = spawnSync(process.execPath, ['scripts/lab/fresh-install-20261211/admit.cjs'], {
        cwd: root, encoding: 'utf8', env: { ...process.env, GITHUB_EVENT_PATH: eventPath,
          GITHUB_OUTPUT: outputPath, GITHUB_EVENT_NAME: eventName, GITHUB_REPOSITORY: REPOSITORY,
          GITHUB_REF: RESUME_REF, GITHUB_SHA: head },
      });
      if (expected === null) {
        assert.equal(result.status, 1); assert.match(result.stderr, /FRESH_QUALIFICATION_EVENT_NOT_ADMITTED/);
        assert.equal(fs.readFileSync(outputPath, 'utf8'), '', 'rejected event cannot set a downstream scenario');
      } else {
        assert.equal(result.status, 0, result.stderr);
        assert.deepEqual(JSON.parse(result.stdout), { status: 'ADMITTED_LOCAL_QUALIFICATION_ONLY', sha: head, scenario: expected });
        assert.equal(fs.readFileSync(outputPath, 'utf8'), 'scenario=' + expected + '\n');
      }
    }
  } finally { fs.rmSync(directory, { recursive: true, force: true }); }
});

test('operational successor uses only its exact native push marker and rejects dispatch or redirected source', () => {
  const input = push();
  input.ref = input.event.ref = OPERATIONAL_REF;
  input.event.head_commit.message = OPERATIONAL_MARKER;
  assert.equal(admit(input), true);
  assert.equal(eventScenario('push', input.event, OPERATIONAL_REF), OPERATIONAL_SCENARIO);
  assert.equal(scenarioFor(OPERATIONAL_REF), null);
  for (const mutate of [
    x => { x.event.head_commit.message += '\n'; },
    x => { x.event.head_commit.message = AGREEMENT_MARKER; },
    x => { x.ref = x.event.ref = RESUME_REF; },
    x => { x.event.after = 'f'.repeat(40); },
    x => { x.event.deleted = true; },
    x => { x.head = 'f'.repeat(40); },
    x => { x.eventName = 'workflow_dispatch'; x.event.inputs = { reviewed_sha: sha, scenario: OPERATIONAL_SCENARIO }; },
    x => { x.eventName = 'workflow_dispatch'; x.event.inputs = { reviewed_sha: sha, scenario: 'branch-default' }; },
  ]) {
    const other = structuredClone(input); mutate(other);
    assert.equal(admit(other), false);
  }
  const root = path.resolve(__dirname, '..');
  const head = execFileSync('git', ['rev-parse', 'HEAD'], { cwd: root, encoding: 'utf8' }).trim();
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'uskoci-operational-admission-'));
  try {
    const eventPath = path.join(directory, 'event.json'), outputPath = path.join(directory, 'output');
    fs.writeFileSync(eventPath, JSON.stringify({ ...input.event, after: head, head_commit: { id: head, message: OPERATIONAL_MARKER } }));
    fs.writeFileSync(outputPath, '');
    const result = spawnSync(process.execPath, ['scripts/lab/fresh-install-20261211/admit.cjs'], {
      cwd: root, encoding: 'utf8', env: { ...process.env, GITHUB_EVENT_PATH: eventPath, GITHUB_OUTPUT: outputPath,
        GITHUB_EVENT_NAME: 'push', GITHUB_REPOSITORY: REPOSITORY, GITHUB_REF: OPERATIONAL_REF, GITHUB_SHA: head },
    });
    assert.equal(result.status, 0, result.stderr);
    assert.deepEqual(JSON.parse(result.stdout), { status: 'ADMITTED_LOCAL_QUALIFICATION_ONLY', sha: head, scenario: OPERATIONAL_SCENARIO });
    assert.equal(fs.readFileSync(outputPath, 'utf8'), 'scenario=' + OPERATIONAL_SCENARIO + '\n');
  } finally { fs.rmSync(directory, { recursive: true, force: true }); }
});
