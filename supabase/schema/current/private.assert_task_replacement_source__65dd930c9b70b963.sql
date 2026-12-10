CREATE OR REPLACE FUNCTION private.assert_task_replacement_source(p_source uuid, p_revision integer, p_fingerprint text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 select * into n from public.needs where id=p_source for update;
 if not found or n.requester_account_id is distinct from auth.uid() then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501';end if;
 perform private.closure_assert_open(auth.uid());
 if exists(select 1 from public.agreements where need_id=n.id)
 or exists(select 1 from public.need_selections where need_id=n.id)
 or exists(select 1 from public.marketplace_responses where need_id=n.id and status='SELECTED')
 then raise exception 'NEED_EDIT_LOCKED_AFTER_FIRST_DOGOVOR' using errcode='P0001';end if;
 if n.status not in ('PUBLISHED','SELECTION') or n.revision is distinct from p_revision
 or private.need_edit_base_marker(n.id) is distinct from p_fingerprint
 then raise exception 'REPLACEMENT_SOURCE_STALE' using errcode='PT409';end if;
end $function$
