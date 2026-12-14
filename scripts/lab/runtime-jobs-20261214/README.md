# Existing worker probes and activation — LAB, 14 December 2026

## Scope

Root executes existing, bounded actions using the actual owner-configured
`uskoci_edge_worker_key`. The value never leaves PostgreSQL except inside the
intended HTTPS `apikey` header to this same LAB. No API key is copied into a file,
chat, command argument, request URL or output.

- Push `{"action":"probe"}` authenticates the actual deployed service caller and
  records the handler's actual `EXPO_PUSH_TRANSPORT_ENABLED` state. It returns before
  claiming deliveries, reading Expo credentials or calling an Expo endpoint.
- Data export `{"action":"tick"}` exercises both existing claim RPCs. Empty request
  and artifact tables make each return `NONE`; no upload or delete is performed.
- Closure `{"action":"maintenance","maxSteps":1}` authenticates the existing handler.
  With the actual runtime flag enabled and the guarded SQL850 work/policy surfaces
  empty, its two paths return an empty closure list and policy-not-ready retention.

These are real authentication/RPC probes, not a provider, file lifecycle, device
delivery or complete release qualification. The probe files do not change Cron,
triggers, policies, bindings, source readiness or Edge environment settings.
The separate `workers-activate.sql` enables only the existing aggregate Cron and
push wake trigger after actual fresh enabled responses satisfy its guards.

## Reviewed source and live definitions

The starting owner source is `69390ddd3e99082c39ba9237ffa86decd90622c9`.
The deployed push handler is v12 with `verify_jwt=false` and all three executable
files exactly equal that source. Export worker v14 retains its previously
verified bundle hash. The three directly reached RPCs have identical complete
object fingerprints in the original native812 and archived clean850 maps.
The SQL pins their actual complete definition/body hashes and original authority
metadata. It does not accept an arbitrary catalog merely because it has 812 or 850
routines, and does not activate either source.

The frozen `runtime-jobs-20261211` package is left unchanged: its full historical
routine snapshot and zero-active-legal-documents premise predate the reviewed
LAB812/R53 changes. The initial push/export probes admit their unchanged contracts.
The closure probe and activation files additionally pin the actual qualified SQL850
contracts. Their source and execution boundaries are documented in
`closure-and-activation.md` and `closure-and-activation-manifest.json`.

## Root execution

1. Verify current deployed push/export source matches the recorded bundles.
2. Inspect `probe.sql` and execute `probe-preflight.sql` for its read-only admission.
   No business test is repeated.
3. Execute the exact reviewed `probe.sql` once through the authorized LAB SQL path.
   Preserve its returned positive `push_request_id` and `export_request_id`.
4. Replace only `__PUSH_REQUEST_ID__` and `__EXPORT_REQUEST_ID__` in
   `probe-readback.sql` with those actual numeric IDs. Reject missing/noninteger IDs.
   Read the two matching results after processing; do not dump the HTTP queue,
   response headers, raw errors or response content.
5. An HTTP200 `READINESS_RECORDED` response plus matching authoritative
   `PROBE_ENABLED` or `PROBE_DISABLED` row proves the actual admitted service
   authentication and enabled state. Only `enabled=true` may support later
   aggregate-worker activation. A disabled result is recorded honestly.
6. An HTTP200 `TICK_COMPLETED` response plus unchanged empty export/file surfaces
   proves both existing export RPC paths completed as no-ops. This is not an
   upload/download/cleanup proof. Source readiness and all privacy gates stay closed.

The root-owned execution window must remain isolated from policy publication or
creating export/closure work until both responses and the empty-surface readback
are collected. The database guards apply at enqueue time; the async network
response is verified separately. A request ID alone is not a successful response.
Do not call the aggregate tick as an authentication probe: it can expire old
tickets and enqueue real work according to its existing branch conditions.

## Actual observations and next stage

Root completed qualified SQL850 installation and its independent full readback.
At the dated observations recorded here, actual request IDs 1/2 returned HTTP 200:
push recorded `enabled=false` / authoritative `PROBE_DISABLED`, and export returned
`TICK_COMPLETED`. The actual closure request ID 3 returned HTTP 200 / `DISABLED`.
The modern key therefore authenticated all three workers; both runtime enable flags
were still disabled. The detailed timestamps and response evidence are in the
closure/activation manifest and the root-owned execution record.

Prepared activation is now supplied as `workers-activation-preflight.sql`,
`workers-activate.sql` and `workers-activation-readback.sql`. The existing single
aggregate Cron is retained. The read-only activation preflight passed the qualified
catalog/state/scope guards and refused the actual disabled request IDs at
`LAB_WORKER_ACTIVATION_REAL_ENABLED_WORKER_RESPONSES_REQUIRED`.

After legitimate runtime configuration, root must obtain three fresh actual enabled
responses and the authoritative push observation, all within 300 seconds. Only then
can the guarded activation enable the existing Cron and trigger. Independent actual
schedule/readback evidence precedes the later configuration/source seal. No historical
pin is rewritten, and no enabled flag or readiness record is fabricated.

See `closure-and-activation.md` for the exact root execution order, scope, and bounded
optional stop in `workers-deactivate.sql`. `transport-scope.json` records the actual
three worker routes; the aggregate has no AI or Gemini generation route.

Official API-key behavior:
[Supabase API keys](https://supabase.com/docs/guides/getting-started/api-keys).
Modern secret keys belong on `apikey`; these service handlers have platform JWT
verification off and enforce their own exact configured-key check.
