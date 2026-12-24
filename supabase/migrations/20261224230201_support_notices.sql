-- Presentation only, after the existing inbox, ownership and audited-view checks.
-- A direct message can be stored as the first REQUEST. A later REQUEST in the
-- same case really asks for more information. Never classify by message text.
create function private.support_opening(ticket uuid, recipient uuid, sender uuid, event_kind text)
returns text language plpgsql stable set search_path = '' as $$
declare
  action_name text;
  source_table regclass;
begin
  -- The independently installed moderation component is optional. Do not
  -- require it during installation, copy its records or grant any new access.
  begin
    source_table:=to_regclass('uskoci_admin.moderation6');
    if source_table is not null and has_table_privilege(source_table,'SELECT') then
      execute 'select act from uskoci_admin.moderation6
                where case_id=$1 and subject=$2 and operator_id=$3'
        into action_name using ticket,recipient,sender;
    end if;
  exception when undefined_table or undefined_column or invalid_schema_name or insufficient_privilege then
    action_name:=null;
  end;
  if event_kind='REQUEST' then
    return case when action_name in ('WARN','SUSPEND') then action_name else 'MESSAGE' end;
  elsif event_kind='DECIDE' then
    return case action_name when 'HIDE_WARN' then 'WARN' when 'HIDE_SUSPEND' then 'SUSPEND' end;
  end if;
  return null;
end $$;

create function private.support_display(item jsonb, portal boolean) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  ticket uuid;
  opening text;
  info jsonb;
begin
  if item?'items' then
    select coalesce(jsonb_agg(private.support_display(row_value,portal) order by ord),'[]'::jsonb)
      into info from jsonb_array_elements(item->'items') with ordinality as p(row_value,ord);
    return jsonb_set(item,'{items}',info);
  end if;
  ticket:=(item->>'id')::uuid;

  -- A separate decision for the affected party may have no message body.
  -- Expose the same public consequence and reason on the portal as in the app,
  -- without any excerpt, source case, decision text, attachments or identities.
  if portal and item?'events' and item->>'topic'='SAFETY' then
    select jsonb_build_object('targetKind',m.target_kind,'basis',m.basis,'active',m.lifted_at is null)
      into info from private.support_measures m join private.support_cases c on c.id=m.notice_case_id
      where m.notice_case_id=ticket and m.subject_id=c.owner_id
        and m.target_kind=c.target_kind and m.target_id=c.target_id;
    if info is not null then item:=item||jsonb_build_object('notice',info); end if;
  end if;

  -- No initial decision means that the existing write path cannot accept an appeal.
  if item->>'canAppeal'='true' and not exists(
    select from private.support_decisions d where d.case_id=ticket and d.prior_id is null
  ) then item:=jsonb_set(item,'{canAppeal}','false'); end if;

  if (item->>'topic'='SERVICE' and (item?'events' or item->>'status'='WAITING')) or item?'notice' then
    select private.support_opening(c.id,c.owner_id,e.actor_id,e.kind) into opening
      from private.support_cases c join private.support_events e on e.case_id=c.id and e.version=1
      where c.id=ticket and e.role='AGENT' and e.actor_id<>c.owner_id and
        ((c.topic='SERVICE' and e.kind='REQUEST' and (item?'events' or c.version=1))
          or (item?'notice' and e.kind='DECIDE'));
    if opening is not null then
      item:=item||jsonb_build_object('initialNotice',jsonb_build_object('kind',opening,'version',1));
    end if;
  end if;
  return item;
end $$;

alter function private.read_support(uuid,text,jsonb) rename to read_support_before_notices;
create function private.read_support(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare result jsonb:=private.read_support_before_notices(actor,op,body);
begin
  -- A queue row is visible before the audited staff view. Do not add details
  -- about a measure there, even for the assigned operator.
  if op='support.queue' then return result; end if;
  return private.support_display(result,false);
end $$;

alter function private.portal_case(uuid,text,jsonb) rename to portal_case_before_notices;
create function private.portal_case(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare result jsonb:=private.portal_case_before_notices(actor,op,body);
begin
  if op in ('read','inbox') then return private.support_display(result,true); end if;
  return result;
end $$;

revoke all on function private.support_opening(uuid,uuid,uuid,text),private.support_display(jsonb,boolean),
  private.read_support(uuid,text,jsonb),private.read_support_before_notices(uuid,text,jsonb),
  private.portal_case(uuid,text,jsonb),private.portal_case_before_notices(uuid,text,jsonb)
  from public,anon,authenticated,service_role;
