# Closure probe and qualified SQL850 worker activation

Prepared for the existing LAB `fvyqqudqvizjrxaflhex` on 2026-12-14. Source owner is `69390ddd3e99082c39ba9237ffa86decd90622c9`. The historical `runtime-jobs-20261211` package is unchanged.

## Observed status at preparation

Root independently completed `OPERATIONAL_HOSTED_850_READBACK_PASS`: 850 application routines, 170 application relations, twelve closed policy/source bindings and no source or erasure attestations. The original clean native 850 reference is run `49265610276`, source `28de5f7e014b040c8394ec2122f59aa588273bd2`.

The child executed only the closure read-only preflight. It passed at **11:52:01.904227 UTC**. Root subsequently reported these actual authenticated responses:

| Action | Actual request ID | Root-observed result | Meaning |
|---|---:|---|---|
| Push probe | 1 | HTTP 200, `READINESS_RECORDED`, enabled false; authoritative `PROBE_DISABLED` | Key works; push runtime flag was disabled |
| Export empty tick | 2 | HTTP 200, `TICK_COMPLETED` | Real authentication and both existing empty claim paths completed |
| Closure empty maintenance | 3 | HTTP 200, exact `DISABLED` | Key works; closure runtime flag was disabled |

The closure response was read at **11:52:34.367512 UTC**, SHA256 `53960f5956c75574d14a5d86de9b01fa6dc3c6a8f4adf3357a962a58d6755f04`. Root owns the actual execution record. These observations are dated evidence, not assumed current environment values.

Both runtime flags must be set by the legitimate administrative path before enabled observations can exist:

| Edge runtime variable | Required value |
|---|---|
| `EXPO_PUSH_TRANSPORT_ENABLED` | `true` |
| `USKOCI_ACCOUNT_CLOSURE_WORKER_ENABLED` | `true` |

The existing modern service key remains in Vault. No new key, secret export, readiness insert, source attestation, authentication change or flag simulation is included in these scripts.

## Exact closure probe

`closure-probe.sql` uses one existing handler action, `{"action":"maintenance","maxSteps":1}`. It repeats the same guard as `closure-probe-preflight.sql` before enqueueing. The key is read only inside PostgreSQL into the fixed LAB HTTPS request's `apikey` header. It is never returned, hashed, written to source, inserted into a URL or used as a Bearer token.

Admission pins the actual pg_net API, the two original service RPCs and four early binding functions, including complete routine authority metadata and both body/definition MD5s. It requires inactive aggregate Cron, disabled push wake trigger, empty relevant work and Storage, closed policy bindings, source readiness false, and an empty network queue.

When the flag is true, the closure-list RPC returns `[]`; the retention claim returns `NOT_READY/POLICY_NOT_READY` before any action claim. Therefore the exact healthy empty response is:

```json
{"kind":"MAINTENANCE_CHECKED","checked":0,"verified":0,"pending":0,"closed":0,"blocked":0,"retention":{"checked":0,"verified":0,"pending":0,"blocked":0,"notReady":true}}
```

`closure-probe-readback.sql` accepts only the actual returned request ID. It emits status, timeout/error presence, response timestamp/hash, allowlisted fields and exact enabled/disabled shape booleans. HTTP 200 with a nested `blocked:1` does not pass the enabled maintenance check. It never returns raw response content, headers or transport errors.

The closure list, closure binding, need binding and agreement binding are shared between native 812 and native 850. The retention claim changes in 850, and the upload binding is new. The probe pins the actual850 variants; it does not assert that all closure contracts are identical across the two cohorts. All five live closure v14 bundle files matched owner 693 byte for byte.

## Existing worker scope

`transport-scope.json` contains the exact live SQL850 aggregate definition read at **11:58:17.394555 UTC**. Its definition MD5 is `701c47e994ebae7d7dd6390c15d54369`; its body MD5 is `0780a64a254d680ec1ecdfa1d4f5ed21`.

The existing minute Cron calls exactly:

| Worker | Fixed body | Admission |
|---|---|---|
| `uskoci-push-transport` | `{"action":"tick"}` | Pending push deliveries or attempts |
| `uskoci-data-export-worker` | `{"action":"tick"}` | Bound pending export or due artifact cleanup |
| `uskoci-account-closure-worker` | `{"action":"maintenance","maxSteps":8}` | Bound executing closure or source-ready need/agreement/upload retention Storage work |

There is no AI or Gemini generation route in this aggregate. Its additional SQL operation expires push receipts older than 24 hours. Activation requires zero due pushes and zero pending push attempts, so that operation also has no admitted row during the activation window. The other three already installed Cron jobs are unchanged.

## Root execution order

1. Complete the actual runtime flag setup through the administrative path.
2. Keep the isolated empty-work/closed-policy window open. Run the existing `probe.sql` for push and export; read the two actual responses with `probe-readback.sql`.
3. Once that queue is empty, run `closure-probe.sql` and read its actual response using `closure-probe-readback.sql`.
4. Substitute the three real, distinct, positive request IDs into `workers-activation-preflight.sql` and `workers-activate.sql`. Every response and authoritative push observation must still be within 300 seconds. Repeat only the bounded real probes if evidence expires.
5. Execute the read-only activation preflight, then root reviews and executes the same guarded activation source.
6. Execute `workers-activation-readback.sql` independently after commit. Observe an actual successful aggregate Cron run after activation; an active schedule alone does not prove a run occurred.
7. Supply the actual post-trigger source/erasure digests and safe HTTP evidence to the separate hosted configuration/source activation capture. Seal against the final trigger-enabled catalog.

## Activation gates and mutation scope

The prepared activation repeats the exact LAB identity check, actual SQL850 transport/routine pins, four qualified source/schema/erasure/export-projection digests, the actual physical catalog fingerprint, 850/170 counts, all four existing Cron rows, exact trigger definition, key shape/base checks, twelve closed bindings, empty work, zero due pushes and zero pending push attempts.

The physical fingerprint uses explicitly qualified relation names and matching sort order. That reproduces the original hosted readback's `search_path=pg_catalog` catalog representation while allowing the routine pin query's `pg_catalog,public` representation. It does not treat a search-path formatting difference as a catalog change.

All three actual HTTP results must be 200 with no timeout/error and exact expected JSON. Push must return enabled true and the authoritative `private.push_runtime_readiness` row must carry sender `PRE_V3_PUSH_READINESS_V1` with recent `PROBE_ENABLED`, or a healthy recent `TICK_OK`. Closure must be the exact healthy empty maintenance response above. Export must be exactly `{"kind":"TICK_COMPLETED"}`.

The only durable mutations are:

```sql
ALTER TABLE public.notification_deliveries ENABLE TRIGGER trg_wake_push_on_delivery;
SELECT cron.alter_job(job_id => 4, active => true);
```

No job is created. The established advisory coordination key is retained. The application table is locked for the trigger transition; the managed `cron.job` table is never explicitly locked. Cron changes use its supported API. The postcondition requires source and erasure digests to change, schema/projection/physical identity to remain unchanged, and all policy/source/work gates to remain unchanged.

A read-only activation admission using the real disabled request IDs 1/2/3 passed the catalog/state/scope gates and correctly refused at `LAB_WORKER_ACTIVATION_REAL_ENABLED_WORKER_RESPONSES_REQUIRED`. This is evidence of refusal, not an activation result. No new testing framework or synthetic worker observation was introduced.

`workers-deactivate.sql` is a bounded optional stop of the same existing Cron and trigger. It stops future schedule/wake admissions; it does not cancel already queued HTTP or reverse completed work. Trigger changes alter the source and erasure digests, so later configuration/source reactivation needs fresh real catalog evidence.

## Evidence boundaries

These files are prepared source and read-only admission evidence. Root owns probe execution, enabled runtime observation, Cron/trigger execution and independent readback, central-plan status and Git commits. The scripts do not establish that retention deletion or account closure has executed on real work. Current empty no-op observations establish authentication, runtime flag state and reachable bounded maintenance contracts.

