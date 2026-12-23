create or replace function private.resolve_service(plan jsonb)
returns uuid language plpgsql volatile set search_path = '' as $$
declare
  item private.services;
  parent private.services;
  requested_modes text[];
  step jsonb;
  leaf text;
  new_name text;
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
      -- A draft made before this migration may use GROUP on an intermediate step.
      if jsonb_typeof(step->'label') is distinct from 'string'
        or coalesce(step->>'kind','') not in ('GROUP','SERVICE')
      then raise exception 'INVALID_SERVICE_BRANCH' using errcode = '22023'; end if;

      select s.* into item from private.service_names n join private.services s on s.id = n.service_id
      where n.name_key = private.service_key(new_name);
      if found then
        if item.parent_id is distinct from parent.id or item.kind <> 'SERVICE' then
          raise exception 'SERVICE_BRANCH_CONFLICT' using errcode = '22023';
        end if;
      else
        if not private.valid_service_label(new_name) then
          raise exception 'INVALID_SERVICE_NAME' using errcode = '22023';
        end if;
        if parent.kind = 'SERVICE' and not (requested_modes <@ parent.modes or (parent.exchange and carrying)) then
          -- A discovered service can already receive this mode directly.
          -- Its child should not require an extra offer of the parent first.
          -- Extend only catalogue metadata under the existing write lock.
          -- The requested modes and any handoff belong to the new child.
          if parent.source <> 'DISCOVERED' or not exists(
            select from private.services broader where broader.id=parent.parent_id
              and (broader.kind='ROOT' or requested_modes <@ broader.modes)
          ) then raise exception 'INVALID_BRANCH_MODES' using errcode = '22023'; end if;
          update private.services set modes = '{ON_SITE,REMOTE}' where id=parent.id;
        end if;
        insert into private.services(parent_id, kind, label, modes, exchange)
        values (parent.id,'SERVICE',new_name,requested_modes,parent.exchange or carrying)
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
      (item.source = 'DISCOVERED' and (parent.kind = 'ROOT' or requested_modes <@ parent.modes))
    ) then raise exception 'SERVICE_MODE_CONFLICT' using errcode = '22023'; end if;
    update private.services set modes = '{ON_SITE,REMOTE}', exchange = exchange or carrying where id = item.id;
  end if;
  return item.id;
end
$$;
