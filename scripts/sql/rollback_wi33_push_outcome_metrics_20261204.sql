-- WI-33 rollback: removes only the additive service metric. No data is written by the function.
DROP FUNCTION IF EXISTS public.rpc_get_push_outcome_metrics(integer);
