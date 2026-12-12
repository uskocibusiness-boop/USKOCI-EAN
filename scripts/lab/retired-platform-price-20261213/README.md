# Retired platform price and urgency APIs

LAB migration `retire_platform_price_and_urgency_20261213`, ledger `20261212234811`, removes six unused SQL functions. No platform-price/payment configuration row existed. The function-reference census found only calls within this six-function cluster; `pg_depend` found no dependent object. The migration uses plain `DROP FUNCTION`, never `CASCADE`, and checks all six preimage bodies, inactive legal bindings and the R10 state.

`rollback.sql` recreates the six exact LAB preimage definitions in dependency order and restores the original grants. It has not been executed on LAB; run it only after checking the active state. No user task price, offer, agreement price, or free selection ledger function is modified.

The fresh installer starts from an older full schema snapshot that still contains these functions. Its reviewed `retired-platform-price.sql` overlay now removes them after the snapshot. The complete fresh installer has not been rerun after this overlay; fresh/upgrade parity remains unverified. Keep historical migrations and forensic snapshots as history; they are not live source.
