-- LAB 16.12.2026: the prepared AI input recovery (R06) was never enabled; Edge and app no longer call it.
-- The prepared_input column stays until the closure/retention/export functions that clear it are next rewritten.
begin;
drop function public.rpc_ai_prepare_input_service(uuid,uuid,uuid,uuid,text,jsonb);
drop function public.rpc_ai_read_prepared_input_service(uuid,uuid,uuid,text);
drop function public.rpc_ai_dispatch_prepared_input_service(uuid,uuid,uuid,uuid,text,text);
drop function private.r06_prepared_input_owner_v1(uuid,uuid,uuid,text);
commit;
