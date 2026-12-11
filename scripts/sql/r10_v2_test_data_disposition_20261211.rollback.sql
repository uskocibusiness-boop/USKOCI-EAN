-- SOURCE ONLY: rollback fragment for the still-open integrated transaction.
-- Use before COMMIT if any catalog, taxonomy, Worker, WI62 or R10 postflight
-- fails. PostgreSQL restores all discarded test rows and SQL definitions.
-- After COMMIT, those owner-confirmed test identities are intentionally not
-- restored; a separately qualified structural rollback and test re-creation
-- are required. This file is not a standalone post-commit recovery package.
ROLLBACK;
