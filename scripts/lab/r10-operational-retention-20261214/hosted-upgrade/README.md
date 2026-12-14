# Qualified LAB 812 → 850 upgrade

Current execution status: **APPLIED_AND_INDEPENDENT_READBACK_PASS** on LAB
`fvyqqudqvizjrxaflhex`. The migration `r10_operational_retention_20261214` has exactly
one ledger record, version **20261214114946**, observed at
`2026-12-14T11:51:15.940249Z`. The independent SQL readback returned
`OPERATIONAL_HOSTED_850_READBACK_PASS`, with 850 application routines and 170
relations. **Do not apply this upgrade again.** The builder and all 18 business
SQL inputs remain unchanged.

The one canonical SQL package is [prepared/](prepared/). The
[execution proof](../../../../docs/plan/proofs/r10-operational-retention-20261214/hosted-execution-20261214.json)
records the actual application, its later preimage, the independent readback and
the bounded worker probes. Original returned facts are preserved in the separate
[sanitized tool responses](../../../../docs/plan/proofs/r10-operational-retention-20261214/hosted-execution-tool-responses-20261214.json).

## Actual qualification and source

Native run [49265610276](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/runs/49265610276),
job `151570428699`, source `28de5f7e014b040c8394ec2122f59aa588273bd2`, completed
successfully. The original proof includes 27 new SQL cases, 11 client projections,
812 → 850 → 812 → 850 with COMMIT, a full installation on a second empty stack,
four configuration cases and 19 rejected negative controls. The actual HTTP
record has 59 PASS steps plus one observation and source restoration; Auth has
11 PASS steps plus source restoration. Both owned stacks were removed.

The complete [original archive](../ci/run-49265610276/original.zip), its 144 original
members and GitHub metadata are preserved in `ci/run-49265610276`. The separate
archive-only run `49267252959` copied the evidence without running business tests.
The original 155-file Git archive object is
`0e68ed3c54a30b35a4eaa351ef54e98885419608`; the publication receipt remains a
historical record that no owner ref had yet been moved by that archive job.

Owner checkpoint `69390ddd3e99082c39ba9237ffa86decd90622c9` differed from the qualified
source only in the central plan and its checkpoint record. All 64 archived
execution source files matched that working source byte for byte. The original
155-file archive subtree is identical in the original archive commit, execution
checkpoint `aa190b65bc35106d62711151d2b54845b7823ee9` and later owner checkpoint
`8ba346f2ee62696f7675e6ead676df883681fdde`: tree
`f0bcef9c9472adec86721a5af19620084ea453d5`. No native tests were repeated for this
hosted preparation, application or source reconciliation.

## Exact input and one canonical package

The private READ ONLY metadata capture is dated `2026-12-14T10:51:39.476638Z`,
6,271,595 bytes, SHA256
`745e2a25f026dce824f80f2e3e6389ac60c72ea7b02c68164c1ba441aede1b27`.
The observed server is PostgreSQL 17.11 (`170011`) and the actual
`composite_type_mismatch` setting is absent. Neither engine setting is changed.
Raw hosted metadata is not part of this package or the public repository.

The byte-exact manifest produced for that actual execution input is preserved as
[hosted-execution-build-manifest-20261214.json](../../../../docs/plan/proofs/r10-operational-retention-20261214/hosted-execution-build-manifest-20261214.json),
SHA256 `6552a1afb9d5bede23ae5520987566c16bbbd35dcb15f8d8b010f752e36443d3`.
The canonical [prepared/manifest.json](prepared/manifest.json) preserves an earlier
capture at `2026-12-14T10:39:50.600664Z`, SHA256
`81cf13d19dc6ae761df91fc6dad53147c666bb204a4f831635a75d5f39ba55aa`.
Only those two capture-provenance fields differ between the manifests. Every
catalog/native/source pin and all three generated SQL files are identical.
Both build manifests retain their historical `PREPARED_NOT_APPLIED` status; the
separate execution proof records the subsequent successful application.

The unchanged `build.py` checked the full 812 predecessor, projected every changed
catalog object, and matched that result against both the upgraded native 850
database and the separately installed clean 850 database. It authenticated the
complete original ZIP and lineage, every source hash, all 11 hosted catalog
sections and the separately captured definitions/sequences/views/event triggers.

[prepared/forward.review.sql](prepared/forward.review.sql) is 589,426 bytes, SHA256
`c89c7c4d85f9e1b5c8f35e73a06ca2daf4d7b40f58cc4e01c0e9740784349a96`.
It contains all 18 original SQL files exactly once in qualified order:
six unfinished-upload, seven Agreement CORE and five operational-retention files.
The six earlier Agreement-content files are the already installed 812 predecessor;
they are checked as provenance and are **not replayed** in this migration.

## Completed application and readback

The successful application used the exact bytes now stored in `prepared/`:

| File | Bytes | SHA256 |
| --- | ---: | --- |
| [preflight.sql](prepared/preflight.sql) | 24,881 | `ed61cf2303f20d0059923373f1785d29de908e1f25a68931b8ff443add2a9541` |
| [forward.review.sql](prepared/forward.review.sql) | 589,426 | `c89c7c4d85f9e1b5c8f35e73a06ca2daf4d7b40f58cc4e01c0e9740784349a96` |
| [readback.sql](prepared/readback.sql) | 27,267 | `88c5e99495c17851f6d6ff3b634e41bd6264ac1a23672a1fffcaa8e4d458140e` |

The forward repeated admission under locks in one transaction and checked the
full postimage before COMMIT. The independent readback verified the full 850
catalog, exactly one migration-ledger record and the closed readiness/binding
boundaries. Its response did not contain a timestamp; the execution proof does
not infer one from the migration version. The actual hosted source/schema/erasure,
export-projection and physical digests are recorded there. No native OID-dependent
seal was copied into the hosted database. The historical root-level SQL paths are
recorded in that proof; they are not a second active package.

The only physical column changes are `retention_jobs.media_relation` and
`retention_jobs.media_asset_id`, plus the reviewed NOT NULL → nullable transition
of `price_rsd` in two response tables. Existing producer guards continue to reject
ordinary missing prices; nullable values serve the qualified retirement path.
All other existing raw attributes, OIDs, dropped positions and options are checked
exactly. No application table, scheduler or credential is created by this package.

A failed admission or postimage guard aborts the transaction. There is no blind
post-COMMIT reverse migration; recovery would require the preserved preimage and
a separate concrete recovery action. This package does not publish a policy,
activate source readiness, send notifications, qualify a phone or release public
production. Configuration must use the matching qualified 850 evidence.

## Remaining activation

At the recorded execution checkpoint, source readiness is false, all twelve
binding results are NULL and source/erasure attestations are zero. The actual
push and export probes returned HTTP 200; the push handler recorded
`PROBE_DISABLED`, while the empty export tick completed. A separate authenticated
closure probe returned HTTP 200 `DISABLED`. These are successful authentication
results with deployment features still disabled.

The existing Edge Function settings `EXPO_PUSH_TRANSPORT_ENABLED=true` and
`USKOCI_ACCOUNT_CLOSURE_WORKER_ENABLED=true` await actual configuration and a new
observed enabled result. These observations do not require another API key. The
recorded worker Cron remains inactive and the push wake trigger remains `D`.
Later configuration, source-readiness or automatic-transport activation must
have its own execution evidence; none is inferred from the installed 850 package.
