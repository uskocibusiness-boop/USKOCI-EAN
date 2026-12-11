# LAB runtime jobs — 11 December 2026

The database phase is installed on LAB `fvyqqudqvizjrxaflhex`. Root's native readback at **19:06:00 UTC / 20:06:00 Europe/Belgrade** confirmed the three intended database jobs active. The periodic Edge worker and retired taxonomy job remain inactive. Instant push wake is explicitly disabled until actual LAB worker credentials and a fresh enabled transport observation exist.

This is an operational split with a prepared activation path. It is not a claim that push, data export, account erasure, APK installation or device delivery has been qualified.

## Exact schedule inventory and decision

| Job | Schedule | Reviewed keyless command | Database phase | Worker phase |
| --- | --- | --- | --- | --- |
| `uskoci_marketplace_tick` | Every minute | `select private.marketplace_tick(25);` | Active | Active |
| `uskoci_dispatch_drain` | Every 10 seconds | `call private.dispatch_drain_v1()` | Active | Active |
| `uskoci_cron_log_cleanup` | `23 3 * * *` in scheduler GMT | Delete Cron run logs older than 7 days | Active | Active |
| `uskoci_edge_workers` | Every minute | `select private.edge_worker_tick_v5()` | Inactive | Active only after actual configuration/probe |
| `uskoci_taxonomy_postsave_tick_prod` | Every minute | Historical HTTP command; command hash pinned | Inactive | Inactive |

The last job targets the retired taxonomy post-save handler. It is not part of current synchronous V2 Save/Accept. `uskoci_ai_budget_reconcile_dev` is not copied: this package has no budget/reset authority. `cf-inject-qz3qzv` is not used.

The capture contains job IDs, names, schedules, owners, database/node metadata and command MD5s. Only the four proved keyless command bodies and the unrelated excluded budget function name were exported. The historical nontrivial taxonomy command is redacted in the capture and checked by hash. Vault values and inline credentials were never exported. Only the two relevant Vault names are retained.

The source DEV project was read-only. Its latest 100 recorded runs of marketplace, drain and Edge ticks all reported `succeeded`; the log cleanup had one successful run. Those source observations establish that these are current jobs, not proof of LAB execution. The separate native LAB readback establishes installed schedule state. Subsequent LAB run results are recorded by root rather than inferred from an `active` flag.

## Why the dispatch job matters

The current `marketplace_tick` no longer dispatches opportunities. It returns `dispatch.status=OWN_JOB` and performs task/delivery expiry, remaining-search closure, agreement auto-completion, export temporary-data expiry, policy-gated retention maintenance and abandoned AI turn sweeping. Enabling only the two historical LAB jobs would therefore leave dispatch unprocessed.

The existing drain procedure uses a session advisory lock so only one drain works at a time. It repeatedly calls `dispatch_tick(25, clock_timestamp())`, commits each technical chunk, and stops when no work remains or its 50-second elapsed budget has been reached. It must be invoked as the exact top-level `CALL` stored in Cron; wrapping that call in an outer transaction would prohibit its internal `COMMIT`.

Each dispatch tick also takes a transaction advisory lock. It claims at most 25 available Needs, locking Need before queue with `SKIP LOCKED`, and applies two-minute queue leases. The configured time budget is 40 seconds. Unstarted claimed work is released once the budget has elapsed. A pending taxonomy binding retries with increasing pauses up to six hours; a caught processing error schedules a ten-minute retry.

The existing `workerNotifyPerTransaction=1000` is a technical transaction limit, not a limit on the audience. Full chunks are due immediately again, and the drain continues in another transaction. Already delivered recipients are deduplicated. A completed publication revision is not re-notified merely because a worker later changes profile. The existing matching configuration, recipient selection, expiry rules and all SQL bodies remain unchanged.

## Two activation phases

### 1. Database processing, with outbound wake stopped

Run `database-preflight.sql`, review/run `database-native-rehearsal.sql`, then apply `database-forward.sql` and read `database-readback.sql`. This has already been done by root on the frozen bytes recorded in `qualification.json`.

The database phase changes the single `trg_wake_push_on_delivery` trigger from `O` to `D`, enables the existing marketplace job, and restores the current dispatch and log-cleanup schedules using supported Cron APIs. The Edge and retired taxonomy jobs remain inactive. The activation requires the worker Vault key to be absent and all export/closure gates and work surfaces to remain in the captured closed state.

Disabling the trigger is necessary for a real separation: otherwise inserting a new push delivery can call `private.wake_push_worker()` directly, even while the periodic Edge job is inactive. A later key insertion would then silently change the network behavior of the database phase.

The native rehearsal is byte-identical to the forward script except its final `COMMIT` becomes `ROLLBACK`. Scheduled rows and trigger state are never committed, so that rehearsal cannot start the new schedules. PostgreSQL sequence values may advance while a schedule allocation is rolled back; new job IDs are therefore treated as allocated identities, not hardcoded expected numbers.

### 2. Actual configured push transport

Root must first establish these concrete dependencies:

1. The source-reviewed `uskoci-push-transport` handler is deployed to LAB with platform `verify_jwt=false`; its service-request handler authenticates possession of a configured service key. `EXPO_PUSH_TRANSPORT_ENABLED` must actually be `true`. Modern Supabase secret keys are sent only on `apikey`, never as a user Bearer JWT.
2. The existing Vault base is exactly `https://fvyqqudqvizjrxaflhex.supabase.co`. Vault has exactly one `uskoci_edge_worker_key` containing a real service key accepted by the handler. The package only checks its server-key shape in SQL and never returns it; shape is not an authentication proof.
3. Run the explicit `push-probe.sql` through root's authorized application path. This uses the real Vault key against only the LAB push handler, returns a request ID, and asks for the existing `probe` action. That action records actual enabled/disabled state but claims no delivery and calls no Expo endpoint. Root must verify the matching HTTP response is successful with `kind=READINESS_RECORDED` and `enabled=true`.
4. `workers-preflight.sql` requires a real LAB `PROBE_ENABLED` or matching successful `TICK_OK` observation for `PRE_V3_PUSH_READINESS_V1` less than 300 seconds old. No file inserts or copies a readiness row. A DEV observation, disabled probe, absent observation or stale observation cannot pass.
5. Apply `workers-forward.sql` and read `workers-readback.sql`. This restores trigger `O` and enables the existing Edge worker job. Root then observes real ticks, leases and provider responses, and later a device test. An enabled probe proves admitted service configuration, not successful provider or device delivery.

At the installed database-phase readback, the worker key and push observation were both absent. This is a specific unresolved dependency; the worker activation is prepared and refuses to pretend it is satisfied.

The actual push implementation has four send lanes and one receipt lane, backed by a database limit of six leases across isolates. A tick admits up to 100 sends and 100 receipt checks, receipt batches up to six, a 30-second claim window and a 50-second invocation deadline. Per-isolate `running` is not a global lock. Instant wake coalesces to once per database transaction, so separate committed chunks and periodic ticks can still overlap; database leases and the existing ledger protect that overlap. Expo ticket acceptance and provider receipt acceptance do not prove device delivery.

## Export and closure remain separately gated

The established `edge_worker_tick_v5` is one aggregate schedule. It considers push, export and closure independently according to their existing actual SQL gates and pending work. This package does not introduce a second queue or replace that logic.

| Branch | Actual prerequisite | Current state / package behavior |
| --- | --- | --- |
| Push | Real service key, enabled handler and pending push work/receipts | Worker phase needs the fresh actual enabled observation before the schedule and instant wake are enabled. |
| Data export | A current `data_export_policy_binding()` for requests, or existing due artifact cleanup | Binding is absent and artifact/request work surfaces are empty. The activation guard checks this, so enabling push cannot also start an old export backlog. Future export requires real privacy/retention/projection qualification and configured worker/storage. |
| Account closure | A current `closure_erasure_binding_v5()` and an `EXECUTING` owned closure | Binding and executions are absent. Future closure additionally requires the real `USKOCI_ACCOUNT_CLOSURE_WORKER_ENABLED` setting, current erasure/source qualification and the existing reviewed owner command. |

`export-closure-readiness.sql` reports these actual dependencies without creating a policy, retention set, source binding or success certificate. Retention maintenance also keeps its existing policy/source gate. No non-null binding, legal publication, R10 GO, provider configuration, or deletion permission is invented here. If these project-specific prerequisites are later established, the already existing aggregate job's branch conditions become the authority; the responsible change must qualify the actual handler configuration before publishing its enabling policy/binding.

## Rollback and boundaries

`workers-rollback.sql` disables both the periodic Edge schedule and the instant push trigger, returning to the database phase. It does not delete the service key or rewrite delivery states. Already queued HTTP requests or already committed business work are not reversed. The narrowly bounded rollback refuses drift in the protected job/routine/config surface or a later change in export/closure scope.

`database-rollback.sql` disables marketplace, removes only the two restored schedules, and restores the original trigger `O`. It requires the worker key to be absent before that original state is restored; otherwise it refuses to accidentally resume instant HTTP calls. Apply workers rollback first if the worker phase has been activated. Root owns secure key removal if full return to the original isolated state is intended.

All mutations use `cron.schedule`, `cron.alter_job` and `cron.unschedule`. A narrowly named transaction advisory lock coordinates this package with itself, and exact pre/post snapshots reject observed drift. This does not claim exclusive control over an unrelated administrator who ignores that advisory lock. The existing application notification table is locked while its trigger state changes. No grant, owner change or direct write to managed `cron.job` is used.

The first native rehearsal discovered that hosted `postgres` cannot directly `LOCK TABLE cron.job` (SQLSTATE 42501). That transaction rolled back without changing jobs or the trigger. The package was corrected to use only the supported Cron APIs and its advisory lock; the managed-role rehearsal and actual application then passed. No privilege escalation or workaround granting table rights was attempted.

## R10 evidence

The enabled trigger state belongs to `closure_erasure_program_digest_v5().triggerState`. Moving `O` to `D` changes **erasure and source digests**, while the schema digest remains identical. The package checks exactly that transition and unchanged legal/retention/erasure-binding counts. Returning to `O` restores that original trigger surface; it never writes a matching source binding merely to silence the guard.

Root's installed database-phase readback reported:

- Source: `9e80386e139f9c865d110e7e342b6657fa4450fe3386d23a872fb722b7ad3233`
- Erasure: `2f4e2870654f3f934dea6243b3ca17ffcb4fb70441f6e561b3c6c4b2676b5f38`
- Schema, unchanged: `06750b804278390cf22ec9c7bf827a2bb607f486912db5d88b3178779c203968`

Those are observed fingerprints of the installed state, not an erasure-readiness claim.

## Validation

`node scripts/lab/runtime-jobs-20261211/build.cjs` regenerates offline. `node --test scripts/lab/runtime-jobs-20261211/test.cjs` passed seven tests. All eleven generated SQL files parsed with pglast. The local tests execute the exact generated transitions and negative guards in a disposable PostgreSQL fixture with explicit Cron API stubs, synthetic extension metadata, synthetic readiness observations and scoped digest sentinels. They qualify control-plane behavior, not a real scheduler, network service, user notification or full R10 erasure program.

Native LAB read-only preflight passed at 19:01:31 UTC. After the managed-Cron correction, root's native rehearsal, actual database forward and readback passed. A bounded read-only observation by root at **19:08:12.603396 UTC** found, for runs since 19:06 UTC, **13 successful dispatch-drain runs, zero failures**, and **3 successful marketplace runs, zero failures**. The latest starts were 19:08:06.783950 UTC and 19:08:00.168581 UTC respectively. The cleanup job was not yet due at 03:23 GMT and had zero runs. Auth users, Storage objects and the HTTP queue were still zero. This proves scheduler execution in that quiet LAB window; it does not prove nonempty-queue throughput or provider/device delivery.

No remote mutation or outbound probe was executed by the package author; root performed the authorized native application. The ordinary npm test glob includes thin separate wrappers for this seven-test suite and the seven-test runtime-reference suite, so they run as separate processes from the existing runtime CONFIG suite.
