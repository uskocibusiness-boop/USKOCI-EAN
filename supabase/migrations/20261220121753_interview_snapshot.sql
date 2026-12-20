-- Both interviews use this complete, versioned snapshot. Keep the original
-- node shape and deterministic ordering, even for direct catalog maintenance.
create or replace function private.refresh_interview_catalog()
returns void language plpgsql volatile set search_path = '' as $$
declare
  previous_version bigint;
  nodes jsonb;
begin
  -- Serialize with resolve_service. Read the tree in a separate command
  -- after any wait so READ COMMITTED includes the preceding writer's work.
  select c.version into strict previous_version from private.catalog_state c where c.singleton for update;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',s.id,'parentId',s.parent_id,'kind',s.kind,'label',s.label,'modes',s.modes,
    'aliases',coalesce(a.aliases,'[]'::jsonb),'exchange',s.exchange,'discovered',s.source='DISCOVERED'
  ) order by s.id),'[]'::jsonb)
  into nodes
  from private.services s
  left join (
    select service_id,jsonb_agg(name order by name_key) as aliases
    from private.service_names where not canonical group by service_id
  ) a on a.service_id=s.id;

  -- Existing publishers can still request an explicit refresh. Repeating
  -- it after a trigger must not invalidate an already current Edge cache.
  update private.catalog_state c
  set version=previous_version+1,
      snapshot=jsonb_build_object('version',previous_version+1,'nodes',nodes)
  where c.singleton and c.snapshot is distinct from jsonb_build_object('version',previous_version,'nodes',nodes);
end $$;

create function private.sync_interview_catalog()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_when='BEFORE' then
    -- Lock in the same order as resolve_service, ahead of row or unique-key
    -- locks. Ordinary readers can keep using the last committed version.
    perform 1 from private.catalog_state where singleton for update;
    return null;
  end if;

  -- Canonical name rows are a uniqueness index. The displayed label lives
  -- on services. Only a non-canonical name contributes to the alias list.
  if tg_table_name='service_names' then
    if tg_op='INSERT' then
      if not exists(select from new_names where not canonical) then return null; end if;
    elsif tg_op='DELETE' then
      if not exists(select from old_names where not canonical) then return null; end if;
    elsif tg_op='UPDATE' then
      if not exists(
        select from old_names o full join new_names n using(name_key)
        where (not o.canonical or not n.canonical)
          and (o.service_id,o.name,o.canonical) is distinct from (n.service_id,n.name,n.canonical)
      ) then return null; end if;
    end if;
  elsif tg_op='UPDATE' then
    if not exists(
      select from old_nodes o full join new_nodes n using(id)
      where (o.parent_id,o.kind,o.label,o.modes,o.exchange,o.source)
        is distinct from (n.parent_id,n.kind,n.label,n.modes,n.exchange,n.source)
    ) then return null; end if;
  end if;
  perform private.refresh_interview_catalog();
  return null;
end $$;

-- Statement-level transitions see the whole batch. Nothing is queued for a
-- later turn or another transaction. No row trigger rebuilds the tree.
create trigger catalog_nodes_lock before insert or update or delete or truncate on private.services
  for each statement execute function private.sync_interview_catalog();
create trigger catalog_names_lock before insert or update or delete or truncate on private.service_names
  for each statement execute function private.sync_interview_catalog();

create trigger catalog_nodes_write after insert or delete or truncate on private.services
  for each statement execute function private.sync_interview_catalog();
create trigger catalog_nodes_change after update on private.services
  referencing old table as old_nodes new table as new_nodes
  for each statement execute function private.sync_interview_catalog();

create trigger catalog_names_add after insert on private.service_names
  referencing new table as new_names for each statement execute function private.sync_interview_catalog();
create trigger catalog_names_change after update on private.service_names
  referencing old table as old_names new table as new_names
  for each statement execute function private.sync_interview_catalog();
create trigger catalog_names_remove after delete on private.service_names
  referencing old table as old_names for each statement execute function private.sync_interview_catalog();
create trigger catalog_names_clear after truncate on private.service_names
  for each statement execute function private.sync_interview_catalog();

revoke all on function private.sync_interview_catalog(),private.refresh_interview_catalog()
  from public,anon,authenticated,service_role;

-- Repair a stale snapshot on upgrade without changing an up-to-date version.
select private.refresh_interview_catalog();

-- The statement triggers now own refresh, including writes from this function.
-- Do not aggregate the full tree a second time at the end of acceptance.
create or replace function private.resolve_service(plan jsonb)
returns uuid language plpgsql volatile set search_path = '' as $$
declare
  item private.services;
  parent private.services;
  requested_modes text[];
  step jsonb;
  leaf text;
  new_name text;
  step_kind text;
  carrying boolean := coalesce(plan#>'{handoff,required}' = 'true'::jsonb, false);
begin
  if jsonb_typeof(plan) is distinct from 'object'
    or jsonb_typeof(plan->'label') is distinct from 'string'
    or jsonb_typeof(plan->'modes') is distinct from 'array'
    or (plan ? 'capacity' and coalesce(plan->>'capacity','') not in ('PRIVATE','BUSINESS'))
    or pg_column_size(plan) > 16384
  then raise exception 'INVALID_SERVICE_PLAN' using errcode = '22023'; end if;

  requested_modes := array(select value from jsonb_array_elements_text(plan->'modes') order by value);
  if requested_modes not in ('{ON_SITE}','{REMOTE}','{ON_SITE,REMOTE}') then
    raise exception 'INVALID_SERVICE_MODES' using errcode = '22023';
  end if;
  if plan ? 'handoff' and (
    not ('REMOTE' = any(requested_modes)) or
    (plan->'handoff' <> '{"required":false}'::jsonb and not private.valid_service_exchange(plan->'handoff'))
  ) then raise exception 'INVALID_HANDOFF' using errcode = '22023'; end if;

  leaf := private.service_key(plan->>'label');
  if plan->>'id' is not null then
    select s.* into item from private.services s join private.service_names n on n.service_id = s.id
    where s.id = (plan->>'id')::uuid and s.kind = 'SERVICE' and n.name_key = leaf;
    if not found or plan ? 'parentId' or plan ? 'path' then
      raise exception 'UNKNOWN_SERVICE' using errcode = '22023';
    end if;
    if requested_modes <@ item.modes then
      if item.exchange and 'REMOTE' = any(requested_modes) and not carrying then
        raise exception 'HANDOFF_REQUIRED' using errcode = '22023';
      end if;
      return item.id;
    end if;
  else
    if jsonb_typeof(plan->'path') is distinct from 'array' or plan->>'parentId' is null then
      raise exception 'MISSING_SERVICE_PATH' using errcode = '22023';
    end if;
    if jsonb_array_length(plan->'path') not between 1 and 8
      or plan#>>'{path,-1,kind}' is distinct from 'SERVICE'
      or private.service_key(plan#>>'{path,-1,label}') is distinct from leaf
    then raise exception 'INVALID_SERVICE_PATH' using errcode = '22023'; end if;
  end if;

  perform 1 from private.catalog_state where singleton for update;
  if plan->>'id' is not null then
    select s.* into strict item from private.services s where s.id = (plan->>'id')::uuid;
  else
    select s.* into parent from private.services s where s.id = (plan->>'parentId')::uuid;
    if not found then raise exception 'UNKNOWN_SERVICE_PARENT' using errcode = '22023'; end if;

    for step in select value from jsonb_array_elements(plan->'path') loop
      new_name := step->>'label';
      step_kind := step->>'kind';
      if jsonb_typeof(step->'label') is distinct from 'string'
        or coalesce(step_kind,'') not in ('GROUP','SERVICE')
        or (parent.kind = 'SERVICE' and step_kind <> 'SERVICE')
        or (parent.kind = 'ROOT' and step_kind <> 'GROUP')
      then raise exception 'INVALID_SERVICE_BRANCH' using errcode = '22023'; end if;

      select s.* into item from private.service_names n join private.services s on s.id = n.service_id
      where n.name_key = private.service_key(new_name);
      if found then
        if item.parent_id is distinct from parent.id or item.kind <> step_kind then
          raise exception 'SERVICE_BRANCH_CONFLICT' using errcode = '22023';
        end if;
      else
        if not private.valid_service_label(new_name) then
          raise exception 'INVALID_SERVICE_NAME' using errcode = '22023';
        end if;
        if parent.kind = 'SERVICE' and not (requested_modes <@ parent.modes or (parent.exchange and carrying)) then
          raise exception 'INVALID_BRANCH_MODES' using errcode = '22023';
        end if;
        insert into private.services(parent_id, kind, label, modes, exchange)
        values (parent.id, step_kind, new_name,
          case when step_kind = 'GROUP' then '{}'::text[] else requested_modes end,
          step_kind = 'SERVICE' and (parent.exchange or carrying))
        returning * into item;
        insert into private.service_names(name, service_id, canonical) values (item.label, item.id, true);
      end if;
      parent := item;
    end loop;
  end if;

  if item.exchange and 'REMOTE' = any(requested_modes) and not carrying then
    raise exception 'HANDOFF_REQUIRED' using errcode = '22023';
  end if;
  if not (requested_modes <@ item.modes) then
    -- Workshop work requires an explicit handoff. Other original modes are fixed.
    -- Newly discovered services can grow within their parent's mode constraints.
    select s.* into parent from private.services s where s.id = item.parent_id;
    if not (
      (item.exchange and carrying and 'ON_SITE' = any(item.modes)) or
      (item.source = 'DISCOVERED' and (parent.kind = 'GROUP' or requested_modes <@ parent.modes))
    ) then raise exception 'SERVICE_MODE_CONFLICT' using errcode = '22023'; end if;
    update private.services set modes = '{ON_SITE,REMOTE}', exchange = exchange or carrying where id = item.id;
  end if;
  return item.id;
end
$$;
