# LAB canonical publication: signed V2 binding

This package installs the reviewed `canonical_publish_v2_binding_20261211` change on the isolated LAB project `fvyqqudqvizjrxaflhex`. It changes exactly one routine: `public.rpc_publish_need_canonical(uuid,integer,bigint,timestamp with time zone,text)`. DEV remains read-only.

The direct authenticated canonical RPC previously accepted a valid owned draft and ALLOW decision without independently requiring the signed V2 review/binding receipt. The existing AI review publisher already enforced this receipt, but a direct caller could bypass that route. The new guard uses the existing `private.taxonomy_need_scope_admitted_v2` authority for the exact current Need revision and execution scope. Successful command replay remains before the new guard, exactly as in the captured native preimage.

## Exact change and evidence

| Property | Captured before | Reviewed after |
| --- | --- | --- |
| `pg_get_functiondef` MD5 | `71f0a9283cab6cec8fd1d01b4f2a3d6d` | `cc7ee2fe2ba623045fb2e5c93c6f50d5` |
| `prosrc` MD5 | `87ff9f4b6fa341e33d6ff661bd5f6697` | `e30b05f4356927bb48b72d129428f37c` |
| Owner | `postgres` | preserved |
| ACL | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | preserved |
| Execution | SECURITY DEFINER; `search_path=pg_catalog` | preserved |

`lab-preimage.json` is the read-only native LAB capture, including the complete function definition and metadata. `dependencies.json` is the same-session read-only dependency capture. Its original query duplicated the `private.` prefix in private routine signature strings; the offline generator normalizes only those lookup strings and leaves every captured definition and ACL intact.

The generator verifies that removing the single reviewed binding block from the postimage yields the exact complete native preimage. The original source-only candidate and rollback stay unchanged, including their execution fences. This separately guarded LAB package is the executable artifact.

## Composition

Apply after the current CORE, CONFIG and REFERENCE packages. REFERENCE supplies exactly the reviewed 24 Need fact registry rows; publication neither seeds nor changes any reference row. Four relevant post-CORE routine bodies are pinned from its manifest: taxonomy projection, typed capture validation, signed capture commit and the location review writer. The canonical publisher and all captured unchanged dependencies retain their own exact preimage checks.

The package does **not** compare the final composed LAB with the old global R10 digest constants. Each write transaction snapshots the current source, erasure and schema digests; all other public/private function definitions, owners and ACLs; and the registry/policy rows. It asserts those snapshots remain unchanged after replacing the publisher and after restoration. This preserves newer CORE/CONFIG work. It does not create or refresh an R10 binding or claim GO.

Both forward and rollback require the exact LAB marker, PostgreSQL administrator, an empty quiet LAB, no active Cron or queued network requests, no existing closure/export binding, the reviewed V2 catalog fingerprint, exact Need registry rows and the current executable publication policy. They refuse an unexpected routine body, grant, owner or search path. Rollback is deliberately an empty-LAB qualification rollback, not a data migration for a LAB that has subsequently acquired user activity.

## Files and execution

| File | Purpose |
| --- | --- |
| `build.cjs` | Offline deterministic packaging; no database or network client |
| `preflight.sql` | Read-only exact preconditions after prerequisites |
| `forward.sql` | Full transactional one-function installation and readback |
| `readback.sql` | Read-only exact installed state and preserved current digests |
| `rollback.sql` | Full transactional restoration of the captured native definition |
| `behavioral-probe.sql` | Owned synthetic fixtures; used only inside the generated probe |
| `native-rollback-probe.sql` | Install → real signed flow/negative case/replay → discard fixtures → exact restoration → outer ROLLBACK |
| `manifest.json` | Captured inputs, composition pins and generated artifact hashes |

Generate and run focused local checks from the repository root:

```sh
node scripts/lab/runtime-publication-20261211/build.cjs
node --test scripts/canonical-publish-v2-binding.test.cjs scripts/lab-publication-package.test.cjs
```

If a qualified CORE function changes, regenerate this package against its reviewed manifest and repeat these checks before native qualification. An unknown canonical preimage remains a hard stop; generation never rebases or overwrites it.

The complete native probe already owns its `BEGIN` and final `ROLLBACK`. It requires CORE/CONFIG/REFERENCE to be present in that transaction or already installed. For a combined qualification starting from baseline, compose the prerequisite **transaction bodies** before the publication probe body under one outer transaction, and retain the final ROLLBACK. Do not nest scripts containing COMMIT into a qualification transaction.

Reverse application order for restoration: PUBLICATION → REFERENCE → CONFIG → CORE. The publication rollback requires the unchanged installed canonical postimage and current prerequisites; it restores only the publisher.

## Behavioral proof scope

The native probe creates one synthetic Auth owner through the ordinary bootstrap trigger and two complete owned remote conversations. It uses reviewed registry types and real facts, including `need.people_needed`, an explicit price/basis and a valid no-physical-handoff declaration. No invented address or physical location is inserted.

1. The ordinary canonical draft writer creates the first complete draft without an accepted signed review. A real service decision is recorded against its current publication context. Direct publication must fail with exactly `TASK_REVIEW_BINDING_REQUIRED`, leave the draft unmodified and create no publish command or dispatch schedule.
2. A controlled classification proposal is tied to the second conversation's complete source fingerprint and actual established catalog category. The real prepare RPC constructs its server envelope/digest. A wrong displayed digest must fail; the correct digest is accepted by the real acceptance, draft, taxonomy commit and binding functions. Acceptance replay must be identical.
3. The real evaluator-record RPC stores a controlled ALLOW result with the active reviewed policy rule and exact context provenance. It is explicitly marked synthetic and makes no provider call. The canonical authenticated publisher must succeed, produce exactly one command and create the real trigger-owned dispatch schedule.
4. Repeating that request after publication must return the identical result with `idempotentReplay=true`. Reusing the key with a changed decision sequence must fail with `IDEMPOTENCY_KEY_REUSED`.
5. Fixtures are discarded to a savepoint. The probe rechecks the quiet LAB, exact installed function and preserved state, executes the full captured restoration, verifies exact preimage metadata, and rolls back the outer transaction.

Every native fact/owner/revision/location/digest/binding/policy/dispatch check executes unchanged. Controlled model and evaluator inputs are not a claim of live Gemini behavior. No helper, trigger, RLS policy or session replication setting is weakened. All fixture rows and function changes roll back; PostgreSQL sequence counters can advance on rolled-back inserts.

## Qualification status

Local focused tests: **3/3 passed** on 11 December 2026. The existing regression test checks the direct signed-binding admission. The new package tests check input/artifact freshness and use PGlite's PostgreSQL engine to prove the actual definition MD5s, owner/ACL preservation, rejection of a changed body/ACL, and exact forward/rollback metadata restoration. `git diff --check` passed.

The coordinating agent executed the native behavioral probe `77ad3272e125f3afc84e5f1525dd2e042fa5563c879a704a07d29accff3ae0ab` on LAB after CORE + CONFIG + REFERENCE: **PASS**. The real signed Prepare → Accept → Publish → replay and unsigned rejection all passed, followed by exact restoration and transaction rollback.

The coordinating agent then applied forward `b4e5917ca760a4db5ecd505a375bd995ab4daad77411d35784f710d6209faec2` and confirmed native readback definition MD5 `cc7ee2fe2ba623045fb2e5c93c6f50d5`, with current CORE + CONFIG digests preserved. This is native SQL evidence, not a live external-provider or device proof; no paid provider call was part of the probe.

After the CORE manifest's metadata seal, the publication manifest was regenerated. All five SQL artifacts remained byte-identical, so the observed native probe and installed forward retain the exact qualified hashes. No additional PGlite run was started during the coordinating agent's full-suite execution. The current configuration handoff is recorded in `docs/plan/proofs/lab-runtime-config-blockers-20261211.md`; the central execution record remains the project authority.
