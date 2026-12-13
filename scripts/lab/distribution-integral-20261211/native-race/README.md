# M02 native concurrency and signed publication qualification

This runner uses the owned, transient PostgreSQL 17/PostGIS stack after the fresh
installer has passed application-object parity and local HTTP qualification. It
checks the reviewed source SQL hash and records an aggregate digest of installed
application routines before and after the scenarios. It does not install older
M02 routines or replace the installed runtime.

The two concurrent pairs run in separate `psql` processes:

1. Two synthetic workers change their confirmed capabilities while publication
   captures the original snapshot. The original recipient remains in the
   audience; the newly eligible worker remains outside it.
2. Publication holds the actual GC exclusion lock while a second session calls
   the installed history GC. GC must report `BUSY`, then `PENDING_AUDIENCE` after
   publication commits. A separate readback proves all history revisions that
   existed before the pair still have exactly the same values afterward. The
   readback captures the exact revision identity set and hashes complete rows in
   revision order. A new revision, including a late commit with an earlier
   sequence value, does not count as drift. Public proof contains only the
   barrier, counts and SHA-256 values; historical payloads are never logged.

The initial three-account benchmark seed is explicitly synthetic and adds
history only for those accounts through the installed key/projection functions.
Both race edits run with the installed source triggers enabled.

After the races, an independent deterministic REMOTE worker is created through
native Auth bootstrap and the real signed V2 Prepare/Save/activation path. The
conversation candidate and catalog model hint follow the existing owned-data
fixture pattern in `account-integral-20261211/behavioral-probe.sql`. Save replay,
the canonical V2 binding and receipt history are checked. No profile is directly
activated and no paid model call is made.

The pinned signed Need fixture then publishes a REMOTE task for the same
`Tehničko crtanje` service. Before dispatch, the installed as-of matcher must
recognize that specific worker as an original recipient. Dispatch must create
exactly one member, linked READY delivery and `OPPORTUNITY_AVAILABLE` event for
that worker. The second dispatch call must preserve their identities and all
recipient counts. Empty-audience success cannot satisfy these checks. Other
eligible fixture accounts, if any, remain subject to the global duplicate and
delivery/event consistency assertions.

The workflow destroys the whole stack after qualification. This runner never
targets hosted LAB or DEV. Its proof is native SQL behavior with controlled
synthetic model content; provider HTTP, device push and visual qualification are
separate checks. A successful source/parser check is not a native runtime PASS.
