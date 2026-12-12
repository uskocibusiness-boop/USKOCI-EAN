# Pending Auth admission and existing closure paths

This is an incremental change over the Auth cohort already installed on the
isolated LAB `fvyqqudqvizjrxaflhex`. It does not reinstall that cohort or alter
provider configuration, legal acceptance, retention policy or any DEV object.

## Reproduced issue and change

A real Google Auth identity is deliberately provisional until its own adult
declaration is admitted. The captured Storage helper and PostgREST guard checked
closure/session state but not existence of the admitted application account.
The local test executes those exact captured definitions and reproduces both a
passing application request and an allowed ordinary Storage insert while the
application account is absent.

The three-function change makes Storage RLS require an application account and
makes the existing API hook reject provisional identities. The exact own Google
admission route remains reachable with a live session. The existing final
closure-status route remains reachable after sessions/account data are erased;
its own execution-capability check remains authoritative. Existing Support and
closure-start rules, ordinary admitted accounts and service access are retained.
The Google admission RPC takes the existing shared account-closure lock before
locking the Auth row, using the same lock order as the closure owner.

## Evidence and execution

`node --test scripts/lab-auth-admission.test.cjs` executes five tests, including
the entire guarded rollback/replay script, RLS refusal, banned/deleted/anonymous
and unconfirmed identities, replay, exact route exceptions and metadata drift.
The first local run passed 5/5. Local platform tables and retention bindings are
bounded fixtures; this is not a hosted Auth/Storage HTTP or concurrency claim.
All PGlite instances are closed after each test.

`lab-preimage.json` contains exact live source/owner/ACL/security/search-path
metadata for all eight involved routines. `build.py` creates preflight, forward,
exact rollback, readback and native rollback/replay scripts. Both preflight and
postflight check unchanged metadata as well as the three changed bodies. The
pre-request registration and enabled actual Auth trigger are also required.

The root coordinator runs the read-only preflight, the complete native rehearsal,
then one forward and readback, after checking the current LAB/source head. The
rehearsal leaves no Auth identities, sessions, application rows, Storage objects
or HTTP requests. Its rollback restores the three exact captured definitions,
checks them and replays the delta before the outer rollback. The operational
scripts require the exact LAB marker and empty, unactivated target. Actual remote
results are recorded separately when performed; source readiness alone is not
an installed status.

The historical `auth-integral-20261211` package and its successful native evidence
remain unchanged. Later clean-base qualification must include this increment
once it is accepted; a snapshot captured before it cannot prove this new state.
