'use strict';
// Structural guard for the retained QA APK workflow and the install switches it depends on.
// History: this began as the RNR-01 native patch guard (react-native-reanimated 4.5.1). Expo SDK 58
// ships react-native-reanimated 4.7.1, which contains the same fix upstream, so the patch, patch-package
// and the APK dex marker were retired; the ordering and attestation rules below still protect every build.
//
//   node scripts/verify-qa-apk-workflow.cjs        verify the workflow and repository switches
const fs = require('node:fs');
const path = require('node:path');
const QA_APK_WORKFLOW = 'uskoci-qa-apk.yml';

// Workflow text without whole-line YAML comments, so that a comment cannot satisfy or trip an ordering check.
function workflowCode(text) {
  return text.split('\n').filter(line => !line.trimStart().startsWith('#')).join('\n');
}

// The steps of the QA APK workflow (all at the 6-space indent of `- name:`), from comment-free workflow text.
function stepBlocks(code) {
  const marks = [...code.matchAll(/^ {6}- name: (.+)$/gm)];
  return marks.map((mark, i) => ({
    name: mark[1].trim(), index: mark.index,
    text: code.slice(mark.index, i + 1 < marks.length ? marks[i + 1].index : code.length),
  }));
}

// The exact `if:` of a step (null when it has none). Several `if:` lines count as a mismatch.
function stepIf(block) {
  const lines = block.text.split('\n').filter(line => /^ {8}if:/.test(line));
  return lines.length === 1 ? lines[0].replace(/^ {8}if:\s*/, '').trim() : lines.length === 0 ? null : '<several if lines>';
}

function checkQaApkWorkflow(code, fail) {
  if (/continue-on-error/.test(code)) fail('WORKFLOW_CONTINUE_ON_ERROR', `${QA_APK_WORKFLOW} must not continue past a failed step.`);
  const blocks = stepBlocks(code);
  const install = blocks.find(block => /\bnpm ci\b/.test(block.text));
  const prebuild = blocks.find(block => /expo prebuild/.test(block.text));
  // A preceding --version bootstrap is not the application build; source/check artifacts are not the APK upload.
  const builds = blocks.filter(block => /\.\/gradlew\s+:app:assembleRelease(?:\s|$)/.test(block.text));
  const build = builds.length === 1 ? builds[0] : null;
  const attest = blocks.find(block => /apksigner.*verify/.test(block.text));
  const uploads = blocks.filter(block => /uses: actions\/upload-artifact@/.test(block.text) && /^ {10}path: artifacts\/qa-apk\/\s*$/m.test(block.text));
  const upload = uploads.length === 1 ? uploads[0] : null;
  if (!install || !prebuild || !build || !(install.index < prebuild.index && prebuild.index < build.index)) {
    fail('WORKFLOW_APK_BUILD_ORDER', `${QA_APK_WORKFLOW} must install exact dependencies before prebuild and exactly one Gradle release build.`);
  }
  if ([install, prebuild, build, attest, upload].some(block => block && stepIf(block) !== null)) {
    fail('WORKFLOW_STEP_CONDITIONAL', `${QA_APK_WORKFLOW} install, native build, attestation and upload steps must not skip their checks.`);
  }
  if (!attest || !attest.text.includes('zipfile.ZipFile') || !attest.text.includes('APK_EMBEDDED_BUNDLE_MISSING') || !attest.text.includes('build-receipt.json')) {
    fail('WORKFLOW_APK_ATTESTATION', `${QA_APK_WORKFLOW} must inspect the built APK (embedded bundle, native libraries) and retain the build receipt.`);
  }
  if (!build || !attest || !upload || !(build.index < attest.index && attest.index < upload.index) ||
      !/if-no-files-found:\s*error/.test(upload.text)) {
    fail('WORKFLOW_APK_ATTESTATION_ORDER', `${QA_APK_WORKFLOW} must attest the completed APK before uploading it with the receipt.`);
  }
}

// Install scripts must run: postinstall generates the entry reference assets the app bundles.
function checkRepo(root, fail) {
  const dir = path.join(root, '.github', 'workflows');
  for (const name of fs.readdirSync(dir).filter(name => /\.ya?ml$/.test(name))) {
    if (/ignore[-_]scripts/i.test(workflowCode(fs.readFileSync(path.join(dir, name), 'utf8')))) {
      fail('WORKFLOW_IGNORE_SCRIPTS', `${name} installs with scripts disabled, which would skip postinstall.`);
    }
  }
  const npmrc = path.join(root, '.npmrc');
  if (fs.existsSync(npmrc) && fs.readFileSync(npmrc, 'utf8').split(/\r?\n/).some(line => !/^\s*[#;]/.test(line) && /ignore[-_]scripts/i.test(line))) {
    fail('NPMRC_IGNORE_SCRIPTS', '.npmrc disables install scripts.');
  }
  const eas = path.join(root, 'eas.json');
  if (fs.existsSync(eas) && /ignore[-_]scripts/i.test(fs.readFileSync(eas, 'utf8'))) fail('EAS_IGNORE_SCRIPTS', 'eas.json disables install scripts.');
  checkQaApkWorkflow(workflowCode(fs.readFileSync(path.join(dir, QA_APK_WORKFLOW), 'utf8')), fail);
}

module.exports = { workflowCode, checkQaApkWorkflow };

if (require.main === module) {
  const problems = [];
  checkRepo(path.resolve(__dirname, '..'), (code, message) => problems.push({ code, message }));
  for (const { code, message } of problems) console.error(`[qa-apk-workflow] ${code}: ${message}`);
  if (problems.length) process.exit(1);
  console.log('[qa-apk-workflow] OK');
}
