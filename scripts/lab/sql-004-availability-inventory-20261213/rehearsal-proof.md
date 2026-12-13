# SQL-004 + push transport: native LAB rehearsal (2026-12-13)

Target: `fvyqqudqvizjrxaflhex`, PostgreSQL 17.11.0.018. DEV was not touched. The two scripts were composed inside one `BEGIN` transaction with their `COMMIT` terminators omitted and one final `ROLLBACK`. Both files' preflight and postflight blocks executed. No durable DDL, migration ledger entry, or data change was made. No local PostgreSQL/Docker binary was available; the isolated LAB database was the native execution engine.

| File | SHA-256 |
| --- | --- |
| `combined-forward.sql` | `27B618483D4BA30454D06C0E54F233B56D66AF1A45E72075DB34B28D86EF8994` |
| `combined-rollback.sql` | `193263CCD7E1E88C244517769206D2C0C3D0E5152873DFC57B77ACBEBF9655C8` |

Preflight readback: `profile_availability_rules=0` rows, `profile_availability_windows=0` rows; R10 source `963f372a22bdfb18453f2f2511b2fa41c538b27ff57db9b447c3181c39b7ae67`, erasure `5a164b0d1c40b1a87fe5e9404a99c5708357412a4430bf0db9bf3980d9016fa6`, schema `0de68e06817295f4537d568210a0eada4350d796d8aa217eae0466143a5693f4`; `retention_ai_source_ready=true`. Closure erasure seals, closure executions, and export requests were all zero; closure, erasure, export, and retention bindings were null.

Forward transaction postflight: both retired tables absent; R10 source `b58700102e1b52a95ab29ff912073d34d31f6cf16b37807f4f277ca8d9cbb31c`, erasure `ae41b4e432091fabec1adecc1fafaf9443c99814d30aeb22668f268d46c6bbbb`, schema `06357d83d24abde2e80ed4c6105c57a61bfe96397491d737c7b9fa4745eb0b9b`; `retention_ai_source_ready=true` after pin replacement. All R10 bindings remained null, as expected for this LAB.

Reverse transaction postflight: all three digests returned exactly to the preflight values, `retention_ai_source_ready=true`, and both tables were present. Independently, an inventory hash over each table's `relacl`, RLS flags, `pg_get_indexdef`, `pg_policy` definitions, and `pg_get_triggerdef` was `e6d3c40ec0068635475b71c0da8ffb1e` before forward and exactly the same after reverse. The final `ROLLBACK` restored the original LAB state; a fresh readback confirmed the original digests and both tables present.

This is native transactional qualification of the SQL path, not proof of a durable LAB migration, Edge runtime behavior, fresh install, or device push delivery. Durable application requires an immediate target/preimage check and coordinated migration ledger entry. The package must remain atomic: applying either availability retirement or the `INVALID_PUSH_TOKEN` RPC alone breaks the R10 source pin.
