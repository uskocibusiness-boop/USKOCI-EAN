-- Called only under the catalogue lock, after plan and handoff validation.
-- First prove the whole path. Never change a fixed service, a sibling, an
-- offer, or a user's location. Publish at most one update for the ancestors.
create function private.discovered_mode_path(anchor private.services, requested text[], carrying boolean)
returns uuid[] language plpgsql stable set search_path = '' as $$
declare
  current_node private.services := anchor;
  pending_ids uuid[] := '{}';
begin
  while current_node.kind = 'SERVICE' and not (requested <@ current_node.modes) loop
    if current_node.source <> 'DISCOVERED' or current_node.id = any(pending_ids)
      or (current_node.exchange and 'REMOTE' = any(requested) and not carrying)
    then return null; end if;
    pending_ids := array_append(pending_ids, current_node.id);
    select s.* into strict current_node from private.services s where s.id = current_node.parent_id;
  end loop;
  if current_node.kind not in ('ROOT','SERVICE') then return null; end if;
  return pending_ids;
end $$;
revoke all on function private.discovered_mode_path(private.services,text[],boolean)
  from public,anon,authenticated,service_role;

create or replace function private.resolve_service(plan jsonb)
returns uuid language plpgsql volatile set search_path = '' as $$
declare
  item private.services;
  parent private.services;
  requested_modes text[];
  step jsonb;
  affected uuid[];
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

  leaf := private.catalog_key(plan->>'label');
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
      or private.catalog_key(plan#>>'{path,-1,label}') is distinct from leaf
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
      where n.name_key = private.catalog_key(new_name);
      if found then
        if item.parent_id is distinct from parent.id or item.kind <> 'SERVICE' then
          raise exception 'SERVICE_BRANCH_CONFLICT' using errcode = '22023';
        end if;
      else
        if not private.valid_service_label(new_name) then
          raise exception 'INVALID_SERVICE_NAME' using errcode = '22023';
        end if;
        if parent.kind = 'SERVICE' and not (requested_modes <@ parent.modes or (parent.exchange and carrying)) then
          affected := private.discovered_mode_path(parent, requested_modes, carrying);
          if affected is null then raise exception 'INVALID_BRANCH_MODES' using errcode = '22023'; end if;
          update private.services set modes = '{ON_SITE,REMOTE}' where id = any(affected);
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
    -- As before, only a direct handoff permits extending a fixed workshop.
    if item.exchange and carrying and 'ON_SITE' = any(item.modes) then
      affected := array[item.id];
    else
      affected := private.discovered_mode_path(item, requested_modes, carrying);
      if affected is null then raise exception 'SERVICE_MODE_CONFLICT' using errcode = '22023'; end if;
    end if;
    update private.services set modes = '{ON_SITE,REMOTE}',
      exchange = exchange or (id = item.id and carrying) where id = any(affected);
  end if;
  return item.id;
end
$$;
