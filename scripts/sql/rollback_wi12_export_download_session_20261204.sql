-- Rollback WI-12 F-332: drop the additive confirmation function. Restore the Edge download function first, or the
-- download fails closed (409 EXPORT_NOT_AVAILABLE) without leaking anything.
DROP FUNCTION IF EXISTS public.rpc_confirm_data_export_download(uuid,uuid);
