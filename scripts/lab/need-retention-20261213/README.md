# O-10: terminal task retention

**Source candidate only.** This package succeeds the exact 771-routine source qualified in native run `49140327354` at `94ed81c4868635859351848aff3795fa0bfbac73`. The reviewed order is SQL-006 → WI70 multipart export → this package. Actual hosted LAB remains the separate 773-routine baseline until reviewed application and readback. This package does not claim a hosted application or a production release.

The current generated footprint is 34 changed routines, 26 added routines, 797 application routines, and 170 application relations. The only new relation is the private Storage action ledger. Existing retention jobs, the maintenance tick, the account closure Edge worker, policy binding, holds, and source attestation remain the execution framework.

## Authority and business boundary

The later O-09/O-10 owner decisions authorize 30 days for drafts/tasks without an Agreement and associated unrealized interactions. The approved privacy text requires precise location only while its purpose continues. The approved HTML SHA256 is `c015ab2f743db770c37729a7589572554b93df033c05a8428a99c22735fdc996`. Older internal `UNRESOLVED` labels do not revoke these later decisions.

This implementation admits only an actual server-terminal `CANCELLED` or `EXPIRED` task that has never had an Agreement or another recorded agreement/selection activation. It adds no deadline for flexible tasks and no new lifecycle transition.

| Boundary | Executed behavior |
| --- | --- |
| Canonical terminal transition | Server writes the immutable transition time; clients cannot supply or modify it. |
| Historical terminal row without a trustworthy time | The executor records its first actual terminal observation as `OBSERVED_TERMINAL`. It starts a conservative new 30-day clock and processes precise-location purpose end immediately. |
| Purpose end | Removes the exact sensitive task location and proven task-exclusive AI records/copies, including historical JSON snapshots. Free text is never guessed or rewritten heuristically. |
| 30 days after terminal time | Deletes scoped task/reply/question/command/distribution copies and the task where their dependency and hold checks permit it. |
| Independent hold or shared source | Preserves the exact necessary source. Other unprotected copies keep making progress; the job has no lifetime retry cap. |
| One security-labelled AI message | Keeps only that concrete message through the approved 90-day security window. It does not become an indefinite conversation or account hold. |
| Frozen user-requested export | Preserves its original immutable generation and bytes. Its separate seven-day lifecycle is unchanged. |
| Shared profile or worker facts | Leaves them under their existing lifecycle. The task purge does not delete them. |

The user-visible task readback contains the server terminal time, clock source, and actual location/content erasure markers. Retired private AI sources have a specific read error and restrictive authenticated read policies. An erasure marker is set only after the relevant exact column values or rows have actually been cleared. Shared or held residual data is not reported as erased.

## Real Storage integration

Only proven task-owned photos under `profile-media/<accountId>/v5/<assetId>/<sha256>.jpg` enter this action ledger. A row is retained until an admitted external DELETE and positive absence are reconciled. Existing media evidence and hold protections still apply.

The service-only RPCs are `rpc_claim_retention_storage_action_service`, `rpc_dispatch_retention_storage_action_service`, and `rpc_complete_retention_storage_action_service`. Dispatch requires the exact current job, action, attempt, account, policy, source, deadline, and reference scope. Only `admitted=true` permits the Edge DELETE. A lost DELETE response is resolved by reading Storage; the same admitted attempt is never blindly deleted again.

The existing 15-minute lease recovery permits a fresh attempt only when the SQL Storage registry still positively contains the object and all authority checks still pass. The first real dispatch permanently retires that path from new writes or references, including during a retry window. The account media lock coordinates dispatch with reference writers and Storage writes.

The existing account closure worker runs closure and retention independently inside its existing bounded maintenance invocation. No new Cron, environment variable, standalone worker, or business quota is introduced.

### Granica Storage dokaza — 13.12.2026.

Stanje `VERIFIED` potvrđuje postojeći ugovor `STORAGE_OBJECT_ABSENT`: tipizirano odsustvo tačnog objekta preko Storage API-ja i odsustvo njegovog reda u `storage.objects`, uz ponovljene provere istog vlasnika, posla, pokušaja, source-a, politike i hold-a. To je **API_VERIFIED** u opisnom smislu; naziv postojećeg SQL stanja i receipt-a nije promenjen. Receipt ne tvrdi da je DELETE HTTP odgovor primljen niti da su nezavisno izmereni fizičko uklanjanje svih backend bajtova ili provider backup-a. Taj deo ostaje **PROVIDER_MANAGED**.

Nepoznat odgovor prethodnog DELETE zahteva ne znači da je i trenutno API stanje objekta nepoznato. Zaseban važeći GET odgovor i SQL readback mogu potvrditi API odsustvo. Generički 404, odgovor o nedovoljnoj dozvoli, protivrečan odgovor ili još prisutan objekat ne daju tu potvrdu. Postojeći oporavak posle 15 minuta i dalje ponavlja DELETE samo kada je objekat pozitivno prisutan; ne uvodi se drugi pokušaj samo zbog izgubljenog odgovora.

Ova granica odgovara pinovanoj izolovanoj verziji `supabase/storage-api:v1.106.5`. Njen [uploader](https://github.com/supabase/storage/blob/v1.106.5/src/storage/uploader.ts) upisuje backend sadržaj pre završnog metadata commita. Njeno [brisanje objekata](https://github.com/supabase/storage/blob/v1.106.5/src/storage/object.ts) završava metadata transakciju pre fizičkog cleanup-a, a [cleanup vlasnik](https://github.com/supabase/storage/blob/v1.106.5/src/storage/object-cleanup.ts) može koristiti provider red. Zato se API odsustvo ne predstavlja kao nezavisna potvrda provider diska ili backup-a. Za istragu takvog provider problema koriste se postojeći action/attempt zapis i provider evidencija, bez direktnog menjanja Storage metapodataka ili proglašavanja nedokazanog fizičkog ishoda.

[Kratka ponovljena provera](../../../docs/plan/proofs/storage-api-boundary-20261213/verification.json) potvrđuje tri postojeća ciljna scenarija. Početna sumnja da izgubljeni DELETE odgovor uz pozitivno API odsustvo krši stvarni runtime ugovor **nije potvrđena**. SQL, Edge, retry politika i native kvalifikovani izvršni izvor ostaju neizmenjeni; ova dopuna pojašnjava granicu dokaza.

## Reproducible source and admission

Run `python scripts/lab/need-retention-20261213/build.py` from the repository. `preimage.json` pins the exact predecessor definitions, owners, ACLs, routine attributes, qualified source, and reference row. Generation produces:

| File | Purpose |
| --- | --- |
| `schema.sql`, `runtime.sql`, `scope.sql`, `storage.sql` | Reviewed authored DDL and behavior. |
| `definitions.sql` | Exact new and successor bodies, grants, triggers, and restrictive policies. |
| `reference-forward.sql` | The same single reviewed reference mutation included in `forward.sql`. |
| `preflight.sql`, `forward.sql`, `readback.sql` | Exact target, predecessor/successor, ownership, ACL, routine attribute, and full reference checks. |
| `rollback.sql` | Exact source rollback while no task clocks, new retention jobs, or Storage actions have acquired real data. |
| `source-catalog-delta.json`, `manifest.json` | Reviewable source and schema delta with all package hashes. |
| `closure-dataset-catalog.preimage.json`, `closure-dataset-catalog.json` | Complete 15-class clean reference inputs; 126→127 relations changes only the new Storage action relation in `COMMAND_LEDGERS`. |

All four R10 bindings remain null and `retention_ai_source_ready()` remains false. The predicate's four reviewed trigger body pins follow their actual successor definitions, while the original unattested final source seal remains unchanged. No technical fixture or package generator publishes a policy or grants production readiness.

The consolidated clean installer uses `scripts/lab/fresh-install-20261211/build_reference.py` with an externally pinned `retention_manifest`, its SHA256, and `qualification_scope='ISOLATED_NATIVE_REHEARSAL'`. That explicit admission proves the complete old reference bytes and the one allowed successor change. The default current-LAB seed is unchanged. Derived expected metadata is a review input; a later independent native capture must match it before it becomes runtime evidence.

## Verification boundary

`test_reference_successor.py` rejects a wrong source or manifest, a hosted/unspecified scope, substituted predecessor references, path escapes, and self-consistent but unreviewed catalog edits. `runtime.test.cjs` and `fixtures/behavior.sql` exercise real compiled business definitions with the exact 30-day policy. Historical fixture timestamps are isolated technical setup: the real terminal clock definition is restored byte-for-byte before claim and execution.

The PGlite harness is a relational regression environment. It retains actual application DDL, constraints, functions, and triggers, with explicit unavailable PostGIS/managed-service seams. It cannot prove native PostGIS, Storage transport, authenticated HTTP, or hosted deployment. Those remain the native scenario's job, using real Storage uploads/deletes/absence and the connected WI70 export/closure flow.

The ordinary rollback intentionally refuses to discard real retention data. For an empty native installation rehearsal, a savepoint roundtrip restores the physical catalog, including dropped `pg_attribute` slots. Installation temporarily defers mutually dependent function body resolution and restores it before execution; the native rehearsal recreates all installed reviewed bodies with `check_function_bodies=on` and verifies full catalog equality.

## Exact redaction of JSON columns

The general closure patch and its taxonomy patch now compare each complete replacement column with `IS DISTINCT FROM`. JSON containment was insufficient: a result containing the AF-D22 marker plus private keys, or a nonempty plan contained by an empty-object patch, could be wrongly treated as already redacted. Existing immutable identity/state receipts remain; `source_scope` and mutation certificates are cleared and the result must equal the exact redaction marker. Storage action rows still require actual object absence before their separate DELETE. The regression exercises the real closure redaction RPC and preserves the original failing source evidence.
