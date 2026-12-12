# Native two-session MVCC foundation proof

Only root executes this controlled LAB probe. It does not install or modify any
business table/function, Auth account, provider, Cron or runtime configuration.
The private isolated schema has no client grants. Its only rows are A/B boolean
facts and transaction witnesses; this is not a full matching qualification.

1. Inspect project identity and absence of `uskoci_m02_concurrency_probe`.
2. Apply `setup.sql` once through the DDL-capable API.
3. Run `session-writer.sql` and `session-publication.sql` on two independent SQL
   calls concurrently. The writer holds an advisory readiness lock for 15 seconds
   after its uncommitted updates. The publisher observes that lock and commits a
   lightweight witness while those changes are still in progress.
4. Await both results, then run `readback.sql`. It independently expects original
   audience A, current audience B, and no currently eligible original member.
   Both late versions received sequence numbers before the publication barrier;
   the saved snapshot, not that sequence alone, excludes them.
5. Apply `cleanup.sql` and save its schema-absence readback. If an earlier call has
   unknown outcome, inspect first; do not create a second overlapping probe.

All five sources guard `fvyqqudqvizjrxaflhex` and the isolated LAB marker. A setup
commit is necessary to share the fixture across the two SQL sessions. Its exact
source and explicit cleanup make that limited test state reproducible.
