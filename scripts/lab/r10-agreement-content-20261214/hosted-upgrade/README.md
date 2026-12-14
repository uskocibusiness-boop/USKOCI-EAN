# Qualified Agreement812 installation on the existing LAB

## Actual LAB installation — 2026-12-14

The standard migration `r10_agreement_content_20261214` / `20261214075536`
was applied exactly once on `fvyqqudqvizjrxaflhex`. Its independent post-COMMIT
readback is **AGREEMENT_HOSTED_812_READBACK_PASS**:812 routines,170 relations,
source readiness false, all bindings NULL and policy inactive. The exact applied
forward is229512 bytes, SHA256
`3a77a6b63b87d9fd2483392f727884e6ff3f54aeb7ae1a83889fb710d99bb3af`.
See the [execution evidence](../../../../docs/plan/proofs/lab-r10-integral-20261214/agreement812-hosted-execution.json)
and [remaining actual transport prerequisites](../../../../docs/plan/proofs/lab-r10-integral-20261214/configuration-next-step-review.json).
The instructions below describe reproduction and admission; this installation
must not be repeated.

This is the hosted wrapper for the exact six SQL files qualified by native run
[49232904780](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/runs/49232904780),
source `deb8939ea8dd3b775572206c6c7ed0efa90854b5`. It does not modify those files,
the existing native harness, the fifteen policy rules or the current source
readiness declaration.

## Required predecessor

The installed `terminal_task_retention_integral_20261213` has797 routines but is
not the Agreement package's qualified797 predecessor. The ordered existing
successors are:

1. `profile-retired-final-20261213/forward.sql`:797→795. Removes the four retired
   profile fields and two guards; preserves the qualified retention/closure fixes.
2. `r10-retention-followup-20261213/forward.review.sql`:795→797. Installs the
   qualified AI security and closed-account legal-consent retention code.
3. This package: qualified797→812, with170 application relations unchanged.

Each earlier package retains its existing preflight, transaction and readback.
Never repeat an applied migration or infer source equivalence from a count.

## Reproduction and admission

Obtain a new READ ONLY capture using the unchanged
`scripts/bootstrap/capture-metadata.sql` after the first two successors. Keep
the complete capture privately outside the repository. Read the actual
`current_setting('composite_type_mismatch',true)` separately.

```sh
python3 -B scripts/lab/r10-agreement-content-20261214/hosted-upgrade/build.py \
  --capture /absolute/private/hosted-r10-797-metadata.json \
  --capture-sha256 <exact-file-sha256> \
  --composite-type-mismatch ABSENT
```

`ABSENT` denotes the actually observed NULL setting on hosted PostgreSQL17.11,
not a request to disable a setting. When the observed value is `error`, pass
`error`; all other values are refused. The generated SQL pins that exact engine
version and observed setting. It changes neither one.

The builder verifies all797 routine metadata/definitions, every application
relation/constraint/index/policy/trigger/default ACL, Auth/Storage application
hooks, sequences, views, event triggers and pre-request authority against the
qualified native797 object map. It reuses the existing independently derived
Agreement catalog projector. The projected812 state must then match every
object in the actual successful native812 artifact. The original46-member ZIP
is checked against its fixed SHA256 and CRC; its package hashes bind all six
SQL inputs.

Small SQL guards retain the complete catalog values through SHA256 checks.
Before generating them, the JSONB text encoder must reproduce every original
server section's count and MD5. It refuses floating point values. Full stored
definitions, sequences, views and event triggers receive separate SHA256 checks.
Hosted operational metadata is pinned to this actual host; it is never copied
from the native test platform.

## Execution

Review the manifest and exact `forward.review.sql`. Run `preflight.sql` on
`fvyqqudqvizjrxaflhex`; it requires the LAB environment marker, qualified797,
closed source readiness, four unbound bindings, no active privacy execution,
the unchanged engine and no prior migration with this name.

Use the standard migration tool exactly once with the manifest's
`migrationName`. The forward repeats admission inside its transaction, locks
the three changed tables, concatenates the six original SQL files in their
qualified order, validates the complete812 catalog and all original physical
attribute fields, and requires the four locally measured digests to change.
Only the four declared new attributes may be added. On this observed17.11 host
they must have no options; on a host with the `error` safety setting their exact
decimal `pg_attver` tokens must be valid unsigned nonzero64-bit values. Existing
attribute options are always compared exactly. No OID-dependent native seal is
copied and no application protection is disabled.

After success, `readback.sql` verifies the complete812 source, new attributes,
closed gates and exactly one real migration-ledger entry. Capture the full
hosted postimage and record the returned locally measured digests separately.
No further native/business qualification is claimed by a generated package or
by a schema readback.

## Rollback and retained boundaries

A failed statement/guard aborts this one migration transaction; none of its
partial changes is a successful installation. Preserve the exact catalog and
affected rows before application. The canonical cancellation backfill invokes
the existing `updated_at` and Agreement invalidation triggers on matched
historical rows. That is part of the qualified source. A schema-only reverse
after COMMIT cannot reconstruct former timestamps/cache revisions or physical
attribute positions and is not provided as a misleading exact rollback.
Post-COMMIT recovery needs the preserved preimage and a separately reviewed
recovery action; do not blindly drop new columns or rewrite migration history.

Installation does not activate R10 source readiness, export/closure/retention
bindings, a new policy or a cancellation expiry period. CANCELLED Agreements
remain outside periodic content deletion. Hosted HTTP/Storage/Auth, Edge
alignment and physical-device proof remain separately recorded steps.
