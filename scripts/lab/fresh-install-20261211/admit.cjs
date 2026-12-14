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
const AGREEMENT_MARKER = 'Qualify isolated Agreement content 20261214';
const AGREEMENT_SCENARIO = 'agreement-content-candidate';
const PRIVACY_SCENARIO = 'privacy-clean-install';
const PRIVACY_MARKER = 'Qualify isolated privacy clean install 20261214';
const OPERATIONAL_REF = 'refs/heads/work/r10-agreement-content-20261214';
const OPERATIONAL_MARKER = 'Qualify native R10 operational retention 20261214';
const OPERATIONAL_SCENARIO = 'operational-retention-candidate';
const MARKERS = new Map([[REF, MARKER], [RESUME_REF, RESUME_MARKER], [CANDIDATE_REF, CANDIDATE_MARKER], [RETENTION_REF, RETENTION_MARKER], [PROFILE_REF, PROFILE_MARKER], [R10_REF, R10_MARKER]]);
function scenarioFor(ref, marker = null) {
  if (ref === OPERATIONAL_REF) return marker === OPERATIONAL_MARKER ? OPERATIONAL_SCENARIO : null;
  if (!MARKERS.has(ref)) return null;
  if (ref === RESUME_REF && marker === PRIVACY_MARKER) return PRIVACY_SCENARIO;
  if (ref === RESUME_REF && marker === AGREEMENT_MARKER) return AGREEMENT_SCENARIO;
  if (marker !== null && marker !== MARKERS.get(ref)) return null;
  return ref === R10_REF ? 'r10-followup-candidate' : ref === PROFILE_REF ? 'profile-retired-candidate' : ref === RETENTION_REF ? 'need-retention-candidate' : ref === CANDIDATE_REF ? 'wi70-candidate' : 'current-lab';
}
function eventScenario(eventName, event, ref) {
  if (eventName === 'push') return typeof event?.head_commit?.message === 'string'
    ? scenarioFor(ref, event.head_commit.message) : null;
  if (eventName !== 'workflow_dispatch') return null;
  const requested = event?.inputs?.scenario;
  if (requested === PRIVACY_SCENARIO) return ref === RESUME_REF ? PRIVACY_SCENARIO : null;
  if (requested !== undefined && !['branch-default', AGREEMENT_SCENARIO].includes(requested)) return null;
  return scenarioFor(ref, requested === AGREEMENT_SCENARIO ? AGREEMENT_MARKER : null);
}
function admit({ event, eventName, repository, ref, sha, head }) {
  if (repository !== REPOSITORY || event?.repository?.full_name !== REPOSITORY || (!MARKERS.has(ref) && ref !== OPERATIONAL_REF)
    || !/^[a-f0-9]{40}$/.test(sha ?? '') || head !== sha) return false;
  if (eventName === 'push') return event.ref === ref && event.deleted !== true
    && event.head_commit?.id === sha && event.after === sha
    && eventScenario(eventName, event, ref) !== null;
  return eventName === 'workflow_dispatch' && event.inputs?.reviewed_sha === sha
    && eventScenario(eventName, event, ref) !== null;
}
if (require.main === module) {
  const event = JSON.parse(fs.readFileSync(process.env.GITHUB_EVENT_PATH, 'utf8'));
  const head = cp.execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim();
  if (!admit({ event, eventName: process.env.GITHUB_EVENT_NAME, repository: process.env.GITHUB_REPOSITORY,
    ref: process.env.GITHUB_REF, sha: process.env.GITHUB_SHA, head })) {
    console.error('FRESH_QUALIFICATION_EVENT_NOT_ADMITTED'); process.exitCode = 1;
  } else {
    const scenario = eventScenario(process.env.GITHUB_EVENT_NAME, event, process.env.GITHUB_REF);
    if (!['current-lab', 'wi70-candidate', 'need-retention-candidate', 'profile-retired-candidate',
      'r10-followup-candidate', AGREEMENT_SCENARIO, OPERATIONAL_SCENARIO, PRIVACY_SCENARIO].includes(scenario)) {
      throw new Error('FRESH_QUALIFICATION_SCENARIO_NOT_ADMITTED');
    }
    if (process.env.GITHUB_OUTPUT) fs.appendFileSync(process.env.GITHUB_OUTPUT, 'scenario=' + scenario + '\n');
    console.log(JSON.stringify({ status: 'ADMITTED_LOCAL_QUALIFICATION_ONLY', sha: head, scenario }));
  }
}
module.exports = { admit, scenarioFor, eventScenario, REPOSITORY, REF, MARKER, RESUME_REF, RESUME_MARKER, CANDIDATE_REF, CANDIDATE_MARKER, RETENTION_REF, RETENTION_MARKER, PROFILE_REF, PROFILE_MARKER, R10_REF, R10_MARKER, AGREEMENT_MARKER, AGREEMENT_SCENARIO, PRIVACY_MARKER, PRIVACY_SCENARIO, OPERATIONAL_REF, OPERATIONAL_MARKER, OPERATIONAL_SCENARIO };
