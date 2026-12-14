# R10 followup — owned native qualification

This adapter qualifies the reviewed R10 followup on the existing owned PG17
runner. It does not deploy to LAB or DEV, publish policy, attest source readiness,
or replace the existing HTTP/Auth transport.

## Exact input and execution

The direct installer is the original qualified795 application from native run
49173065999, source637d43b4fbb452f6b3ddffd0ad7b1c1881df7a98. Its application,
full object provenance, reference, bucket, replay, post-COMMIT, HTTP and Auth
receipts are individually pinned by harness.py. The current common manifest is
5204a1dbee15fc65f16d0c229c0ddba3ee1b83f2f2de380dacda40c16e8e400a.
The complete nine-replaced/two-added routine successor is the already reviewed
common package; this adapter does not generate alternative business definitions.

The runner calls qualified_baseline() before installing the795 source, then
qualify_candidate(runner, installed_capture, installed_manifest). The latter
requires scenario r10-followup-candidate, verifies the real owned Docker/PG17
instance through the existing runner, and projects the complete expected
postimage with the existing catalog-projector.cjs.

One explicit READ COMMITTED transaction records five structural phases:

1. R10_BASELINE: exact795 installation.
2. R10_FORWARD: exact reviewed forward,797 routines.
3. R10_ROLLBACK_RESTORED: exact reviewed rollback,795 routines.
4. R10_SAVEPOINT_RESTORED: restoration of the original transaction savepoint.
5. R10_FINAL: exact forward replay,797 routines, followed by COMMIT.

The local adapter replaces only the two exact hosted target checks in each
pinned forward/rollback with the existing owned-local target check. All original
source, metadata, ACL, policy, active-work and function-body guards remain.
Complete catalog/definitions, all170 relation identities, physical pg_attribute,
Storage bucket configuration and four real local seals are checked at every
phase. No relation or rowtype is added by this successor. Independent captures
after COMMIT and after the semantic rollback must equal the expected797 state.

## Semantic probe

behavior.sql reuses the existing policy and scenario setup helpers inside a
separate rollback-only READ COMMITTED transaction. It emits exactly thirteen
ordered PASS receipts only after the corresponding real assertions succeed:

| Cases | Actual boundary |
| --- | --- |
| AI_ORDINARY, AI_AGED_REVIEW, AI_AGED_BLOCK | Canonical claim/execute, actual row deletion and same-attempt replay after approved30d/90d periods. |
| AI_PERIOD_AND_OWNER | Younger messages/abandonment and another account are retained; eligible work continues. |
| AI_HOLD_RECOVERY | Real scoped hold before and after claim, immutable blocked receipt, new recovery attempt and stale-attempt denial. |
| AI_DURABLE_AND_SOURCE | Durable media/irreversible origin are retained; late source mutation prevents deletion. |
| CONSENT_DUE | Actual canonical CLOSED precedes three-calendar-year deletion through existing maintenance; legal documents and closure receipt remain. |
| CONSENT_CLOSED_WRITER | Genuine prior acceptance remains replayable; a new closed-account acceptance is denied. |
| CONSENT_CALENDAR | Leap-day and UTC calendar vectors, before/after anniversary and another session timezone. |
| CONSENT_HOLD | Actual account hold protects only its account without hiding another due account; release permits deletion. |
| CONSENT_CANONICAL_CLOCK | Four non-final, inconsistent or malformed closure receipts cannot authorize deletion. |
| CONSENT_ATOMIC_RETRY | Interrupted deletion/audit roll back; bounded retries report actual25/2/0 deletions. |
| CONSENT_STRICT_ADMISSION | Shorter/foreign/extra/null policy metadata and a changed executor source are denied; exact source restoration is verified. |

The fixtures are explicit: synthetic Auth rows pass actual application triggers;
a declared Auth metadata deletion outcome is followed by the real completion and
finalization RPCs; historical clocks are changed only after the real CLOSED or
abandonment transition. The readiness seam substitutes only its one exact final
source seal, retaining all structural/body guards. The original definition and
seals are restored before the transaction rolls back. These cases do not claim
concurrent-session or GoTrue HTTP evidence. The unchanged native HTTP/Auth stage
runs afterward and provides its own real service lifecycle evidence.

## Proof and execution status

Source blobs and static review are not native PASS. The runner must actually
produce the five phase receipts, thirteen semantic receipts, independent
post-COMMIT/post-behavior parity and final HTTP/Auth qualification. A failed
invocation retains only validated, non-sensitive completed phase/case receipts
and remains a failed qualification. Production readiness stays false and all
four original bindings stay unbound outside the disposable semantic transaction.

Targeted source/admission tests: native-rehearsal/test_harness.py. They are
separate from database execution; the CI log records their actual outcome.
