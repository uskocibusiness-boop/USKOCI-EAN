# Disposable local Auth / Storage / Edge qualification

`local-http-media.cjs` runs against the isolated native Supabase runtime created
by `scripts/lab/fresh-install-20261211/run.py`. It is a continuation of the
bounded LAB SQL proof in this directory. It cannot target LAB, DEV or another
hosted endpoint. The runner must install and independently compare the complete
current application schema, restore the current nonpersonal reference rows,
create the three private Storage buckets through the real API, serve the exact
checked-out Edge source, and enable the existing closure worker locally first.
The runner disposes the entire isolated runtime even if qualification fails.

## Invocation

Use Node with built-in fetch and a PostgreSQL `psql` client. No `bcryptjs`, `pg`,
Docker, hosted Management API token or hosted service key is required.

```sh
node scripts/lab/final-runtime-20261211/lifecycle/local-http-media.cjs
```

The environment contains paths only:

- `USKOCI_LOCAL_RUNTIME_FILE`: absolute path to a mode-0600 JSON file outside
  the checkout and proof/artifact directories. Schema version is
  `USKOCI_ISOLATED_LOCAL_RUNTIME_V1`; fields are `schemaVersion`, `apiUrl`,
  `databaseUrl`, `anonKey`, `serviceRoleKey`, `stackId` and `sourceSha`.
- `USKOCI_LOCAL_PROOF_DIR`: absolute path outside the checkout for sanitized
  observations. Credentials and token-bearing runtime files are never copied
  here.
- Optional `USKOCI_LOCAL_PSQL`: the runner's PostgreSQL client executable.

Both API and database addresses must literally use `127.0.0.1`, `localhost` or
`::1`. Normalized numeric IP aliases, user-bearing API URLs, remote addresses,
queries and redirects are refused. The database is `postgres`, the database
role is `postgres`, and the source SHA must equal the current Git checkout.
SQL is sent on stdin; the DSN/password is never a command argument or log entry.

## Executed scope

The driver creates five confirmed synthetic users through real GoTrue admin
HTTP, then signs each in with a randomly generated password. It also tests a
missing adult declaration, actual sign-out, rejection of the still-unexpired
old JWT by the PostgREST session guard, and a fresh sign-in. No Auth user,
identity, session, JWT or password hash is manufactured with SQL. Email delivery
and external Google OAuth are not exercised by confirmed admin fixtures.

The business seed uses the existing bound selection/activation fixture with
actual Auth-created account IDs, matching activation units, and known-empty
scope text. Group PHOTO/VOICE go through the actual media Edge and Storage:
response-discard reconciliation, idempotent message attachment, owner/peer
binary readback, outsider and message/asset mismatch refusal, direct Storage
and signed-URL refusal, later membership and former-member history. The
synthetic Android mdta M4A also completes the private agreement voice path.
This synthetic file does not prove Samsung/HONOR capture or playback.

The actual pin review and prepared-result RPCs create owned sidecars using an
explicit synthetic result, without Gemini or geocoder calls. The actual export
worker writes and reads a real private artifact; download verifies bytes,
ownership and projection boundaries, then revocation prevents redelivery.
The existing native retention fixture exercises observed abandonment,
hold/stale-attempt/policy-race controls and replay with an explicit one-second
test period. That period is not a replacement for the owner's legal policy.

The complete existing readiness predicate and its equality check are retained.
Only the historical expected digest is supplied with the exact current digest
inside this disposable test runtime, using the same source-pinned fixture and
mismatch control as the native probe. The test policy and matching technical
input persist across local HTTP transactions; neither is an approval or a
hosted certificate. No redaction certificate or VERIFIED action is fabricated.

For cleanup, real user RPCs prepare/review/start closure. The actual closure
Edge performs Storage API deletion and independent absence readback, real
relational steps, real Auth soft deletion and independent Auth readback. Every
account must reach its authoritative CLOSED receipt. Final native readback must
find no Storage objects, active Auth users, sessions, group/private voice rows,
personal pin/message content or redaction-certificate residue. Five legitimate
soft-deleted Auth subjects and pseudonymous audit remain by the existing
contract. The proof never labels these retained subjects as absent Auth rows.

## Evidence and current qualification boundary

The sanitized result is `local-http-lifecycle.json`, schema
`USKOCI_LOCAL_HTTP_LIFECYCLE_PROOF_V1`. Success requires exit code 0 and status
`ISOLATED_LOCAL_AUTH_STORAGE_MEDIA_EXPORT_CLOSURE_PASS` for the exact checkout.
Any failed phase records a finite code without request bodies, keys, passwords,
JWTs or DSNs. No success is inferred from building this driver or passing its
unit tests.

Source validation here is **4/4 local runtime-boundary tests** in
`local-runtime-driver-tests.tap`, JavaScript parsing, and pglast parsing of its
generated preflight, explicit input and business SQL. Real local service
execution is a separate CI result. Hosted R10 activation, physical phones,
external providers and the final production release require their own actual
evidence.

## Ordinary email Auth follow-on

After the media lifecycle succeeds, run `local-http-auth.cjs` on the same
disposable stack. The private runtime file must additionally contain
`mailboxUrl` from the CLI's observed Mailpit status. It must also be literal
loopback. Local Auth requires email confirmation and allows the exact existing
app callbacks `uskociapp://auth?form=login` and `uskociapp://oporavak`.

This separate driver executes the checked-in `authClientService`, signup
confirmation parser/adoption service, legal client and password recovery
client with the actual Supabase SDK/HTTP transport. Only the React Native
platform constant and in-memory screen account context are supplied by the
Node harness. Native cache/push/navigation dependencies are explicitly fenced
and are not claimed as qualified. No returned Auth API response is mocked.

Two accounts register normally. The driver proves the client and actual server
18+ gates, exact full-name metadata, no pre-confirmation session, no automatic
legal acceptance, real local confirmation email and resend, verified callback
auto-login, rejection of a consumed link, session refresh, local logout and
rejection of old access/refresh tokens. The current legal client reviews and
accepts an explicitly synthetic bundle through the real immutable ledger,
including stale-hash refusal, idempotent replay and account-owned readback.
A confirmation callback for B cannot replace an already active account A;
switching to B cannot reuse A's legal receipt or consent.

Actual Mailpit recovery mail supplies the existing recovery client with its
real callback. The transient recovery session does not sign into the
marketplace. A weak password is refused before dispatch, a successful password
change rejects the old password and admits the new one, and the consumed
recovery link cannot be replayed. Both accounts then close through the actual
closure worker. Their own mailbox messages are deleted by explicit IDs and
independently checked absent; no external mail relay/send endpoint is called.

The independent proof is `local-http-auth.json`, schema
`USKOCI_LOCAL_EMAIL_AUTH_PROOF_V1`, with required success status
`ISOLATED_LOCAL_EMAIL_AUTH_CLIENT_LIFECYCLE_PASS`. Its source/local validation is
recorded in `local-email-auth-driver-tests.tap` (7/7 combined driver checks).
Only an actual successful runner invocation can record live local email/Auth
qualification. It does not qualify external SMTP, Google OAuth or phone UI.
