'use strict';
const fs = require('node:fs');
const cp = require('node:child_process');
const REPOSITORY = 'uskocibusiness-boop/USKOCI-EAN';
const REF = 'refs/heads/work/lab-integral-resume-20261211';
const MARKER = 'Qualify isolated current LAB schema 20261211';
const RESUME_REF = 'refs/heads/work/codex-integral-resume-20261212';
const RESUME_MARKER = 'Qualify isolated current LAB schema 20261212';
const CANDIDATE_REF = 'refs/heads/work/wi70-native-rehearsal-20261213';
const CANDIDATE_MARKER = 'Qualify isolated WI70 export candidate 20261213';
const RETENTION_MARKER = 'Qualify isolated task retention candidate 20261213';
const MARKERS = new Map([[REF, MARKER], [RESUME_REF, RESUME_MARKER], [CANDIDATE_REF, CANDIDATE_MARKER]]);
function scenarioFor(ref, event = {}, eventName = 'push') {
  if (!MARKERS.has(ref)) return null;
  const original = ref === CANDIDATE_REF ? 'wi70-candidate' : 'current-lab';
  if (eventName === 'workflow_dispatch') {
    const requested = event.inputs?.scenario;
    const selected = !requested || requested === 'branch-default' ? original : requested;
    return selected === original || (ref === RESUME_REF && selected === 'retention-candidate') ? selected : null;
  }
  return ref === RESUME_REF && event.head_commit?.message === RETENTION_MARKER ? 'retention-candidate' : original;
}
function admit({ event, eventName, repository, ref, sha, head }) {
  if (repository !== REPOSITORY || event?.repository?.full_name !== REPOSITORY || !MARKERS.has(ref)
    || !/^[a-f0-9]{40}$/.test(sha ?? '') || head !== sha) return false;
  const scenario = scenarioFor(ref, event, eventName);
  if (!scenario) return false;
  if (eventName === 'push') return event.ref === ref && event.deleted !== true
    && event.head_commit?.id === sha && event.after === sha
    && event.head_commit.message === (scenario === 'retention-candidate' ? RETENTION_MARKER : MARKERS.get(ref));
  return eventName === 'workflow_dispatch' && event.inputs?.reviewed_sha === sha;
}
if (require.main === module) {
  const event = JSON.parse(fs.readFileSync(process.env.GITHUB_EVENT_PATH, 'utf8'));
  const head = cp.execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
  if (!admit({ event, eventName: process.env.GITHUB_EVENT_NAME, repository: process.env.GITHUB_REPOSITORY,
    ref: process.env.GITHUB_REF, sha: process.env.GITHUB_SHA, head })) {
    console.error('FRESH_QUALIFICATION_EVENT_NOT_ADMITTED'); process.exitCode = 1;
  } else {
    const scenario = scenarioFor(process.env.GITHUB_REF, event, process.env.GITHUB_EVENT_NAME);
    if (process.env.GITHUB_OUTPUT) fs.appendFileSync(process.env.GITHUB_OUTPUT, `scenario=${scenario}\n`);
    console.log(JSON.stringify({ status: 'ADMITTED_LOCAL_QUALIFICATION_ONLY', sha: head, scenario }));
  }
}
module.exports = { admit, scenarioFor, REPOSITORY, REF, MARKER, RESUME_REF, RESUME_MARKER, CANDIDATE_REF, CANDIDATE_MARKER, RETENTION_MARKER };
