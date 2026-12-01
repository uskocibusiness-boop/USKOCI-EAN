# Privacy source drift follow-up — 29 November 2026

DEV only. Before classification hint change, all 10 independent predicates of retention_ai_source_ready passed when evaluated with its actual search_path=pg_catalog; the final source digest comparison failed. 21 migrations after 20261109173026 were inventoried. This is not an exact delta against the admitted baseline. Do not repin solely on this evidence.

Owner-like column scan found 5 unmapped relations: ai_task_review_pre_evaluations (26 rows), classification_turn_hints (1), geo_privacy_20261121_preimage (1), response_decline_commands (0), retention_scan_cursors (0). This scan is heuristic, not exhaustive. Classification hints now mapped by migration 20261129142702; RLS enabled, owner closure lock before read/store/consume, owner-only delete plan (conversation holds preserved), excluded from ordinary retention candidate when hints exist, export V13 dataset 75. The legacy opportunistic seven-day deletion and replacement logic in hint store remains unchanged; needs hold/race and bounded expiry review before activation. No FK added because existing volatile-source contract pins FK inventory.

Remaining four:
- Pre-evaluations: inspect in-flight settlement and closure fence; include owner scope, input-derived digest, decisions and retention.
- Geography preimage: exact location backup; verify rollback necessity and access; add account-scoped coverage without exposing nested third-party data.
- Response decline commands: owner ledger; existing restricted-state check lacks closure advisory lock. Assess tombstone/deletion, idempotency and owner export.
- Retention cursors: technical scope/cursor references, including global cursor; review reset and retention locking, not a broad DELETE.
- Review all other post-baseline migrations, schema inventory, ACLs, holds and indirect JSON/sidecars. Digest remains unadmitted.

DEV proofs: synthetic classification hint ownership, owner projection and closing read/store/consume passed with rollback; previous period proof rerun after catalog update. Real closure prepare/review/start on synthetic authenticated session correctly rejects start CLOSURE_POLICY_NOT_READY, no execution created; rollback. This proves fail-closed only, not successful erasure. Export binding remains null. No live account deleted; no legal or retention activation. No production changes.
