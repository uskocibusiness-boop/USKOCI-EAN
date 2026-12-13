# AI-006 / SQL-014: recovered final post-Save retirement

## Provenance and current boundary

`forward.sql` is the exact SQL text recovered from the already-applied LAB
migration `20261213141036 / taxonomy_postsave_final_retirement_20261213`.
Its execution **predates this continuation**. This session did not apply it,
run it again, or mutate LAB/DEV while recovering these files. The database
ledger does not establish the original executor or original test results.

At checkout `eb7ee080972e9b1bc13d125d27c2a19f5df2be43`, the central plan and
the earlier `taxonomy-postsave-retirement-20261213` package still described
the remaining outbox chain as open. The migration is absent from that source.
The current remote branch still pointed to the same checkpoint when checked;
five other relevant continuation branch tips were older. Their metadata and
the checked boundary are recorded in `provenance.json`; this is not a claim
that every historical remote branch was semantically reviewed.

The recovered forward text has **89,915 UTF-8 bytes (89,909 characters)**, MD5
`83d1b227101e64f8febead7022b4edd9`, and SHA256
`166067ccd1de319358d4d6b0732c51af0522ce5322fd63c4328ad15a9bc7069b`.
Preserve its captured bytes. It is a historical guarded upgrade source,
not a script to rerun on the already-upgraded LAB or the DEV environment.

## Actual coordinated change

The migration removes the empty V1 review outbox, both outbox/binding control
tables, the queue helper, and the claim/bind-ready/reconcile/finalize RPCs.
It removes the disabled taxonomy Cron row and updates the seven existing
closure, erasure and taxonomy inventory helpers plus the COMMAND_LEDGERS
dataset relation list. No replacement AI system is introduced.

The active V2 signed capture, Need review/Publish, Worker Save and reviewed
Need/Worker binding functions are preserved. The taxonomy export catalog
and export-row reader derive their relation set from the updated inventory;
the removed outbox no longer appears in that projection. The V2 ROOT and
the remaining eleven taxonomy inventory entries are present.

Readback checked all three removed relations, five removed routines,
eighteen preserved/updated routine fingerprints and their owner/ACL,
the zero remaining dynamic SQL references, and the zero taxonomy Cron jobs.
The active client/Edge source search found no caller of the removed objects.
Deployed 410 Edge stubs still exist; their physical deletion is not part of
this SQL recovery and is not claimed complete.

## R10 remains closed

The current digests are:

| Surface | SHA256 |
|---|---|
| Schema | `2ebabe721cbb92bf9ea7a57985d9a45574b73c60e9c176495df894dbb76cd01c` |
| Closure source | `91171275dc809a537dd2446bfdbd2ab4682bf9ec73b9797ba973f056642aca84` |
| Erasure program | `bc738509b0c85c9c933acb085ce8f22c25e163ee625c06291e4701b33c222445` |
| Export projection | `5146eb4d20c26d083f37deb4ae313ac45d39b9f2311514dafdc95c84b6aa74fc` |

`retention_ai_source_ready()` remains false and still pins the older
`b58700102e1b52a95ab29ff912073d34d31f6cf16b37807f4f277ca8d9cbb31c` source.
All four closure/erasure/export/retention bindings are NULL; legal documents,
policy sets and policy rules contain zero rows. None of these gates or
policies was changed to make a check pass. Current SQL/catalog consistency
does not constitute legal attestation, account erasure/export E2E proof,
live Gemini proof, or native device/release readiness.

## Reconstructed rollback

`preimage-manifest.json` identifies twelve exact function definitions in
existing Git source packages, matched to the original ledger preflight's
`pg_get_functiondef` MD5 values. It pins every source file by SHA256.
The ledger itself contains the exact table/column/constraint/index/trigger,
control-row, dataset-relation and disabled Cron preimages.

`python scripts/lab/taxonomy-postsave-final-retirement-20261213/build_rollback.py`
reconstructs `rollback.sql` from those inputs. The generated rollback checks
the final LAB state before restoring the original objects and runs the
original full forward preflight as its postflight. It restores only the
captured disabled Cron row, refuses reuse of its job ID, keeps V2 writers
and R10 gates unchanged, and does not restore the already-retired producers.

The rollback is a reconstructed artifact. Its bytes and twelve function
preimages are verified and its outer SQL parses; a full native or hosted
rollback execution has **not** been performed in this recovery. Do not
represent parser success as runtime or rollback qualification.

## Evidence and next integration

The read-only proof is
`docs/plan/proofs/lab-taxonomy-postsave-final-retirement-20261213.json`.
`readback.sql` reproduces the essential current-state checks without writing.
The recovery verification parses both artifacts and rejects four source
mutations: an extra V2 table drop, CASCADE, a readiness override, and a legal
policy write. These are source boundary checks, not device tests.

With the existing LAB tooling dependency `pglast` available, reproduce those
checks with `python scripts/lab/taxonomy-postsave-final-retirement-20261213/verify_package.py`.

The existing fresh-install owner must incorporate this final state as part
of the whole current LAB schema. No fresh-install source was changed by
this recovery task. Continue the native fresh/upgrade, signed Save/Publish,
R10/export/closure and device qualification in the existing central plan.
