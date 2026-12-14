# Confirmed pin: recovery after a later ordinary turn

This is a narrow successor to the existing AI04 pending/result/complete contract.
The observed LAB preimage is captured in `preimage.json`; the two exact function
bodies are retained in `rollback-definitions.sql`. No new table, function
signature, trigger, worker, provider call in the normal flow, or business
authority is introduced.

## Actual LAB application — 2026-12-14

Source3178d67d29cbec0a4e88ba7d15336d2bedb6d6a8 was persisted before the
standard migration calls. Native forward/restore/replay ended in ROLLBACK;
a separate preflight confirmed the exact restored preimage. The final guarded
forward was then applied once and read back with sourceReady/export/eventErasure
still true. Need v35 has32/32runtime files equal to that Git source; Worker was
not redeployed. See `hosted-application.json` for exact hashes, ledger and limits.
The existing clean installer also passed run49336974895 on the same source.
Do not replay the already-applied forward against LAB. The generated manifest
retains its prepared-source description; this execution receipt is the actual
application record. No paid Gemini or physical-device result is claimed.

## Reproduced failure

A confirmed pin had a durable PREPARED result whose final completion had failed.
A later ordinary message changed the authoritative conversation context while
leaving the confirmed pin unchanged. Both the old context reader and completion
rejected the old hash, while the old store also rejected a fresh valid answer
because the obsolete result occupied the same pin key. The pending marker could
therefore permanently block the signed review.

## Existing-owner correction

- The same context reader still rejects a different account, closed conversation,
  unconfirmed location or changed pin revision. A result for the current hash
  still returns PREPARED and completes without provider or budget use.
- When only the saved result's context is obsolete, the reader returns the
  current READY context with `requiresExplicitRetry: true`. Reading keeps the old
  result and all facts unchanged.
- The existing Edge helper requires the existing explicit retry identity before
  reserving a new inference. Reusing an already charged retry cannot dispatch
  again. Earlier reservations are retained. The provider must still finish with
  STOP and pass the existing output validation.
- The same service-only store rechecks the authoritative pin and context under
  the existing account/conversation locks. It can replace an obsolete hash for
  that same account and pin. Competing answers for the same current hash still
  preserve the first durable result.
- Completion is unchanged: its exact current-context and saved-result matching
  remains the authority for the final assistant message and any dependent draft
  fields. A late old answer cannot overwrite later facts. Lost completion is
  recovered through the existing PREPARED read without another provider call.

The existing client retry, storage identity, pending review guard and canonical
readback are reused. No automatic retry is added and no normal message is sent
merely to repair the pin event.

## Qualification and application boundary

`scripts/wi16-confirmed-pin-stale-recovery.test.cjs` executes the original SQL,
reproduces both refusals, replaces only the two candidate bodies, then runs the
real Edge helper against those SQL functions with a simulated provider and
budget transport. It covers a later user message and changed description/price,
read-only recovery, budget denial and replay, strict STOP, current-result
conflict, old revision/account/context refusal, lost completion, one final
assistant message, and preserved newer independent facts. The existing pin event
suite remains applicable and passed after the Edge change.

The fixture controls the authoritative context hash seam; it is not a live
Gemini conversation or a physical-device proof. No paid provider call occurred.

**Do not apply `definitions.sql` alone to a source-bound database.** Both existing
routines participate in the R10 erasure/source fingerprint. The definitions must
be included in the existing atomic source rebind and privacy-successor clean
installer, with exact rollback/replay and native qualification. Root performs
the reviewed LAB application and Edge deployment after Git persistence. This
directory alone does not claim hosted application or production readiness.
