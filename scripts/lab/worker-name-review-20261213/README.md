# Worker AI signed name consistency

LAB `fvyqqudqvizjrxaflhex` applied `forward.sql` as `worker_name_review_20261213`, then `r10-forward.sql` as `worker_name_r10_pin_20261213`. Both full definitions are preimage-fenced. The signed Worker review is rejected as stale when its display name differs from the current account name; Save never silently rewrites the signed review. The REQUESTER row is locked before the WORKER row, matching the identity writer's lock order.

Rollback, if needed, runs `r10-rollback.sql` before `rollback.sql`. Do not run either file on DEV. The current fresh installer captures a pre-M02 SQL state; compose the durable M02 migrations first, then these files in the same order. The LAB readback and test limit are recorded in `docs/plan/proofs/lab-worker-name-review-20261213.json`.
