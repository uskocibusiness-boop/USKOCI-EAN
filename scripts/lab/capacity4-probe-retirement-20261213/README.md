# SQL-003: retire the diagnostic transaction probe

Status: **applied on LAB**, ledger `20261213122253`. `forward.sql` pins the exact LAB state observed after SQL-018 and the
SQL-014 producer-trigger retirement on 2026-12-13: zero probe rows, procedure `prosrc`
MD5 `62051bf43e88a090ab14e98ab453f245`, R10 source digest
`3387dab2eddd2cf53675997d3487e25302336fc87aa3d385b0fd4f85a8e78206`,
erasure digest `8fad599ecfd65e5cef506440d1ec2d16376e63e3273ddd710b2baaed9be670eb`,
and schema digest `842c5a508e3ed157a4779d745ce73e9422ce96404edefc75ea6fead3b4f2b46a`.
The table and procedure have no active app caller, Cron entry, or user data.
An aborting LAB transaction measured the post-drop source/erasure/schema
digests as `a7ba755e…`, `20ba2834…`, and `95ade220…`; all three are pinned in
the forward and rollback preflight/postflight. The diagnostic transaction
left no persistent change.

`forward.sql` drops only the empty table and its diagnostic procedure.
`rollback.sql` recreates that same empty LAB preimage; it does not restore
obsolete observations or schedule a probe. Both refuse drift. Dropping the
table changes the dynamic R10 schema/source digest, so a coordinated R10
readback and reseal is required before any release gate can be marked ready.
The erasure program digest changes too; this is why all three R10 readbacks
must be re-evaluated before any release gate can be marked ready.

`fresh-overlay.sql` is mirrored in the existing fresh-install runner after the
SQL-014 overlay, before the final R10 seal. It intentionally does not pin the
hosted LAB digest because the captured baseline predates M02; this ordering is
source lineage, **not a qualified native fresh replay or LAB parity proof**.
Historical migration `20261108230512_r13_hosted_transaction_probe_20261108.sql`
remains as history, while this overlay defines the intended final state.

Targeted PGlite proof: `node --test scripts/lab/capacity4-probe-retirement-20261213/retirement.test.cjs`.
This validates exact preimage removal, rollback, row-drift refusal, and
routine-reference refusal. It is not native Postgres/PostGIS or LAB readback.
