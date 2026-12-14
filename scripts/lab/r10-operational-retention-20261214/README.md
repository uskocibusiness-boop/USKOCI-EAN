# R10 operational retention: approved 30-day / 90-day subtypes

This successor implements three narrow capabilities already present in the approved R53/O-09/O-10 rules. It follows the reviewed CORE844 source and declares 850 application routines (849 functions and one existing procedure), 170 relations including sequences, and 160 tables. The final original native run [49265610276](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/runs/49265610276), source `28de5f7e014b040c8394ec2122f59aa588273bd2`, has completed successfully: all 27 native SQL cases (including all nine operational cases), 11 client projections, the four structural phases, separate clean installation, configuration and actual HTTP/Auth lifecycle. Earlier failures below remain historical records of their original attempts.

## Exact scope

| Existing relation / subtype | Server clock | Action |
| --- | --- | --- |
| marketplace_audit_log: exact export and retention operational events | created_at + 2,592,000 seconds | Delete the settled technical event only. Canonical export/job/cleanup receipts remain. |
| notification_push_attempts: terminal transport | created_at + 2,592,000 seconds | Delete an ordinary attempt only when the preserved parent already fences every resend; otherwise remove personal transport payload and retain the minimal spent authorization. |
| notification_deliveries: PUSH only | created_at + 2,592,000 seconds | Clear title/body after the canonical terminal/spent state; preserve event, recipient, dedupe identity and push_started_at. IN_APP content is outside this subtype. |
| marketplace_audit_log: ACCOUNT_BLOCKED / ACCOUNT_UNBLOCKED | created_at + 7,776,000 seconds | Delete only the historical access event after checking the canonical current block revision and concrete safety context. Current block state and command receipts remain. |
| support_operator_audit_v5: exact read-access actions | created_at + 7,776,000 seconds | Delete DETAIL_READ, MEDIA_READ, MARK_READ, INBOX_OPERATOR or INBOX_SAFETY after exact actor/case/hold checks. Grants and case/evidence history remain immutable. |

The original fifteen policy rules are unchanged. Three subordinate adapters are exact closed JSON contracts: technicalLogs, notificationTechnical and securityLogs. A bad subordinate adapter disables only its own dataset. The status RPC becomes R10_RETENTION_V7 with nine datasets; the earlier six capabilities keep their existing clocks, scopes and actions.

The source map and exact approved rule document are pinned in review-input.json. There is no blanket audit-table delete, generic support expiry, invented device lifetime or new legal purpose.

## Execution and recovery

The existing private.retention_maintenance invokes the new synchronous database work. No table, job queue, worker, Cron task or external provider action is added. The existing account, export, push, support and safety locks protect the same producers and canonical parent rows. Busy rows use nonwaiting fences; protected rows do not hide later independent eligible work behind a fixed scan prefix.

Each relation has a budget of 1..25 actual mutations per invocation. Four partial indexes select the exact relevant event/action/state subsets by created_at and ID. A fully minimized PUSH_SINGLE_TARGET_RETIRED_V1 receipt is excluded from both the attempt selector and its partial index. The replacement CHECK requires the exact three-key receipt and cleared transport fields, including error_code, so repeated maintenance does not reread completed receipts or count them as deferred.

A retained one-shot receipt keeps the authorization UUID, original admission SHA256, terminal state, delivery identity and claimed timestamp. An exact old retry can retrieve its existing result. Changed input conflicts, the unique authorization remains spent, and neither one-shot nor normal claim can send it again.

The same CHECK also repairs a concrete existing producer mismatch: private.admit_push_opportunity_single_target_v1 already emits OPPORTUNITY_AVAILABLE for WORKER, while the old constraint admitted only MESSAGE_RECEIVED. This package admits that single existing opportunity shape with every common target/device/session/deadline restriction intact. New admissions still require current target revision, recipient world, active device/session, consent and expiry no more than 24 hours away. Only the exact already-recorded input may recover an expired receipt.

Active account holds and closure work, pending export artifacts/downloads/cleanup, pending transport, concrete safety reports/evidence and open nonordinary cases preserve their necessary records. Need deletion/cancellation recovery and other business command receipts are outside the technical event allowlist.

## Source and fixture contract

Apply schema.sql, new-functions.sql, guards.sql, integrations.sql and grants.sql in that order. There are six new private-only functions and eight changed definitions. The explicit closure source signature set grows from305 to312, adding the six new helpers and the already-existing opportunity admission function. No production policy binding, legal acceptance or final source seal is activated.

The prepared fixture inherits corrected CORE integrations cdc62a2a73cbc61608339a35d6aa01cc8901165d, fixtureee2f3052a81f5d00d0b6dd04b7b49c8f7ae1cfea and reviewadb5a2501a0bb7be73bca54b12c0ab65e4bed3dd. The CORE schema is e87f17e4a6ec839abf50eada6088a5e46c1846ac; its scoped ROWS_REMAIN constraint and fixture UUID typing corrections do not change source305. The underlying812 source and immutable archive come from actual owner run49232904780. The connected run recorded CORE SQL8 PASS and inherited the exact previously successful827 SQL10 bytes; its other failures are not reclassified as a complete PASS.

prepare(existingDb=null) uses the existing qualified797 → frozen812 → reviewed827 → reviewed844 chain. It does not execute the historical812 behavior suite. An existing native database must satisfy that chain's qualified797 input contract. The native runner may then verify the actual owner812 preimage and independently commit/capture the complete850 installation; this fixture alone makes no such claim.

Temporary admission uses the original o10_enable_source/o10_restore_source helpers. The closed readiness body is compared with the corrected CORE definition. After a full850→844 catalog comparison, CORE.restore({sourceAlreadyRestored:true}) requires false readiness and an empty source backup before continuing the exact827→812→797 ancestor restoration. No trigger, privilege or structural check is disabled.

## Recorded fixture correction

Run49244917251/job151500300106/source979873e39c843ef999131676d553203c452ba574 recorded the original7 PASS/2 FAIL result. Its original job log is Git blobb440bce42c25631277c951903b12c27377b55e01. The export-artifact fixture now fixes parameter types as UUID before rendering them into a text object path. The opportunity fixture previously inherited the deliberate DRAFT Worker created by Auth, so the genuine target guard correctly rejected it before the device assertion. It now opens the original owned Worker session, supplies a declared synthetic reviewed V2 profile envelope with the genuine JSONB digest and live catalog, and calls original private.complete_worker_profile_v1. ACTIVE and the server FIRST_ACTIVATION clock are observed only after that guarded call. No direct status write, trigger replacement, manual activation GUC, model call, SQL product change or change to the nine business scenario bodies is used.

## Targeted execution

Set USKOCI_OPERATIONAL_RETENTION_PROOF to an output JSON path and run:

```sh
node --test --test-reporter=tap scripts/lab/r10-operational-retention-20261214/behavior.test.cjs
```

Then set USKOCI_OPERATIONAL_RETENTION_PROJECTIONS_PROOF to the same original JSON and run:

```sh
node --test --test-reporter=tap scripts/lab/r10-operational-retention-20261214/client-projections.cjs
```

The nine SQL scenarios exercise exact source/policy/ACL gates, server-clock boundaries, real Need/export recovery, pending actions/holds/closure, terminal push handling, both actual one-shot producers and their replay fences, block command replay and safety evidence, immutable operator access, and an older protected prefix exceeding100 rows. Every scenario rolls back its rows; the final proof passes only after all nine cases and every catalog restoration pass.

The proof contains original authenticated disabled, enabled and one-bad-binding V7 RPC responses. The two client tests run them through the production service and decoder; their only transport seam supplies those original responses. Synthetic historical clocks, export artifact states and provider FATAL results are declared relational fixtures. No provider request, physical Storage deletion, native PostgreSQL run, hosted mutation or release is implied.

The final clean850 installation, source/projection hashes, HTTP/Auth results and approved-configuration evidence must come from their actual isolated native run. Existing812 evidence must not be relabeled850.

## Current hosted and installation boundary

The exact reviewed LAB812→850 forward has been applied once as migration `r10_operational_retention_20261214` / `20261214114946`; independent full readback is `OPERATIONAL_HOSTED_850_READBACK_PASS`. See [the actual hosted execution](../../../docs/plan/proofs/r10-operational-retention-20261214/hosted-execution-20261214.json) and [the original successful archive](ci/run-49265610276/). Do not rerun the upgrade or unchanged native suite to reconstruct this result.

The original approved-configuration preflight has also passed on actual LAB850. Configuration and source readiness remain unactivated until the existing worker runtime sequence is complete; use only [the current hosted admission package](hosted-activation/README.md). The final clean SQL, reference SQL and bucket specification were truly installed on a second empty isolated stack without historical migrations. They still contain explicit local-target guards and are qualified clean sources, not a standalone public-PROD installer. A future approved empty PROD needs its own reviewed target/platform admission; do not bypass LOCAL_ONLY or loopback guards.
