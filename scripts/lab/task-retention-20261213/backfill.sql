-- Conservative server observation only. Never backdate from a mutable lifecycle field.
UPDATE public.needs SET retention_terminal_at=clock_timestamp()
 WHERE status IN('COMPLETED','CANCELLED','EXPIRED','ARCHIVED') AND retention_terminal_at IS NULL
 AND NOT private.closure_account_restricted(requester_account_id);
