-- Every activity can be offered in its own right. Only the technical root
-- is unassignable. A broad offer includes narrower activities, never the
-- reverse. The existing reach index remains the only matching path.
--
-- Split different trades before activating the old headings. Finishing
-- work still includes all of its trades; repair of domestic appliances
-- is not vehicle maintenance, nor is a performer an event planner.
do $scope$
declare prefix constant text := 'a1300000-0000-4000-8000-000000000';
begin
  perform 1 from private.catalog_state where singleton for update;
  with additions(n,p,mode,label,exchange) as (values
    (387,1,'ON_SITE','Suzbijanje štetočina',false),
    (388,187,'REMOTE','Obrada i analiza podataka',false),
    (389,1,'ON_SITE','Štamparske usluge',true)
  ), added as (
    insert into private.services(id,parent_id,kind,label,modes,source,exchange)
    select (prefix||lpad(n::text,3,'0'))::uuid,(prefix||lpad(p::text,3,'0'))::uuid,
           'SERVICE',label,array[mode],'SYSTEM',exchange from additions
    returning id,label
  )
  insert into private.service_names(name,service_id,canonical) select label,id,true from added;

  -- Compute mode unions from the corrected paths. A branch can contain
  -- digital and workshop work. Require a handoff on the branch itself
  -- only for a uniformly physical workshop branch. A movable item in a
  -- mixed branch cannot make its stationary siblings eligible for shipping.
  with recursive moves(n,p) as (values
    (26,2),
    (99,387),
    (100,387),
    (124,298),
    (125,298),
    (211,388),
    (212,388),
    (213,388),
    (214,187),
    (280,273),
    (281,273),
    (282,273),
    (315,1),
    (332,329),
    (335,321),
    (336,321),
    (337,321),
    (338,321)
  ), tree as (
    select s.id,coalesce((prefix||lpad(m.p::text,3,'0'))::uuid,s.parent_id) parent_id,s.kind,s.modes,s.exchange
      from private.services s left join moves m on s.id=(prefix||lpad(m.n::text,3,'0'))::uuid
  ), paths(id,onsite,online,handoff) as (
    select parent_id,'ON_SITE'=any(modes),'REMOTE'=any(modes) and not exchange,exchange
      from tree where kind='SERVICE'
    union
    select t.parent_id,p.onsite,p.online,p.handoff from tree t join paths p on p.id=t.id
      where t.parent_id is not null
  ), reach as (
    select id,bool_or(onsite) onsite,bool_or(online) online,bool_and(handoff) handoff
    from paths group by id
  )
  update private.services s
    set parent_id=t.parent_id,kind='SERVICE',
      modes=case when t.kind='SERVICE' then t.modes
        when r.onsite and r.online then '{ON_SITE,REMOTE}'::text[]
        when r.online then '{REMOTE}'::text[] else '{ON_SITE}'::text[] end,
      exchange=case when t.kind='SERVICE' then t.exchange else r.handoff and not r.online end
    from tree t left join reach r on r.id=t.id
    where t.id=s.id and (s.kind='GROUP' or s.parent_id is distinct from t.parent_id);

  if exists(select from private.services where kind='GROUP') or
     exists(select from private.services s where s.kind='SERVICE' and not exists (
        select from private.service_reach r where r.offered=s.id and r.requested=s.id))
    then raise exception 'INCOMPLETE_SERVICE_SCOPE'; end if;
end $scope$;

alter table private.services add constraint service_or_root check (kind in ('ROOT','SERVICE'));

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
          raise exception 'INVALID_BRANCH_MODES' using errcode = '22023';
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

create or replace function private.unresolved_service(plan jsonb, revision bigint) returns boolean
language plpgsql stable set search_path = '' as $$
declare
  parent uuid;
  step jsonb;
  found_service private.services;
begin
  if plan->>'id' is not null then return false; end if;
  if jsonb_typeof(plan->'path') is distinct from 'array' or plan->>'parentId' is null then return true; end if;
  parent:=(plan->>'parentId')::uuid;
  for step in select value from jsonb_array_elements(plan->'path') loop
    select s.* into found_service
    from private.service_names n join private.services s on s.id=n.service_id
    where n.name_key=private.service_key(step->>'label');
    if not found then
      if plan->'proposedAt' is distinct from to_jsonb(revision) then return true; end if;
      parent:=null;
    elsif parent is null or found_service.parent_id is distinct from parent or found_service.kind<>'SERVICE'
      or coalesce(step->>'kind','') not in ('GROUP','SERVICE') then
      return true;
    else parent:=found_service.id;
    end if;
  end loop;
  return false;
end $$;

-- The same subtree cannot be explicitly offered and excluded. Validate
-- the resolved IDs inside this transaction, including newly created paths.
create or replace function private.write_work(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare result jsonb;
begin
  result:=private.write_work_profile(actor,op,body);
  if op in ('work.accept','work.resume') and exists(
    select from private.offers o where o.user_id=actor and o.capacity='BUSINESS'
  ) then
    if not exists(select from private.accounts a join private.markets m on m.id=a.market
        where a.id=actor and m.business_enabled and m.state<>'CLOSED') then
      perform private.fail('BUSINESS_UNAVAILABLE');
    end if;
    if body->'confirmCapacity' is distinct from 'true'::jsonb then perform private.fail('CAPACITY_REQUIRED'); end if;
  end if;
  if op in ('work.accept','work.resume') and exists(
    select from private.work_profiles w join private.offers o on o.user_id=w.user_id
    join private.service_reach r on r.requested=o.service_id and r.offered=any(w.excluded)
    where w.user_id=actor and cardinality(w.excluded)>0
  ) then perform private.fail('INVALID_EXCLUSION'); end if;
  return result;
end $$;
