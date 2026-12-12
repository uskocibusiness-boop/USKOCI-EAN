# Hosted LAB M02 positive audience and in-app probe

Run `node scripts/lab/distribution-integral-20261211/durable-install/synthetic-positive/build.cjs`
to regenerate `probe.sql` from the pinned M02 measurement fixture. The builder
reduces that fixture to one requester and one eligible worker. It does not
connect to LAB.

`probe.sql` is one transaction on the exact LAB project. It uses the existing
fixture's temporary replication setting only for synthetic seed rows, restores
normal triggers, backfills M02 facts, captures the publication, enqueues and
drains its audience, verifies the opportunity, activity event and created
in-app delivery, and ends with `ROLLBACK`. It refuses a nonempty LAB or an
active R10 binding. The worker has default push-off preferences; the probe
asserts no created push delivery and no queued HTTP request.

The hosted run on 2026-12-12 returned
`M02_LAB_AUDIENCE_IN_APP_ROLLBACK_PASS`. A separate read-only postflight
confirmed all synthetic account, task, fact, publication, opportunity, event,
delivery and network queue counts returned to zero while M02 stayed installed.
See `proof-20261212.json`. This proves a positive database/in-app path for the
synthetic seed. It does not prove signed canonical publication, actual device
receipt, or physical push delivery.
