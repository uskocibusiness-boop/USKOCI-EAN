# Task-only notification, matching-history and inherited-hold regression

This proof covers one narrow source correction after native run 49156096781. It does not claim a new native, hosted, provider or phone qualification.

## Source identities

The immutable RED source is commit e41f87b7a998a1536f6246ceb825155d518673d8, package manifest f6ddb34a989d493144b7b1365f6a039185d2ca2e85241d81c699d0ab47394359. Its 797 application bodies are compared with the unchanged successful native application SQL, SHA256 b713565238c12b80ac8dcfcb2003e6eff5ee6415975daa77de3ac29740715999.

The GREEN package manifest is c105c603f2b2a12f855eb665c6d1b37abb9f6eeb165acefd05cf3e5366819068. All 797 bodies are checked; only the five explicitly admitted scope/snapshot/relation/row-blocker/executor routines differ. Existing closure equality fixes remain part of the baseline.

The test owner changed only scripts/lab/need-retention-20261213/task-scope-hold-regression.test.cjs. Production scope/runtime/build and generated files belong to root_wi_contracts.

## Actual RED and GREEN results

| Case | Immutable RED | Reviewed GREEN |
|---|---|---|
| CLARIFICATION question copies | The actual retention executor deletes the Need and QA rows and returns SUCCEEDED, but leaves 2 events, 4 deliveries and 2 attempts. | All 2/4/2 target copies are removed. Other task events, the other Need/private location and all three accounts' profiles remain unchanged. |
| Latest M02 task-only facts | Actual capture triggers create source kinds 7/13/14. Actual GC retains their 3 latest task-owned rows even after task retention. | All 3 unheld task facts are erased. Other-task facts and WORKER_CAPABILITY kind7 stay byte-equivalent as JSON rows. |
| Conversation-held M02 tombstone | The original source has no task-journal cleanup, so the held tombstone remains along with the incorrectly retained unheld facts. | An actual batch DELETE creates a payload-null tombstone. Claim captures the proven review/conversation identity, actual GC prunes its earlier positive image, and a subsequently installed conversation hold protects exactly that tombstone. Unheld keys still progress. Release and a new claim remove the remainder. |
| Held response worker | The parent response remains, but its owner-less version row is deleted. | The exact held version remains. The unheld version and task-private location are erased; the other response/version/task/profiles remain unchanged. |
| Held push recipient | The parent delivery remains, but its owner-less push-attempt row is deleted. | The exact held attempt remains. The unheld attempt and task-private location are erased; the other attempt/task/profiles remain unchanged. |

Final identical test source: RED 0/4, GREEN 4/4. There were no skipped or cancelled tests. The original pre-regeneration RED, its test snapshot and the first successor result have also been preserved without rewriting.

## Recovery correction in the test

The first successor run already passed all four principal bug assertions. Its three recovery tails incorrectly expected the same finished attempt to execute again after hold release. The actual executor correctly returned its immutable WAITING receipt. No production change was made for this test error.

The final test first verifies that same-attempt replay. It then makes only the private scheduling field next_attempt_at historically due in the disposable fixture, calls the real claim RPC, requires the same job and a new attempt, and proves the old attempt is rejected. The real new attempt reaches SUCCEEDED after the actual hold-release RPC. Both RED and GREEN were rerun with this exact final test source; the RED still fails on the original four business assertions.

## Fixture and proof boundaries

The existing PGlite loader imports the qualified 771 base plus the exact 797 overlay, including real table constraints, triggers, owners, ACL and business functions. Its documented managed Auth/Storage and fail-closed PostGIS seams remain unchanged. Synthetic policy input, one exact local-source-seal admission and the historical canonical cancellation clock are existing isolated fixture mechanisms. Original source is restored and the whole scenario rolls back after every case.

QA, response and push-attempt records are valid persisted historical relational fixture inputs. The test does not claim to have executed the full QA classifier, public ask/answer admission, response submission UI or a push provider. It calls the same unchanged private.emit_event used by the real QA routines and retains all application triggers. M02 history comes from the actual capture triggers, not fabricated journal inserts. Holds, claim and execute use the actual service RPCs.

JSON observations contain counts, booleans, body/source hashes and safe outcome fields; no raw private content, credentials or external account identifiers. Reporter logs are original Node output bytes, stored with the existing .tap suffix rather than reformatted.

## Repeat locally

From a checkout containing the archived native proof and its Git baseline object:

```sh
USKOCI_TASK_SCOPE_BASELINE=1 node --test scripts/lab/need-retention-20261213/task-scope-hold-regression.test.cjs
node --test scripts/lab/need-retention-20261213/task-scope-hold-regression.test.cjs
```

The first command intentionally fails on immutable e41. The default command checks the reviewed current package. USKOCI_TASK_SCOPE_PROOF may point to a fresh absolute JSON output path for either mode.
