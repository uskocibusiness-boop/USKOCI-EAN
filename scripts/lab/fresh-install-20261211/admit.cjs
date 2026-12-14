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
const RETENTION_REF = 'refs/heads/work/retention-native-20261213';
const RETENTION_MARKER = 'Qualify isolated terminal task retention 20261213';
const PROFILE_REF = 'refs/heads/work/profile-retired-native-20261213';
const PROFILE_MARKER = 'Qualify isolated retired profile cleanup 20261213';
const R10_REF = 'refs/heads/work/r10-followup-native-20261214';
const R10_MARKER = 'Qualify isolated R10 retention followup 20261214';
const AGREEMENT_REF = 'refs/heads/work/r10-agreement-content-20261214';
const AGREEMENT_MARKER = 'Qualify native R10 agreement content 20261214';
const MARKERS = new Map([[REF, MARKER], [RESUME_REF, RESUME_MARKER], [CANDIDATE_REF, CANDIDATE_MARKER], [RETENTION_REF, RETENTION_MARKER], [PROFILE_REF, PROFILE_MARKER], [R10_REF, R10_MARKER], [AGREEMENT_REF, AGREEMENT_MARKER]]);
function scenarioFor(ref) {
  if (!MARKERS.has(ref)) return null;
  return ref === AGREEMENT_REF ? 'r10-agreement-content-candidate' : ref === R10_REF ? 'r10-followup-candidate' : ref === PROFILE_REF ? 'profile-retired-candidate' : ref === RETENTION_REF ? 'need-retention-candidate' : ref === CANDIDATE_REF ? 'wi70-candidate' : 'current-lab';
}
function admit({ event, eventName, repository, ref, sha, head }) {
  if (repository !== REPOSITORY || event?.repository?.full_name !== REPOSITORY || !MARKERS.has(ref)
    || !/^[a-f0-9]{40}$/.test(sha ?? '') || head !== sha) return false;
  if (eventName === 'push') return event.ref === ref && event.deleted !== true
    && event.head_commit?.id === sha && event.after === sha
    && event.head_commit.message === MARKERS.get(ref);
  return ref !== AGREEMENT_REF && eventName === 'workflow_dispatch' && event.inputs?.reviewed_sha === sha;
}
if (require.main === module) {
  const event = JSON.parse(fs.readFileSync(process.env.GITHUB_EVENT_PATH, 'utf8'));
  const head = cp.execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
  if (!admit({ event, eventName: process.env.GITHUB_EVENT_NAME, repository: process.env.GITHUB_REPOSITORY,
    ref: process.env.GITHUB_REF, sha: process.env.GITHUB_SHA, head })) {
    console.error('FRESH_QUALIFICATION_EVENT_NOT_ADMITTED'); process.exitCode = 1;
  } else console.log(JSON.stringify({ status: 'ADMITTED_LOCAL_QUALIFICATION_ONLY', sha: head,
    scenario: scenarioFor(process.env.GITHUB_REF) }));
}
module.exports = { admit, scenarioFor, REPOSITORY, REF, MARKER, RESUME_REF, RESUME_MARKER, CANDIDATE_REF, CANDIDATE_MARKER, RETENTION_REF, RETENTION_MARKER, PROFILE_REF, PROFILE_MARKER, R10_REF, R10_MARKER, AGREEMENT_REF, AGREEMENT_MARKER };
