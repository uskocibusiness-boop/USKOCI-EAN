# D12 legacy review RPC retirement — LAB

The current client uses only `rpc_get_my_agreement_review_v2(uuid)` and
`rpc_submit_agreement_review_v2(uuid,uuid,jsonb,jsonb,uuid,jsonb)`. The old pair
had no `pg_depend` dependents on LAB. `rpc_home_attention()` and
`rpc_list_my_agreements_page(...)` mention the old reader only in comments.
The historical R08 fixture retains both functions to test that historical
migration; it is not an active client caller. R10 source, erasure and schema
digests omit this pair and were compared before and after each LAB transition.

`forward.sql` pins the four review bodies, ownership, ACL and the three R10
digests, checks for catalog dependents, drops only the two old signatures without
`CASCADE`, and checks the same digests again in one transaction. `rollback.sql`
restores the exact R08 live bodies and grants, then checks the same R10 values.
The old 12 September and 7 November migrations remain historical evidence.

The current fresh installer now generates one consolidated schema from the
reviewed LAB capture. Its manifest excludes both legacy functions and retains
the two v2 functions. This historical forward/rollback package remains upgrade
and recovery evidence; it is not replayed after a stale fresh baseline. The
regression test checks both the guarded retirement/rollback and those final
fresh inventory identities. A successful native run of the current exact SHA
is still required to qualify the consolidated installer.

Qualification: `node --test scripts/d12-review-retirement.test.cjs` passed 1/1
in PGlite, including v2 comment write/read while the old pair was absent and
exact old-body restore. The LAB native forward, rollback and forward replay
all succeeded through named migrations on project `fvyqqudqvizjrxaflhex`.
Final catalog readback is in `lab-readback.json`. DEV was read-only and unchanged.
