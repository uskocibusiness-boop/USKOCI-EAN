'use strict';
const fs = require('node:fs');
const cp = require('node:child_process');
const REPOSITORY = 'uskocibusiness-boop/USKOCI-EAN';
const REF = 'refs/heads/work/lab-integral-resume-20261211';
const MARKER = 'Qualify isolated current LAB schema 20261211';
function admit({ event, eventName, repository, ref, sha, head }) {
  if (repository !== REPOSITORY || event?.repository?.full_name !== REPOSITORY || ref !== REF
    || !/^[a-f0-9]{40}$/.test(sha ?? '') || head !== sha) return false;
  if (eventName === 'push') return event.ref === REF && event.deleted !== true
    && event.head_commit?.id === sha && event.after === sha && event.head_commit.message === MARKER;
  return eventName === 'workflow_dispatch' && event.inputs?.reviewed_sha === sha;
}
if (require.main === module) {
  const event = JSON.parse(fs.readFileSync(process.env.GITHUB_EVENT_PATH, 'utf8'));
  const head = cp.execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
  if (!admit({ event, eventName: process.env.GITHUB_EVENT_NAME, repository: process.env.GITHUB_REPOSITORY,
    ref: process.env.GITHUB_REF, sha: process.env.GITHUB_SHA, head })) {
    console.error('FRESH_QUALIFICATION_EVENT_NOT_ADMITTED'); process.exitCode = 1;
  } else console.log(JSON.stringify({ status: 'ADMITTED_LOCAL_QUALIFICATION_ONLY', sha: head }));
}
module.exports = { admit, REPOSITORY, REF, MARKER };
