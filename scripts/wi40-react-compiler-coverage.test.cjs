'use strict';
// WI-40: React Compiler 1.0 (the version Expo's preset runs, target 19) must compile every component and hook in the
// files below with no bailout. A regression here means a hot screen silently lost automatic memoization again.
// Full-tree census (slow, ~40 s): `node scripts/wi40-react-compiler-coverage.test.cjs --census`.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const { execFileSync } = require('node:child_process');
const ROOT = path.resolve(__dirname, '..');
const babel = require(path.join(ROOT, 'node_modules/@babel/core'));
const plugin = require.resolve(path.join(ROOT, 'node_modules/babel-plugin-react-compiler'));

function probe(file, source = fs.readFileSync(path.join(ROOT, file), 'utf8')) {
  const result = { compiled: 0, failed: new Set(), reasons: [] };
  const logger = { logEvent(_name, event) {
    if (event.kind === 'CompileSuccess') result.compiled += 1;
    else if (event.kind === 'CompileError' || event.kind === 'PipelineError') {
      if (event.fnLoc) result.failed.add(event.fnLoc.start.line);
      const detail = event.detail || {};
      result.reasons.push(String(detail.reason || (detail.options && detail.options.reason) || event.kind).slice(0, 80));
    }
  } };
  babel.transformSync(source, { filename: file, babelrc: false, configFile: false,
    code: false, parserOpts: { plugins: ['typescript', 'jsx'] }, plugins: [[plugin, { target: '19', logger, panicThreshold: 'none' }]] });
  return result;
}

const CLEAN = [
  // AI conversation (F-011 streaming jank, F-069 render-phase ref writes)
  'src/ui/aiFirst/useStreamDisplay.ts', 'src/ui/aiFirst/useConversationArrival.ts', 'src/ui/aiFirst/AiConversationShell.tsx',
  'src/ui/aiFirst/VoiceComposer.tsx', 'src/ui/aiFirst/AiAssistantArt.tsx', 'src/app/(app)/profil/razgovor.tsx',
  'src/app/(app)/nova.tsx',
  // shared motion and chrome
  'src/ui/system/Arrive.tsx', 'src/ui/system/Segmented.tsx', 'src/ui/system/Disclosure.tsx', 'src/ui/system/ScreenChrome.tsx',
  'src/ui/system/Pecat.tsx', 'src/ui/system/SuccessMark.tsx', 'src/ui/v2/V2Action.tsx', 'src/ui/reviews/RatingStar.tsx',
  'src/ui/agreements/AgreementSteps.tsx', 'src/ui/InboxBell.tsx', 'src/ui/entry/EntryWelcome.tsx', 'src/ui/entry/R46StartupHost.tsx', 'src/ui/entry/R46IntroArtwork.tsx',
  // owned editor (18 screens) and discovery helpers
  'src/hooks/useOwnedEditor.ts', 'src/hooks/useSyncRef.ts', 'src/ui/v2/discovery/mapControls.ts',
  'src/ui/v2/DiscoveryPresentation.tsx', 'src/ui/AgreementChat.tsx', 'src/ui/system/Appear.tsx', 'src/ui/system/PeekSheet.tsx', 'src/ui/groups/GroupConversationPresentation.tsx',
  // tabs, profile screens and auth/support handlers (try/finally onto lib/settle)
  'src/ui/Press.tsx', 'src/ui/system/ActualUserAvatar.tsx', 'src/app/(app)/index.tsx', 'src/app/(app)/potrebe.tsx', 'src/app/(app)/zadaci.tsx',
  'src/app/(app)/prilike/[id].tsx', 'src/app/(app)/profil.tsx', 'src/app/(app)/profil/blokirani.tsx', 'src/app/(app)/profil/izvoz.tsx',
  'src/app/(app)/profil/lozinka.tsx', 'src/app/(app)/profil/podaci.tsx', 'src/hooks/useAuthAvailability.ts', 'src/hooks/useAuthFormCommand.ts',
  'src/hooks/usePasswordRecovery.ts', 'src/ui/agreements/AgreementActionsScreen.tsx', 'src/ui/auth/RestrictedAccountPanel.tsx',
  'src/ui/groups/useGroupContext.ts', 'src/ui/legal/LegalDocuments.tsx', 'src/ui/notifications/useInboxReads.ts', 'src/ui/support/SupportNewScreen.tsx',
  // captured counters, ||=, default-parameter expressions
  'src/hooks/useWorkerExecutionModes.ts', 'src/ui/notifications/NotificationAudioPreferences.tsx',
  'src/ui/notifications/PushRuntime.tsx', 'src/ui/v2/MarketplacePresentation.tsx', 'src/ui/v2/discovery/SearchBackdrop.tsx',
  'src/ui/home/HowItWorks.tsx', 'src/ui/auth/AuthFormStep.tsx', 'src/ui/media/TaskPhotoLine.tsx', 'src/ui/v2/offer/RecordParts.tsx',
  // suppressed effect deps made complete (effect event / synced ref), sheets and render-prop slots
  'src/hooks/useFocusedResource.ts', 'src/app/oporavak.tsx', 'src/ui/auth/AccountClosingState.tsx', 'src/ui/reviews/useGivenRatings.ts',
  'src/ui/support/useSupportController.ts', 'src/ui/qa/useTaskQaInline.ts', 'src/ui/qa/TaskQaScreen.tsx', 'src/ui/product/ProductSheet.tsx',
  'src/ui/system/ConfirmSheet.tsx', 'src/ui/objava/PublishedMoment.tsx', 'src/ui/v2/detail/useTaskFit.ts', 'src/hooks/useEntrySplashReady.ts',
  'src/features/ai/intake/useReviewExpiry.ts', 'src/ui/media/ContextPhotos.tsx',
  // lazy native imports, synced refs, scope-mutation helpers, rendered-owner mirrors
  'src/hooks/useAgreementIncomingRefresh.ts', 'src/hooks/useConversationInbox.ts', 'src/ui/safety/useSafetyEntry.ts',
  'src/hooks/useMessagePushIngress.ts', 'src/ui/auth/keyboardReveal.ts', 'src/app/(app)/profil/podesavanja.tsx',
  'src/app/(app)/profil/obavestenja.tsx', 'src/ui/v2/discovery/useNearbyMap.ts', 'src/ui/groups/GroupConversationScreen.tsx',
  // render-time memory as adjusted state, synced guards, plain layout handlers
  'src/ui/aiHistory/AiHistoryListScreen.tsx', 'src/ui/aiHistory/AiHistoryTranscriptScreen.tsx', 'src/ui/agreements/AgreementTaskHub.tsx',
  'src/ui/support/SupportInboxScreen.tsx', 'src/ui/support/SupportDetailScreen.tsx', 'src/ui/v2/ApplicationFace.tsx',
  'src/ui/agreements/AgreementActionsPresentation.tsx', 'src/ui/v2/ApplicationComposerPresentation.tsx', 'src/ui/calendar/AgendaScreen.tsx',
  'src/ui/location/LocationMapPreview.tsx',
  // candidate choice, search panel memo deps, stable discovery rows
  'src/ui/v2/ApplicationSelectionPresentation.tsx', 'src/ui/v2/discovery/DiscoverySearchPanel.tsx', 'src/data/discoveryV1PresentationBridge.tsx',
  // sign-in entry (effect events, entry token as state) and agreement voice gestures
  'src/app/auth.tsx', 'src/hooks/useAgreementVoice.ts',
  // location: draw fences (useDrawFence) instead of render-phase epochs, state-only render gates
  'src/hooks/useDrawFence.ts', 'src/ui/location/WorkerAreaSearch.tsx', 'src/ui/location/LocationPointEditor.tsx',
  'src/ui/location/NeedLocationForm.tsx', 'src/ui/location/ConversationPointAsk.tsx', 'src/ui/location/LocationOverviewMap.tsx',
  'src/ui/location/ResolvedPinMap.tsx',
  // photos: state mirrors of pending/previews/focus, outbox reservation from the rendered snapshot
  'src/ui/media/AuthorizedPhoto.tsx', 'src/ui/media/useTaskPhotoUploads.ts', 'src/hooks/useAgreementPhotos.ts',
  'src/app/dogovor/[id].tsx', 'src/app/(app)/potrebe/[id]/pregled.tsx', 'src/app/(app)/dogovori.tsx',
  'src/hooks/useCommittedGetter.ts', 'src/features/voice/useHoldToTalk.ts', 'src/hooks/useAgreementOutbox.ts', 'src/ui/calendar/weekSwipe.ts',
  'src/ui/closure/ClosureDialog.tsx', 'src/ui/needs/NeedLifecycleActions.tsx', 'src/ui/notifications/PushPreferences.tsx', 'src/hooks/useDiscoveryWorkArea.ts',
  'src/ui/v2/AgreementCollectionPresentation.tsx', 'src/ui/support/SupportContextEntry.tsx', 'src/app/(app)/profil/fotografija.tsx', 'src/app/(app)/profil/radnik.tsx', 'src/ui/home/IntakeResume.tsx',
  'src/app/(app)/pregled-zadatka.tsx',
  'src/ui/safety/SafetyScreen.tsx',
  'src/ui/notifications/InboxPresentation.tsx',
  'src/ui/v2/IntakePresentation.tsx',
  'src/ui/v2/discovery/DiscoveryV1Route.tsx', 'src/ui/v2/discovery/DiscoveryV1Screen.tsx',
];

test('WI-40 compiler: target files compile with no bailout', () => {
  for (const file of CLEAN) {
    const result = probe(file);
    assert.equal(result.failed.size, 0, `${file}: ${result.reasons.join(' | ')}`);
    assert.ok(result.compiled > 0, `${file}: nothing compiled`);
  }
});

test('WI-40 compiler: the probe still detects a render-phase ref read (negative control)', () => {
  const bad = "import { useRef } from 'react';\nexport function Bad() { const r = useRef(0); r.current += 1; return r.current; }\n";
  assert.equal(probe('src/ui/Bad.tsx', bad).failed.size, 1);
});

if (process.argv.includes('--census')) {
  const files = execFileSync('git', ['ls-files', 'src/*.ts', 'src/*.tsx'], { cwd: ROOT, encoding: 'utf8' }).split('\n')
    .filter(file => file && !file.endsWith('.d.ts'));
  let compiled = 0, failed = 0;
  for (const file of files) { const result = probe(file); compiled += result.compiled; failed += result.failed.size; }
  console.log(JSON.stringify({ files: files.length, compiled, failed }));
}
