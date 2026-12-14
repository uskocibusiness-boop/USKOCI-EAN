# Hosted850 source and event-erasure admission

**Executed 14 December 2026.** The exact generated package in `prepared/` was
applied once to the approved LAB as migration `20261214130813`; independent
post-COMMIT readback at 13:08:23 UTC confirmed source readiness and event erasure.
See `docs/plan/proofs/r10-operational-retention-20261214/hosted-source-admission-execution-20261214.json`.
Do not repeat the historical configured/source-false preflight or forward against
the admitted state. `prepared/readback.sql` is the durable installed-source check.

The builder remains a **source preparation tool**: it does not connect to
Supabase, run a native harness, create a credential or change a worker setting.
Root executes concrete generated SQL only after actual prerequisites are proven.
This admission does not replace positive hosted user journeys or device proof.

The existing owner order authorizes continued implementation in isolated LAB
`fvyqqudqvizjrxaflhex`. O-09/O-10 and the recovered original R53 provenance remain
the authority for the unchanged published configuration. This package preserves
that authority; it does not ask for it again or claim a new professional legal,
processor, public-release or device-delivery certification.

## Required actual state

1. The reviewed `r10_operational_retention_20261214` migration and its independent
   `OPERATIONAL_HOSTED_850_READBACK_PASS` have completed: 850 routines, 170
   relations, qualified source, no source or erasure attestation.
2. Actual Vault-backed HTTP requests have returned the three expected results:
   push `READINESS_RECORDED` with `enabled=true`, export `TICK_COMPLETED`, and
   closure `MAINTENANCE_CHECKED` with all counters zero and
   `retention.notReady=true`. `DISABLED`, a nested blocked counter, a pending
   response, timeout or transport error cannot qualify. Request IDs are the
   actual returned IDs, never guessed IDs or a lookup of the latest response.
3. The existing `uskoci_edge_workers` job is active with its unchanged one-minute
   command, and the actual push trigger is `O`. The authoritative
   `PRE_V3_PUSH_READINESS_V1` observation is enabled and less than 300 seconds old.
   All three response proofs must also be less than 300 seconds old when the
   capture, preflight and in-transaction application guards run. Repeat only an expired actual
   transport probe; do not repeat unchanged business/native qualification.
4. The **original successful native850 configuration** has been published and
   independently read back. Its one policy, 15 rules, exact R53 pair, nine
   periodic binding observations and export binding are present; both closure
   bindings are still NULL and source readiness is false. Export, retention,
   closure and Storage work surfaces remain empty for this initial admission.

The required order is workers and trigger, then original configuration, then
this admission. A capture taken while the trigger is `D` is rejected. Changing a
copy of that capture to `O` is not an actual capture and cannot pass the generated
database preflight against the real state.

## Prepare and capture

After root has the actual positive probe IDs, generate one read-only query:

```sh
python3 scripts/lab/r10-operational-retention-20261214/hosted-activation/build.py capture-query \
  --push-request-id "$USKOCI_PUSH_PROBE_ID" \
  --export-request-id "$USKOCI_EXPORT_PROBE_ID" \
  --closure-request-id "$USKOCI_CLOSURE_PROBE_ID" \
  --output /private-evidence/hosted850-admission-capture.sql
```

The `/private-evidence` examples represent the existing private evidence
directory chosen by root. The three variables contain only actual numeric
request IDs, not credentials. This command prepares SQL and makes no request.

Root runs the query through the authorized LAB read-only path and saves its
`hosted_activation_capture` JSON object and SHA256. The query uses one read-only
repeatable-read transaction, the unchanged original configuration readback guard,
full catalog capture and actual runtime observations. It never returns a secret
value, HTTP header, raw HTTP body or error message. Provider/configuration rows
are preserved through hashes; no personal legal-acceptance values are returned.

Prepare the concrete admission from those exact saved bytes:

```sh
python3 scripts/lab/r10-operational-retention-20261214/hosted-activation/build.py build \
  --capture /private-evidence/hosted850-admission-capture.json \
  --capture-sha256 "$USKOCI_CAPTURE_SHA256" \
  --output /private-evidence/hosted850-admission
```

The output is `preflight.sql`, `forward.review.sql`, `readback.sql` and
`manifest.json`. A missing or rejected input produces no successful admission
manifest. Root reviews the manifest and exact SQL, runs preflight, applies the
forward once and performs the independent readback. There is no caller-provided
`approved=true` switch and no default or native digest used as a hosted seal.

### Refresh an expired probe after configuration

The original worker-activation probes deliberately require the earlier closed
policy/trigger-D phase. Once configuration is published, use this separate
bounded path if the original response window expires:

1. Generate `capture-query` with the same actual former IDs and add
   `--for-reprobe`. Root executes this read-only query and saves its exact JSON
   and hash. It requires the original published configuration, source false,
   empty privacy/Storage work, the existing active worker job and actual trigger
   O. It records expired or absent former responses without upgrading them to
   successful/fresh results.
2. Run the `reprobe` subcommand with `--capture`, `--capture-sha256` and `--output`
   for that saved capture. It verifies both full native850 maps and generates
   only `configured-probe.sql` and its manifest. Root executes those reviewed
   bytes once. They repeat the full actual catalog/configuration/empty-work
   guards, validate the existing pg_net API and the actual own-LAB Vault
   configuration, then queue the same push probe, empty export tick and bounded
   closure maintenance. Credentials stay inside PostgreSQL and the HTTPS
   `apikey` header; only the three new numeric request IDs are returned.
3. Use the **new actual response IDs** with ordinary `capture-query`, without
   `--for-reprobe`. All three real successful responses and freshness gates must
   now pass before `build` can prepare a source admission.

The re-probe capture has a distinct schema and is rejected by the source
admission builder. `reprobe` creates no readiness DDL, policy, source singleton,
Cron or fabricated observation. It cannot turn an old response into an accepted
current response.

## What is actually admitted

The unchanged hosted-upgrade helpers authenticate original native run
`49265610276`, source `28de5f7e014b040c8394ec2122f59aa588273bd2`, its complete ZIP,
GitHub lineage, all source hashes, clean installation, HTTP/Auth evidence and
four configuration cases with 19 rejected controls. This verification reads
existing evidence; it does not execute those tests again.

The full actual hosted catalog must match **both** original qualified850 object
maps. The one explicit operational difference is the already observed push
trigger `D` in the native source and `O` in the target. Only that one field is
adjusted in a private comparison copy. All generated database guards retain the
actual `O` capture, all eleven hosted catalog sections, full routine definitions,
sequences, views and event triggers.

The DDL changes exactly one qualified literal in
`private.retention_ai_source_ready()`: its historical source-digest comparison.
All table/column/foreign-key conditions, 13 trigger checks, three helper pins,
function header, owner, ACL and settings remain intact. The comparison is
replaced with the source digest measured in the actual post-worker hosted
capture. Readiness's own body is deliberately excluded from the digest it
compares, so the generated postcondition requires that source, schema and
erasure digests remain exactly unchanged by this admission.

The second mutation inserts one matching singleton into existing
`private.closure_erasure_source_v5`. The resulting binding must be
`OWNER_AF_D22_EVENT_ERASURE_V1`, provenance `OWNER_AF_D22`, with
`legalPolicyAttested=false`. `private.closure_source_v5` remains empty and the
legacy closure binding remains NULL. The generated audit records the concrete
hosted capture, source/schema/erasure digests, original native qualification,
configuration and preserved owner authority. It also preserves the exact three
actual HTTP request IDs, response hashes, timestamps and admission observation
time, so this evidence survives ordinary pg_net response-cache cleanup.

The original configuration, legal documents, processor/provider inventories and
legal-acceptance count are unchanged. No table, worker, Cron, provider fact,
credential, owned closure command or new legal acceptance is created. The
separately generated readback understands the one admitted source change; the
old configuration readback deliberately still requires the unattested preimage
and must not be used as a post-admission readiness check.

The independent post-COMMIT readback verifies the immutable admission audit,
full current source/metadata, admitted digests, policy/document bindings and the
current event-erasure binding. It does **not** depend on the old responses still
being in `net._http_response`, their age still being below five minutes, the
absence of legitimate new jobs, or an unchanged legal-acceptance count. It
reports current work counts, job and push-readiness state separately from the
historical admission probes. This verifies installed source; it does not certify
that an external worker/provider configuration can never subsequently change.

## Failure and evidence boundary

Every mutation and its full postimage checks run in one transaction under the
existing table locks and a package advisory lock. A failing guard aborts the
transaction. The advisory lock does not claim control over unrelated
administrators, and subsequent source drift makes the existing runtime source
predicate fail closed.

After COMMIT, periodic work or an owned reviewed closure command can become
eligible. No blind reverse migration is provided for potentially irreversible
work. An empty HTTP success is evidence of transport authentication and handler
configuration; it is not proof that a person's account was erased. Actual
closure still follows the existing owner command, generation, blocker,
Auth/Storage and final readback rules.
