# AI-12.3 — retired profile fields / availability DB candidate (2026-12-07)

Source baseline: 4c2403b8133a7b74fe403a99b292899d8cc099ae. DEV definitions read only from leqcwgzvjsxugfgzdmth. No runtime writes, no deployment. PROD untouched.

Found: private.worker_ai_patch still processed manual availability and old capacity; two prepare-review RPCs normalized availability; signed Save called the old availability writer on every save. The writer had service_role-only execute. Normalizer had postgres-only execute and no pg_depend dependents.

Candidate: narrow draft patch to active fields, retain exact historical V1 values as read-only compatibility at prepare/Save, remove old Save write and validation, make old public writer fail closed, drop obsolete private normalizer with RESTRICT after reference check. No data/column/table deletion. Candidate includes preimage and postimage checks and isolated SQL assertions; rollback restores all six original definitions including the normalizer's owner and ACL. Preimage strings independently hashed by read-only PostgreSQL query and all matched. Candidate postimage hashes computed over generated source text, not runtime definitions. SQL transaction NOT RUN.

| Routine | DEV preimage MD5 | candidate textual MD5 |
|---|---|---|
| private.worker_ai_patch(jsonb,jsonb,uuid,uuid,boolean) | be02113a7793650154d3879aabf05dc1 | 8535434122e3f35070bdeb7b485c6f7d |
| public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean) | a741f7fd9e69d0b896549d56c1600ddb | 679eb08e23bb7f5624f22011d7ea68e8 |
| public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb) | 5f75564a521aa9ee0ed31d0215c4e0dd | 2e26115165477919b681c1c7b911ed64 |
| public.rpc_save_worker_ai_review(uuid,text,uuid) | e7a7cbbdd2ecc3c0509d80300718d92b | a22c89ea51142ec3c09ae0bc22ae3eda |
| public.rpc_save_worker_availability(text,jsonb) | 1e7f417bb69e334305366ded32cad4ad | e86abfee414e3ef314a5d68574b76067 |
| private.normalize_worker_ai_availability(uuid,uuid,jsonb) | 9b5065e302cf16fd4c53ee0a80d68a64 | DROP RESTRICT |

Still open: review full V1 transport contract (worker_ai_initial/source, client decoder, historical export/closure); remove dead readers/columns only after coordinated wire cleanup; actual signed review/save and fresh profile integration, direct legacy caller regression, rollback rehearsal. Source-qualification and DEV deployment pending. No changes to matching, categories, provider legal status, agreements, notification consent, or production.

## AI-12.4 follow-up / explicit deployment blocker

Retired client correction topics, unused equipment-specific information helper, obsolete profile section props and retired navigation paths were removed from active profile code. The legacy redirect route remains a compatibility boundary; signed V1 payload decoder and legacy pending-command recovery are not silently deleted. Added source regression for active topic set. Full dependency census and full TypeScript/npm/Deno remain pending.

**AI-12.3 SQL candidate is NOT APPLY-READY.** Live DEV readback showed that both prepare-review RPCs and signed Save RPC are included in private.closure_erasure_program_digest_v5(). Any change to these requires a coordinated R10 audit and reseal, with real closure/retention/export regression and current policy checks, not a blind digest replacement. Do not run the candidate as a standalone migration. Old data must stay covered by erasure/export until actually retired; no historical data deletion or policy bypass is authorized by this candidate. Before deployment verify all routine dependencies, exact current DEV preimages, migration order, active sessions, old-client behavior and rollback. The original Codex WI-20/30/60/61/62 remain evidence and acceptance inputs. No DEV/PROD write or paid provider call.


## AI-12.5 — live dependency and data inventory (read-only DEV)

DEV: leqcwgzvjsxugfgzdmth. Aggregate counts only; no user content collected, no rows changed.

| Current legacy surface | Count |
|---|---:|
| Worker profiles | 11 |
| Nonempty separate tool / vehicle / license fields on worker profiles | 0 / 0 / 0 |
| Nondefault team capacity | 0 |
| available_now=true | 2 |
| profile_availability_rules rows | 3 |
| profile_availability_windows rows | 2 |
| worker_ai_sessions with legacy availability/equipment keys | 27 / 27 |
| worker_ai_reviews with legacy profile availability | 119 / 119 |
| Needs with nonempty retired requirement arrays (tools/vehicles/licenses, combined) | 5 |
| OPEN PROFILE conversations | 7 |

Actual dependent routines found: 19 routines whose bodies reference profile_availability_rules, profile_availability_windows, worker_availability_document, available_now or worker_available_periods. Group by responsibility:

- Active draft/read/save: worker_ai_initial, worker_ai_source, worker_availability_document, rpc_get_worker_availability, rpc_save_worker_ai_review, rpc_save_worker_availability, normalize_worker_ai_availability.
- Historical schedule helpers: schedule_fit, worker_available_periods.
- Profile authority/bootstrap: guard_persistent_availability, guard_worker_fact_authority, handle_uskoci_auth_user_created, my_cloud_profile_bundle.
- Data lifecycle: closure_redaction_patch_v5, closure_redaction_relations_v5, closure_redaction_scope_v5, closure_taxonomy_inventory_v1, closure_taxonomy_reset_sections_v1, data_export_snapshot.

R10 readback: data_export_policy_binding, closure_binding_v5, closure_erasure_binding_v5, retention_execution_binding all NULL; retention_ai_source_ready=false. Current erasure program digest: 0ad7b7f28c255b0e7f5287f406d64d6c7b8709c1c39ec21c7b9b6dcf8d68e439. All six AI-12.3 preimage definitions still match. Existing approved prior R10 procedure (scripts/sql/r10_reseal_package_20261206.sql) guards closed gates pre/post, verifies exact preimages/ACL, and never writes new authorization pins. Do not bypass the gate or claim legal readiness.

Physical removal boundary: stored legacy fields are not absent. Do not mutate historical signed review envelopes, original receipts, or open session state in place without a reviewed compatibility/recovery migration. Need requirements must be audited independently from profile fields; preserve the user's actual free-form task description. Version the active wire contract and coordinate server/client, read/export/closure inventory and historical retention before physical drop. Separate current task/agreement schedule from retired manual availability. Preserve legal provider status and per-application people count.

The SQL source specimen now contains an unconditional exception inside its transaction, preventing standalone accidental execution. No candidate SQL executed, no migration applied. The final migration must be a distinct reviewed package with real regression and rollback verification.

CI evidence: run 47718770316 for source commit 2d55acdc72e32be230cf6174a4f026e623877e7b; locked install and TypeScript PASS at readback; npm and Deno not yet concluded at time of this record. This inventory/SQL guard commit does not alter runtime TS/Edge. No additional workflow run requested for this documentation-only/source-specimen safeguard.


## AI-12.6 — first complete CI and regression repair candidate

Run 47718770316, job 146301204255: locked install PASS, TypeScript PASS, Deno Edge check PASS, npm 2425/2457 PASS, 32 FAIL, zero skipped. Exact CI failure ledger: 25 currency tests (24 missing extracted helper failures and one stale wording assertion); opposite-role old redirect expectation; historical-mode fixture's stale instruction assertions throwing at mocked provider before output; map old role-switch prop expectation; React compiler manifest references deleted availability hook; AI-12 equipment regression fixture expects a specific reply despite unresolved service mode; two capacity instruction tests assert superseded prose. No runtime failure from this evidence alone established for the currency helper (actual handler includes it). All 32 must be accounted for and rerun; no disabling suites, no relaxed security guards. Currency fixture now imports actual settlement/projection helpers and calendar parser, not a fabricated return. AI-12 equipment test compares clean vs legacy output in same context and still requires exactly the independent bio patch. TypeScript/Edge runtime not changed in this repair. CI rerun required. No SQL execution or DEV/PROD changes.


## AI-12.7 — real SQL preimage reproduction and isolated candidate tests

Read-only DEV inspection confirmed the existing matching conflict at three independent points. Snapshot includes six exact routine definitions and hashes, no user records. Current tree: 77 established and 148 retired nodes; established levels 0/1/2/3 = 1/10/61/5; 56 standard-coverage edges, 76 established parent edges. There are 13 active confirmed mode rows on 9 categories. The source test reproduces inherited parent coverage being rejected by exact category matching and the separate exact-category remote handoff check; exact signed child mode still passes, wrong handoff still fails. These assertions document the preimage, not the desired final matcher.

Design for phase 2/3: one canonical confirmed-scope ancestor resolver used by matching, dispatch and discovery, and the same matched confirmed service for remote handoff. Preserve current signed task revision, current confirmed provider mode, established tree, exclusions, mode compatibility, area rules, account/security checks, notification suppression and manual-application freedom. Root and non-service macro sectors remain non-offer nodes. Remove redundant legacy text filter only after proving its live dependency and field retirement. Audit mixed mode and explicit child versus ancestor scope/handoff before replacing current matcher. No matching SQL has been changed.

Added isolated PGlite tests for the actual AI-12.3 patch pre/post and writer source: exact hashes, valid active delta parity, rejected legacy writes, unchanged old values, location validation, manual area restrictions, direct source-only transaction guard. Geography dependencies are explicitly limited stand-ins, not a full signed review/Save rehearsal. Added all eight tests to the existing npm suite. CI concurrency queues the new run rather than cancelling run 47719947882. Second run was still in progress at this commit; no green result claimed. No DEV/PROD mutation, no paid model requests.


## AI-13.1 — unified confirmed category/scope candidate (source only)

DEV readback: all five established level-3 children (English, French, two mathematics services and TV installation) lack redundant standard-coverage edges from their service parents. This is independent of the earlier exact-ID scope gate. All nine currently confirmed categories are service nodes; six of 72 tasks have required_skills values and no tasks lack canonical category IDs. Eleven worker profiles have no free-text exclusions. No user records copied.

Candidate follows authoritative ESTABLISHED parent_id chain, requested mode on each traversed node, current signed task revision and saved confirmed worker service/mode. Crown/sectors not service offers; no sibling/upward or related-label inference. Nearest explicit service declaration wins; exclusion or missing signed mode at that declaration cannot be bypassed via its parent. This is a conservative specificity policy, explicitly pending product/integration review. Handoff uses the very same selected service. Existing worker_need_fit_v1 uses one resolver result, removes unreachable free-text fallbacks and no longer calls old inherited tier separately; preserves existing area, time, required_skills, identity, exclusion and other-world checks. No change to manual response eligibility, notification suppression or application workflow. The old tier routine has other consumers and remains unchanged pending census. Mixed-mode handling and text requirement retirement remain open. Candidate/rollback specimens deliberately fail closed; no production or DEV execution, no R10 reseal, no paid provider call.

Four new real PGlite tests appended to existing baseline suite, covering positive ancestor and exact cases and negative sibling, upward, sector, stale task, wrong mode, retired parent, excluded cap, missing Save, incompatible handoff. Full worker_need_fit_v1 integration remains untested; test fixtures exercise actual resolver and wrapper definitions. Candidate requires actual full-schema SQL qualification and verified migration/rollback/ACL/R10 review before deployment.


## AI-12.8 — remove unreachable manual profile editor

CI run 47720461013 (commit 3fb28eea): 2465/2465 PASS, TypeScript and Deno PASS, 0 skipped. All 8 isolated SQL tests passed. Removed in-memory legacy form state, manual save/retry/readback command path, equipment/team/availability draft fields and unused focus/change props from saved worker-profile route. Owned read, focus/account/background guards, scroll restoration, area and mode readiness, existing AI conversation entry, suspended profile and support remain. Replaced old manual-command helper with a small read-only view. Regression test now asserts there is no hidden manual editing callback, no legacy view fields and no direct profile write; stale account/background guards retained. This is a source candidate, full CI required to verify all external references and compiler coverage. Older public client service and wire V1 decoder are left intact until callers/SQL retirement is qualified. No DEV/PROD changes or paid calls.


## AI-13.2 — explicit catalog node contract and owner decisions

See [AI-13.2 catalog direction](AI-13_2_CATALOG_TREE_V2_DIRECTION_20261207.md). New source-only structural module and six tests. Local isolated V8 checks 6/6 PASS, no live wiring. The AI-13.1 resolver currently uses depth/ancestor-mode assumptions and must be revised to explicit node kinds before final adoption. No alias/leaf removal from live code yet. Preserve the green 2465/2465 baseline; new CI queued behind prior runs. No DEV/PROD mutation.

## AI-12.9 — retire general manual profile writer, preserve one-name synchronization (SOURCE)

Preflight immutable HEAD ad1109c12e964a641a7fc1289bfb0a7b1bb5b0aa. Final CI run 47722826713: 2469/2469 PASS; 47723023880: 2475/2475 PASS, zero failures/skips, locked install, TypeScript and Deno PASS. DEV NEED v246 / WORKER v189 confirmed. All six AI-12.3 SQL preimage MD5s still match; worker_ai_initial/source still expose legacy fields. No SQL or Edge changes.

Actual live source caller src/ui/profile/writeWorkName.ts requires azurirajRadnikProfil({zavrsi:false,ime:wanted}) after an existing worker-profile read and rechecks the result. General writer still allowed direct bio/skills/licenses and draft insert with tools/vehicles. Narrowed the production compatibility method to an existing owned profile name UPDATE only. Refuses all legacy/profile-fact writes before network, including mixed name+fact input; no implicit profile creation if missing. Retains account/revision receipt fences, owner/kind/ID filters, lock, result validation and the existing separate addSkill post-application path unchanged. That latter path currently writes a text skills array via CAS and needs its own canonical service/mode/legal review integration; not qualified as final taxonomy authority. Public TS V1 port/fake source retained temporarily for coordinated compatibility cleanup. Added three regressions to registered n15 suite; actual transpiled method with mocked transport tests refusal and exact write scope. Full CI pending; no hosted signed review, Android, DEV mutation, paid calls or PROD access. Rollback: revert this source commit, preserving previous baseline. Remaining: coordinated wire/SQL/lifecycle retirement, post-application canonical review and actual full-schema tests.

## AI-12.10 — retire dormant availability client/read/form helpers and manual AI fact patch (SOURCE)

Current caller readback: profile/razgovor.tsx invokes api.patch twice, both only via rename(snapshot) returning {displayName:accountName}. Signed Save re-decodes the full V1 review envelope and server worker_ai_initial/source still send legacy fields; therefore preserve the V1 decoder and exact signed payload, do not strip/reshape stored reviews prematurely. Narrow client manual patch to exact single displayName and reject malformed or other fields before RPC. Removed standalone read-only availability RPC client, unused availability save/result types, revision and equality helpers, weekly rule copying, and unused availability-specific calendar screen wrapper; preserve V1 legacy validation and shared actual-agreement civil date/time picker. Active location and execution-mode reads remain. Changed obsolete N15 assertion that required a retired read to instead assert its absence and preserved V1 decoder/actual calendar control; added actual transpiled patch regression. Full CI pending. SQL public.rpc_patch_worker_ai still accepts general manual patch through private.worker_ai_patch and must be closed in coordinated SQL migration; no claim of server retirement. Historical V1 payload remains until versioned transition; no live data deletion.

Preflight branch ancestry (after AI-12.9): AI-8 +12/-0, Codex +177/-0, Claude +54/-0; all supplied prior heads still actual ancestors. Local git DNS failed; source work through GitHub connector and CI. Actual DEV bundle readback via Git blob SHA-1 (verified against known blob): NEED v246 24/30 identical, 6 changed; WORKER v189 20/29 identical, 8 changed, 1 deleted in source (workerEquipmentGuard.mjs). Compare covers all files returned in deployed packages; new dependency closure still needs qualification before deployment. No DEV writes, PROD access, paid calls, reset, or R10 reseal.

## AI-12.11 — close remaining manual skill and draft authority (source candidate)

Actual application receipt entry uses ApplicationReceiptServiceOffer. Signed path validates canonical ID, modes, PRIVATE/BUSINESS declaration and review then calls workerAiClientService.save; flag-off path opens JA MOGU with an editable suggestion. Removed retired direct array CAS addSkill and associated helpers/type from production client; source-wide negative assertion and positive signed/fallback checks added. Full CI required. DEV rpc_patch_worker_ai preimage 5984312022e3362d53c07dcb67d06c3e, ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}; exact existing owner, closure, open, safety, revision/source hash, turn-pending gates retained. Candidate now accepts only nonempty displayName manually, leaving service-only worker_ai_patch behavior unchanged. Candidate textual postimage a06686ee34ffd31efdf2904f3559c8a8; exact rollback plus ACL/pre/post guards appended to existing AI-12 package. Added isolated PGlite test using real wrapper and explicit fixture dependencies (not hosted RPC or full schema). R10 fail-closed specimen guard retained; no DEV SQL writes, Edge deploy, paid calls, PROD access or data reset. Full-schema qualification and current R10 inventory remain required.

## AI-12.12 — physical legacy routine retirement candidate + dependency census (SOURCE)

Branch readback: AI-8 +15/-0, Codex +180/-0, Claude +57/-0, integration +200/-0 at e4859356. Default branch work/uskoci-ui-unification-20260924 +2566/-0; do not merge wholesale without release review. Read-only DEV inventory 58 unique routines, overlaps availability 22/team 19/urgent 9/legacy facts 34. Not all references are obsolete: need candidates and application capacity can encode real task seats or legal status. Four cron jobs active; no direct legacy routine name in command. Actual worker_need_time_tier_v1 already uses task deadlines and confirmed agreement conflicts, not manual availability; preserve current conflict policy pending owner decision. Actual private schedule_fit has no routine/static dependents; worker_available_periods has only schedule_fit; expire_urgent no routine/static dependents; all three postgres-only, no direct public API. Both urgent public RPCs already fail with URGENT_FEATURE_RETIRED, retain compatibility guards until columns removed. Existing triggers protect old fields and actual calendar. Added exact three preimages/ACL and protected routine hash inventory, RESTRICT drop candidate with text/cron drift checks, reverse-order rollback and regression assertion. Source-only R10 guard on both; no live execution. Text inventory and pg_depend alone are not proof of all dynamic/external calls, hosted validation or full rollback. R10 bindings remain NULL, readiness false; digest unchanged 0ad7b7f28c255b0e7f5287f406d64d6c7b8709c1c39ec21c7b9b6dcf8d68e439. Existing CI on e4859356 install + tsc PASS, full regression in progress at preflight. No DEV writes or PROD access.

## AI-12.13 — retired availability intent removed from fresh Gemini contracts (SOURCE)

AI-12.10/.11 cumulative CI 47727143409, job 146327951386: 2481/2481 PASS, zero failures/skips, TS and Deno PASS. Actual shared schema still advertised WORKER_AVAILABILITY in contradiction with the retired profile. Both fresh schemas now omit the kind; old cached output is recognized only for fail-closed compatibility. A stale kind cannot authorize bio/name/skills/mode/area/taxonomy/legal-capacity mutations or send final advisory hints. No role handoff, no new semantic regex, old V1 client read compatibility retained. Need schedule and confirmed Agreement calendars unchanged. Updated existing handler injection regression with a malicious simultaneous bio/name/service edit, additional schema/guard unit case. No paid Gemini, hosted deploy or DEV writes. CI qualification pending for this commit.

## AI-12.14 — close permanent team-capacity writer, preserve real task seats (SOURCE)

Read-only DEV evidence: public.rpc_save_worker_capacity(text,jsonb) md5 890754e50d39dc80e1f147a6d4037423, ACL {postgres=X/postgres,service_role=X/postgres}, postgres-owned, zero SQL text callers. Actual submit and stale response routines validate task remaining slots independently and snapshot historical workerTeamCapacity; the legal provider capacity per service is distinct. Retire only the obsolete permanent writer via same-signature fail-closed replacement (postimage md5 6d9b532c25c672c715722844bf8fcbd5), no field/data deletion, no widening of rights. Preserve worker_capacity_document and V1 signed payload until coordinated schema transition. Added pre/post/ACL assertions, exact original rollback and isolated tests; also protected the existing rollback specimen with the same unconditional source-only R10 guard (previously absent). Read-only RLS/ACL inventory: app_profiles own insert/update + signed save policies, availability rules/windows authenticated SELECT not INSERT/UPDATE/DELETE; worker_match_preferences has broad relation ACL including anon but RLS own auth policies, review effective grants/active columns before removing them. No DEV write, paid calls or PROD access. Pending CI + active Edge package reference review.

## AI-12.15 — active owned-profile projection and physical removal of client role transfer (SOURCE)

CI 47727871359 job 146330514267: 2482/2482 PASS, TS+Deno PASS. Actual legacy profile RPC returned tools, vehicles, licenses, team_capacity and capacity_revision and the active saved-profile decoder rejected the whole read if those retired facts were malformed. Extracted decodeOwnedWorkerProfile with ownership, role, lifecycle, current-fact and area validation; old RPC and historical signed AI/application envelopes remain unchanged; new active projection contains only current display facts. Home now uses profile state alone. Narrowed public TypeScript command to name-only (runtime rejection of old inputs retained), aligned demo writer and removed retired client transfer store, declaration and lexical role confirmation helper; removed opposite-domain navigation mapper and role suggestion type; V1 wire hint compatibility retained without action. Tests prove active read is identical with or without old malformed fields, still denies cross-account or invalid core facts, and scan source for any role-transfer callers. Current full CI needed before qualification; no hosted deploy, reset, paid provider or PROD.

### AI-12.15 verification follow-up

Exact readback found a doubled escape in the AI-12.14 rollback-guard test regex. Corrected the assertion and verified the new literal actually matches the real rollback specimen. This fixes the test harness, not the SQL definition. Full cumulative CI remains required; previous in-flight runs are not counted as passed.

## AI-12.16 — CI repair and explicit application receipt entry

CI 47729684288 job 146336586096: 2481/2486 PASS, 5 failures + TS missing import; Deno PASS. AI-12.14 SQL rollback test passed after escape fix. Actual application route retained the removed generic transfer store and the receiving route no longer consumed its token; replaced with the existing account-generation/one-use worker correction mechanism and a bounded service suggestion from a fresh application receipt, never from the other AI interview. Prefill only if no existing unsent input or pending command, no automatic dispatch or Save; signed V2 path unchanged. Corrected stale projection assertion to verify new actual decoder, and diagnostic fixtures now exercise malformed area under active WORKER_AREA and independent bio under CORRECTION rather than obsolete availability intent. Retired intent remains write-free; malformed active area remains a rejection. New ownership/one-use test. Pending cumulative CI; no hosted changes.

### AI-12.16 follow-up CI 47773737792

2486/2487 PASS, TS+Deno PASS. Previous five failures resolved. Remaining component test expected the old preformatted sentence instead of the new service label callback. Corrected the test boundary and added actual route binding assertion. Editable sentence, owner generation, one-use, no automatic write still tested in ai-role-handoff.test.cjs. New cumulative CI required.
