# SQL-004: final retired profile fields

**SOURCE ONLY. No hosted application, deployment, legal activation or DEV write.**
The executable preimage is successful native run `49159911907`, source
`c8e85d42f4def03667911eb7592825275b86f94b`. Its exact consolidated797 application SHA256 is
`45e5835c5224242799b825c53fa4fff701a805a97e411cbd91a4b15da6d8a718`.
Both closure exact-equality fixes and all C105 task-scope/hold corrections are preserved.
The original archive is tracked under `scripts/lab/fresh-install-20261211/ci/run-49159911907/proofs/`.
The package changes that qualified797 source to795; native795 remains a separate qualification.

## Recovery provenance

The execution environment was replaced before the original SQL004 package was committed.
`recovery-provenance.json` distinguishes recovered byte-identical files from reconstructed assembly.
The three complete production definitions, the complete schema DDL, the full795 expected object
manifest, both native harness files and the three HTTP/cohort files have the same SHA256 as before
that replacement. The exact old middle portion of `build.py` was unavailable. Its preflight,
forward, readback, schema-only rollback and delta JSON assembly were reconstructed and receive new
hashes. The old package hash `c3f37395...` must not be attributed to this reconstructed package.
The runtime/source/admission tests were rerun against the recovered candidate; original797 native
proofs remain the original verified artifact bytes. No native795 PASS is asserted by this recovery.

## Authorized scope

Remove only `public.app_profiles.available_now`, `available_now_expires_at`, `tools`, and `vehicles`;
two obsolete guards and their triggers; and `app_profiles_available_idx`.
Three complete existing definitions are narrowed: `guard_worker_fact_authority`,
`closure_redaction_patch_v5`, and `closure_taxonomy_reset_sections_v1`.
Location and team authority branches, the remaining authority trigger, and Need requirements remain.
`app_profiles` remains the canonical table. The result is795 application functions and170 relations;
no replacement lifecycle, queue, Cron job, configuration switch or new business function is introduced.

R10's existing dynamic schema/source/erasure inventories measure the changed profile surface.
Their definitions, readiness predicate, four binding functions and fifteen reference classes remain.
No OID-dependent native digest is copied to a hosted guard or used to advance a readiness literal.

## Sources and reproduction

`harvest.cjs` preserves original native SQL bytes, checks all twelve protected routine metadata and
raw definitions against the actual native object manifest, and checks every profile table/trigger/
index/policy/constraint. The existing retention PGlite fixture only materializes metadata for that
comparison. It cannot redefine the admitted native source. An optional `--source-root` locates the
same hash-pinned archive in another checkout.

```sh
node scripts/lab/profile-retired-final-20261213/harvest.cjs
python3 -B scripts/lab/profile-retired-final-20261213/build.py
node --test scripts/lab/profile-retired-final-20261213/runtime.test.cjs
python3 -B scripts/lab/profile-retired-final-20261213/source.test.py
```

`forward.sql` repeats exact target, closed-gate, metadata/body/owner/ACL and full postimage admission
inside its own transaction. It locks the profile table, proves preservation of every remaining row
value, performs the exact DDL, compiles the three complete definitions with body checks enabled and
requires all four measured digests to change. `preflight.sql` and `readback.sql` are read-only;
their output contains digests/counts, never profile contents. Standalone readback makes no assertion
about historical row values that it did not observe.

`expected-catalog-delta.json` describes the exact selected rows. `expected-object-manifest.json`
retains every undeclared native object hash and replaces/removes only the reviewed objects. Its
object-map hashes are explicitly distinct from the original section row-set hashes. It is a derived
expectation, not a newly observed native capture.

## Rollback boundary

An ordinary post-COMMIT ADD COLUMN cannot restore removed values or former physical slots.
`rollback-schema-only.sql` restores the original five function definitions and ACLs, both triggers,
the index and four columns with their original defaults at new positions. It reports
`retiredValuesRestored=false` and `physicalAttributeSlotsRestored=false` and preserves all remaining
profile values. It does not claim original digest or physical restoration.

Exact transactional restoration instead uses a SAVEPOINT established before forward. The runtime
regression checks original synthetic nondefault retired values, all original routine metadata and
physical column layout after ROLLBACK TO SAVEPOINT. Recovery after COMMIT requires a verified backup
containing the original values; this package creates no persistent PII backup table.

## Direct native795 qualification

The existing owned PG17 runner admits only branch `work/profile-retired-native-20261213` and marker
`Qualify isolated retired profile cleanup 20261213`. It installs the exact qualified797 application
and reference seed, requires complete object parity, and executes SQL004 forward795 → SAVEPOINT
restore797 → identical final forward795. Each phase verifies full expected metadata, physical
`pg_attribute`, Storage metadata, four locally measured seals and closed readiness/bindings.
The earlier SQL006/WI70/O10 rehearsals are retained as prior evidence, not executed again.

The harness adapts only the two exact hosted-marker clauses to the existing owned local target
check. A separate post-COMMIT capture must match the complete expected795 state before any HTTP
invocation. The existing65-routine cohort and29 export requirements follow WI70 → O10 → SQL004
body-pin succession. Actual multipart export, Storage deletion/absence, account closure, terminal
retention and Email/Auth flows run against795, followed by full catalog and seal parity.
The clean795 reference SQL must be byte-identical to the qualified797 reference SQL.

PGlite regression retains its documented managed Auth/Storage and unavailable PostGIS seams.
No business guard is stubbed, and no mutation test runs with function-body checks disabled.
Local checks do not establish native795, hosted, device, release or legal readiness.
