# WI-21/39 — existing private account activity channel

The interrupted client patch reuses `subscribeInboxSignal` for open candidate
and task-workspace screens. It shares the existing `inbox:<account>` channel
with the bell/list and the existing incoming-event coalescer. A hint only
refreshes the canonical task/candidate reader; it never selects, acknowledges,
or writes an application. Blur, background, account and session fences remain.

## Observed missing LAB contract, 14 December 2026

On `fvyqqudqvizjrxaflhex`, the existing `pre_v3_application_event` and
`user_activity_events_inbox_signal_v1` triggers are enabled. `emit_event` writes
the durable event before applying IN_APP/PUSH preferences, so the empty
`changed` Broadcast does not require push permission or delivery.

Read-only inspection found RLS enabled on `realtime.messages`, authenticated
SELECT available, but **no Realtime policies**. The old WI-39 policy was also
absent from the generated application installer (which excludes the managed
Realtime schema). Client tests cannot establish that such a channel joins.

`forward.sql` restores exactly the existing WI-39 `inbox_signal_read_v1`
contract from `scripts/sql/wi39_inbox_signal_20261206.sql`. It grants the
authenticated account access only to its own private Broadcast topic. The
payload remains empty apart from Realtime's event ID. It changes no producer,
table, function, notification preference, or business authority. A different
policy fails preflight; replay of the same policy is idempotent.

`rollback.sql` removes only this exact policy, returning the observed missing
policy preimage. It does not remove the existing event trigger or function.

The final installer must execute the forward policy after the application SQL
and before Realtime qualification, and verify it separately from the generated
public/private application catalog. R10 source/erasure/schema digests do not
include policies on `realtime.messages`; pre/post seal equality must still be
checked during hosted application. No copied hosted OIDs or credentials.

## Evidence boundaries

`scripts/wi39-inbox-realtime-policy.test.cjs` executes the policy with PGlite
and managed-service stubs: own account allowed; other account, anonymous role,
other topic and non-Broadcast denied; rollback/replay and drift rejection.
This is SQL/RLS behavior, not a hosted socket or physical-device result.

The mounted candidate/task-workspace tests exercise the real changed client
modules with simulated Realtime, including push-independent arrivals,
canonical rereads and retired account/background callbacks. Hosted policy
application, private-channel join/delivery and Android remain separate proofs.

## Executed LAB qualification

`hosted-application.json` records the reviewed policy application and exact
readback after source checkpoint `3178d67d29cbec0a4e88ba7d15336d2bedb6d6a8`.
The existing producer definitions and all three R10 fingerprints stayed equal.

`hosted-socket-proof.json` records actual GoTrue sign-in and private WebSocket
authorization: both synthetic owners joined their own topic; both cross-account
joins and the anonymous join were refused. Two empty server hints reached only
their respective authorized socket. Both fixture accounts then completed the
existing Cron/worker closure without manual advancement: CLOSED, 99/99 relational
steps VERIFIED per account, zero sessions, erased Auth payloads and password
sign-in denied. Managed Auth tombstone rows remain; zero Auth rows is not claimed.

The standalone probe's initial token callback was not awaited before joining;
those refused attempts are retained in the proof. Waiting for `setAuth` fixed
the probe. No application or policy change was needed for that correction.

The [official Realtime authorization contract](https://supabase.com/docs/guides/realtime/authorization)
evaluates topic access when joining, with `realtime.topic()` naming the requested
channel. This is channel authorization, not a business-data reader. Physical
APK delivery and an actual application command through phone UI remain separate
device qualification; the mounted canonical-reader evidence is unchanged.
