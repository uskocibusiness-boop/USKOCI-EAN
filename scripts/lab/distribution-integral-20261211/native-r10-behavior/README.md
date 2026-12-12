# M02 native R10 behavior fixture

Run `run.py --workdir <owned-fresh-install-workdir> --cli <pinned-supabase-cli> --source-sha <exact-CI-SHA>` **after** `native-race/run.py` in the same owned disposable PG17/PostGIS CI stack. It requires the synthetic benchmark accounts and pending M02 publication that the race fixture leaves behind. It will refuse hosted LAB, another PostgreSQL runtime, or a mismatched CI SHA. Earlier fresh-install probes may already have activated R10 policies; the runner pins their binding digests and proves they are unchanged after rollback.

The runner applies the generated `r10-forward.sql` and executes `fixture.sql` in one transaction, then rolls back. It tests actual `data_export_snapshot` output for requester/worker ownership and peer exclusion; closure scope/patch behavior for an original visible fact, an unrelated settled publication during a pending task, and active/released holds; and source function plus row-count rollback. Its proof is written to `m02-native-r10-behavior.json` in the owned CI proof directory.

This is **not yet a native PASS** until the CI runner executes it. It does not execute the full closure action worker or activate an R10 binding; those remain separate gates before durable M02 LAB installation.
