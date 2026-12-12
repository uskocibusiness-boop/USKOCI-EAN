# Signed canonical publication to M02 in-app rollback probe

Run `node scripts/lab/distribution-integral-20261211/durable-install/signed-positive/build.cjs`
to regenerate `probe.sql`. The builder pins the existing canonical runtime
publication behavioral fixture and M02 measurement fixture by SHA256. It
selects one REMOTE Worker for the real `Tehničko crtanje` category and records
an explicit no-handoff review fact. The builder has no database connection.

Confirm the target is exactly isolated LAB `fvyqqudqvizjrxaflhex` before
submitting `probe.sql` as **one SQL call**. It repeats the exact project and
empty-LAB guards inside the transaction. Worker source rows alone use the
measurement fixture's temporary replication setting; normal triggers resume
before M02 backfill and the unchanged canonical Prepare → Accept → Publish
fixture. The classification hint and service ALLOW decision are controlled
synthetic inputs, so no Gemini or evaluator provider is called.

The signed publication must create a M02 publication. The unchanged V2 matcher
must accept the Worker. The probe then drains one dispatch wave and verifies
one audience member, opportunity, activity event, and in-app delivery. A
second drain must add zero deliveries. It asserts zero created push deliveries
and zero queued HTTP requests, then always ends with `ROLLBACK`. Any failed
assertion aborts the transaction. Run `postflight.sql` in a separate read-only
call and require zero synthetic rows.

Hosted LAB on 2026-12-12 returned `SIGNED_M02_LAB_ROLLBACK_PASS`; the separate
postflight returned zero for every synthetic row count. Exact results and
source hashes are in `proof-20261212.json`. This qualifies the database
publication, audience, deduplication, and in-app queue path only. It does not
claim external AI evaluation, physical push, or device receipt.
