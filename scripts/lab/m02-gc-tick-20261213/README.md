# M02 bounded GC through existing marketplace maintenance

LAB-only migration `m02_gc_marketplace_tick_20261213` (`20261212234203`).

`forward.sql` changes only `private.marketplace_tick(integer,timestamptz)`: after its existing maintenance work, it calls the already installed `private.dispatch_match_fact_gc_v1` with the tick's batch size, capped at the GC's existing 500-row maximum. The existing `uskoci_marketplace_tick` Cron job remains the caller. The GC's pending-publication, retention-hold, latest-revision and lock rules are unchanged. Its result is included in the tick JSON as `matchFactGc`.

`rollback.sql` restores the exact preimage function body and checks the expected active body first. Roll back only after checking the current LAB state; never replay the historical M02 install. This package does not alter R10 source/erasure/schema digests or their legal bindings.

The currently checked-in fresh installer snapshot predates durable M02. Compose M02 first, then this overlay; do not attach this SQL to the old snapshot alone, because the GC function is absent there.
