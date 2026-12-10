CREATE OR REPLACE FUNCTION public.rpc_set_push_device_owned(p_expected_user_id uuid, p_expo_push_token text, p_platform text, p_active boolean, p_expected_revision bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); sid uuid; result jsonb; d public.notification_push_devices%rowtype;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 begin sid:=(auth.jwt()->>'session_id')::uuid; exception when invalid_text_representation then raise exception 'AUTH_REQUIRED' using errcode='28000'; end;
 if not private.push_session_valid(u,sid) then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 if p_expo_push_token is null or length(p_expo_push_token)>256 then raise exception 'INVALID_PUSH_REGISTRATION' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:push-user:'||u::text,0));
 perform pg_advisory_xact_lock(hashtextextended('uskoci:push-token:'||p_expo_push_token,0));
 if not private.push_session_valid(u,sid) then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 select * into d from public.notification_push_devices where user_id=u and expo_push_token=p_expo_push_token;
 if p_active and not coalesce(d.active and d.bound_revision=d.revision and private.push_session_valid(d.user_id,d.bound_session_id),false) and (select count(*) from public.notification_push_devices where user_id=u and active and bound_revision=revision and private.push_session_valid(user_id,bound_session_id))>=10 then raise exception 'PUSH_DEVICE_LIMIT' using errcode='22023'; end if;
 -- A replay cannot silently rebind a different login incarnation.
 if d.revision=p_expected_revision+1 and d.active=p_active and d.platform=p_platform
 and p_active and (d.bound_session_id is distinct from sid or d.bound_revision is distinct from d.revision) then raise exception 'PUSH_REVISION_CONFLICT' using errcode='PT409'; end if;
 result:=public.rpc_set_push_device(p_expo_push_token,p_platform,p_active,p_expected_revision);
 update public.notification_push_devices set bound_session_id=case when p_active then sid else null end,
 bound_revision=case when p_active then revision else null end where id=(result->>'id')::uuid;
 return result||jsonb_build_object('sessionBound',p_active);
end $function$
