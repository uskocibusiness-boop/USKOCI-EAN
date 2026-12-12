'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { admit, REPOSITORY, REF, MARKER, RESUME_REF, RESUME_MARKER } = require('./lab/fresh-install-20261211/admit.cjs');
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
