# LAB account, preferences and agreement cancellation integration — 11.12.2026

## Executed result

This package is installed on the authorized isolated LAB `fvyqqudqvizjrxaflhex`. The complete native rehearsal (`native-rollback-probe.sql`, 98,097 UTF-8 bytes) executed successfully with its real fixture, deferred-constraint, permission, behavior and exact-restoration assertions. The subsequent complete `forward.sql` execution succeeded. `native-execution.json` records both execution results and the independent installed-state readback.

Readback reports `LAB_ACCOUNT_INTEGRAL_INSTALLED`, all eleven expected routine definitions and security metadata, zero Auth users, zero Storage objects and an empty network queue. Closure, erasure, export and retention bindings remain null. This evidence qualifies the SQL integration and native rollback behavior; physical-device delivery, external providers and the final R10 privacy binding have separate evidence requirements.

## Existing work composed

| Existing item | Applied behavior | Existing owners changed |
| --- | --- | --- |
| WI55 | The public Requester and Worker profile both show the account's unique completed Agreement count across both roles. Existing shared rating and restricted public fields remain intact. | `public.rpc_get_public_profile(uuid)` |
| WI62 | Notification readers and writers expose the current twelve settings. The retired urgent-opportunity key is rejected on writes and absent from responses; the old inert column is preserved for an exact, data-free rollback. The existing pair writer retains atomic revision checks. | `private.notification_preferences_settings(public.notification_preferences)`, `public.rpc_get_notification_preferences(uuid,text)`, `public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)` |
| O35 | Ordinary unilateral cancellation still requires a reason. Blocking or account closure allows cancellation without collecting or retaining a reason and prevents mutual-cancellation proposals. The policy is checked again at mutation time. | `public.rpc_cancel_agreement(uuid,text)`, `public.rpc_agreement_mutual_cancel_v1(uuid)` |
| O35 | A repeated mutual-cancellation proposal must have the same Agreement, expected version and normalized note for its existing request key. Changed or redacted original content is rejected without reconstructing a private copy. | `public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)` |

The package takes the reviewed bodies from the four existing source-only candidates listed in `source-pins.json`, then retains each live function's original canonical declaration and options. Those candidate files and their source-only fences are unchanged. The existing authenticated three-argument cancellation wrapper remains intact; the underlying two-argument writer retains its postgres/service-role-only ACL. The notification pair writer remains SECURITY INVOKER.

## Reproduction and guarded execution

`lab-preimage.json` is the actual native LAB capture from `2026-12-11T19:53:48.000366+00:00`, obtained with `preimage-query.sql`. It contains eleven complete definitions, including the four unchanged contract guards. `build.cjs` is an offline deterministic generator. It checks the pinned source SHA-256 values and captured definition/body MD5 values, then writes the five SQL artifacts and `manifest.json`.

```sh
node scripts/lab/account-integral-20261211/build.cjs
node --test scripts/lab/account-integral-20261211/test.cjs
```

The original preimage is intentionally retained after installation. Rebuilding the files does not recapture, connect to or modify any database. The read-only `preflight.sql` requires the exact original state. It should therefore reject the already installed state. Use `readback.sql` to verify an installation.

The qualification sequence used was the complete native rollback rehearsal, complete forward transaction and independent readback. `forward.sql` and `rollback.sql` require the specific LAB marker, postgres identity, all exact routine metadata, zero Auth users, zero Storage objects, an empty network queue and unqualified privacy bindings. Both compare the unrelated public/private function set and schema digest before and after. They do not change ACLs, Cron jobs, providers, budgets or R10 bindings.

`rollback.sql` restores the seven original captured definitions and requires the exact installed state. Its empty-LAB checks are deliberate: this is a qualification rollback, not a user-data migration after the LAB has been populated. The generated native proof applies the seven replacements inside one transaction, creates fixtures behind a savepoint, executes all behavioral assertions, discards the fixtures, restores the seven original definitions, verifies full restoration and finally rolls back the outer transaction.

## Behavioral proof and its boundaries

The native proof creates three synthetic users through the real Auth bootstrap with `adult_self_attested_v1: true`. It uses the existing signed V2 Worker prepare/save flow with a controlled catalog declaration, then exercises both public profile identities. The existing-Agreement fixtures include their response version, selection, Agreement version, execution and activation ledger dependencies; immediate deferred-constraint checks verify their consistency. They are not a claim that task publication and selection were separately exercised in this package.

The proof covers account-wide completed counts on both profile views; notification defaults, both-role updates, exact retry, atomic conflict, foreign ownership, retired-key rejection and quiet-hours suppression; ordinary and exceptional cancellation; stale version and policy-change races; reason retention versus non-retention; mutual proposal replay, changed-key input rejection, redacted content and actual acceptance; anonymous/foreign permissions; and the existing private writer boundary. It does not disable RLS, triggers or replication checks or replace application helpers to manufacture success. No paid model, push provider, network request or Storage upload is performed.

Local regression execution in `local-tests.tap` reports **42 passed, zero failed/skipped**, across this package and six existing WI55/WI62/WI34/O35 SQL and client/UI suites. The package's eight tests are also registered through `scripts/lab-account-integral.test.cjs` in the existing global runner. The native rehearsal, SQL installation and readback are separate evidence in `native-execution.json`; local PGlite success alone is not treated as hosted qualification.

## Exact installed artifacts

| Artifact | SHA-256 |
| --- | --- |
| `preflight.sql` | `41d7cfaa44cc544c95505e09a7095ed3c75e25619a0a522d7254dc5ff3259c3e` |
| `forward.sql` | `4c47e4d9f25fc98d000fd58eff72c5495aed29f16b1d6144b81f09af16ff147e` |
| `rollback.sql` | `4526d304244c4a38d66c8b3682e094b8b6f5ed3b70cb837fd2a465fc26ca049d` |
| `readback.sql` | `e349fabd69d2c4a377a5eadbc2968dbe6d96419e46000137fd42c60b4ae30d85` |
| `native-rollback-probe.sql` | `48575871ca11ca31420bbd82a69385130bbb174f9f50763442d0bcdf6576e382` |

The readback observes source digest `9e80386e139f9c865d110e7e342b6657fa4450fe3386d23a872fb722b7ad3233`, erasure-program digest `2f4e2870654f3f934dea6243b3ca17ffcb4fb70441f6e561b3c6c4b2676b5f38` and schema digest `06750b804278390cf22ec9c7bf827a2bb607f486912db5d88b3178779c203968`. These are observations at this integration point, not fabricated or updated privacy seals. Later authorized integrations may change the corresponding composition digests.
