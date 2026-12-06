# AI-12.3 — retired profile fields / availability DB candidate (2026-12-07)

Source baseline: 4c2403b8133a7b74fe403a99b292899d8cc099ae. DEV definitions read only from leqcwgzvjsxugfgzdmth. No runtime writes, no deployment. PROD untouched.

Found: private.worker_ai_patch still processed manual availability and old capacity; two prepare-review RPCs normalized availability; signed Save called the old availability writer on every save. The writer had service_role-only execute. Normalizer had postgres-only execute and no pg_depend dependents.

Candidate: narrow draft patch to active fields, retain exact historical V1 values as read-only compatibility at prepare/Save, remove old Save write and validation, make old public writer fail closed, drop obsolete private normalizer with RESTRICT after reference check. No data/column/table deletion. Candidate includes preimage and postimage checks and isolated SQL assertions; rollback restores all six original definitions including the normalizer's owner and ACL. Preimage strings independently hashed by read-only PostgreSQL query and all matched. Candidate postimage hashes computed over generated source text, not runtime definitions. SQL transaction NOT RUN.

| Routine | DEV preimage MD5 | candidate textual MD5 |
|---|---|---|
| private.worker_ai_patch(jsonb,jsonb,uuid,uuid,boolean) | be02113a7793650154d3879aabf05dc1 | 8535434122e3f35070bdeb7b485c6f7d |
| public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean) | a741f7fd9e69d0b896549d56c1600ddb | 679eb08e23bb7f5624f22011d7ea68e8 |
| public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb) | 5f75564a521aa9ee0ed31d0215c4e0dd | 2e26115165477919b681c1c7b911ed64 |
| public.rpc_save_worker_ai_review(uuid,text,uuid) | e7a7cbbdd2ecc3c0509d80300718d92b | a22c89ea51142ec3c09ae0bc22ae3eda |
| public.rpc_save_worker_availability(text,jsonb) | 1e7f417bb69e334305366ded32cad4ad | e86abfee414e3ef314a5d68574b76067 |
| private.normalize_worker_ai_availability(uuid,uuid,jsonb) | 9b5065e302cf16fd4c53ee0a80d68a64 | DROP RESTRICT |

Still open: review full V1 transport contract (worker_ai_initial/source, client decoder, historical export/closure); remove dead readers/columns only after coordinated wire cleanup; actual signed review/save and fresh profile integration, direct legacy caller regression, rollback rehearsal. Source-qualification and DEV deployment pending. No changes to matching, categories, provider legal status, agreements, notification consent, or production.

## AI-12.4 follow-up / explicit deployment blocker

Retired client correction topics, unused equipment-specific information helper, obsolete profile section props and retired navigation paths were removed from active profile code. The legacy redirect route remains a compatibility boundary; signed V1 payload decoder and legacy pending-command recovery are not silently deleted. Added source regression for active topic set. Full dependency census and full TypeScript/npm/Deno remain pending.

**AI-12.3 SQL candidate is NOT APPLY-READY.** Live DEV readback showed that both prepare-review RPCs and signed Save RPC are included in private.closure_erasure_program_digest_v5(). Any change to these requires a coordinated R10 audit and reseal, with real closure/retention/export regression and current policy checks, not a blind digest replacement. Do not run the candidate as a standalone migration. Old data must stay covered by erasure/export until actually retired; no historical data deletion or policy bypass is authorized by this candidate. Before deployment verify all routine dependencies, exact current DEV preimages, migration order, active sessions, old-client behavior and rollback. The original Codex WI-20/30/60/61/62 remain evidence and acceptance inputs. No DEV/PROD write or paid provider call.
