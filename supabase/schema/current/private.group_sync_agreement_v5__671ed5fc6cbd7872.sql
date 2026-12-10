CREATE OR REPLACE FUNCTION private.group_sync_agreement_v5(a agreements)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare g private.group_conversations_v5;n public.needs;first_account_admission boolean;admitted uuid;r uuid;
begin
 select * into g from private.group_conversations_v5 where need_id=a.need_id for update;
 if not found then
  -- A single worker bringing several people still has the existing private
  -- Agreement. The shared conversation starts with two independently selected
  -- accounts. There is no earlier group history to grant retroactively.
  select * into n from public.needs where id=a.need_id;
  if (select count(distinct worker_account_id) from public.agreements where need_id=a.need_id and status<>'CANCELLED')<2 then return;end if;
  insert into private.group_conversations_v5(need_id,requester_account_id) values(n.id,n.requester_account_id)
   on conflict(need_id) do nothing;
  select * into g from private.group_conversations_v5 where need_id=a.need_id for update;
  insert into private.group_memberships_v5(group_id,agreement_id,account_id,profile_id,joined_sequence)
   select g.id,x.id,x.worker_account_id,x.worker_profile_id,g.sequence+1 from public.agreements x
   where x.need_id=a.need_id and x.status<>'CANCELLED' on conflict(agreement_id) do nothing;
 end if;
 if a.status='CANCELLED' then
  update private.group_memberships_v5 set ended_sequence=g.sequence,ended_at=clock_timestamp()
   where agreement_id=a.id and ended_sequence is null;
 else
  -- The group row serializes first admission with sends and all later admissions.
  -- A prior membership for ANY agreement consumes the one-time history grant.
  first_account_admission:=not exists(select 1 from private.group_memberships_v5
   where group_id=g.id and account_id=a.worker_account_id);
  insert into private.group_memberships_v5(group_id,agreement_id,account_id,profile_id,joined_sequence)
   values(g.id,a.id,a.worker_account_id,a.worker_profile_id,g.sequence+1)
   on conflict(agreement_id) do nothing returning agreement_id into admitted;
  if first_account_admission and admitted is not null then
   -- Same shared closure/safety barriers as group send; the exclusive barrier
   -- owners never take group/domain row locks. Recheck eligibility AFTER locks.
   -- Grant omissions are final even if the person is subsequently unblocked.
   for r in select a.worker_account_id
    union select g.requester_account_id
    union select sender_account_id from private.group_messages_v5 where group_id=g.id
    order by 1 loop
    perform pg_advisory_xact_lock_shared(private.closure_account_key(r));
    if r<>a.worker_account_id then
     perform pg_advisory_xact_lock_shared(private.safety_pair_key(a.worker_account_id,r));
    end if;
   end loop;
   if not private.closure_account_restricted(a.worker_account_id)
    and not private.closure_account_restricted(g.requester_account_id)
    and not private.safety_pair_blocked(a.worker_account_id,g.requester_account_id) then
    insert into private.group_message_visibility_v5(message_id,account_id,read_at)
    select m.id,a.worker_account_id,null from private.group_messages_v5 m
     where m.group_id=g.id and m.sequence<=g.sequence
      and not private.closure_account_restricted(m.sender_account_id)
      and (m.sender_account_id=a.worker_account_id
       or not private.safety_pair_blocked(a.worker_account_id,m.sender_account_id))
    on conflict(message_id,account_id) do nothing;
   end if;
  end if;
 end if;
end $function$
