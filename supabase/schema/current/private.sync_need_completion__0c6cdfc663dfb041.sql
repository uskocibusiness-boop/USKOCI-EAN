CREATE OR REPLACE FUNCTION private.sync_need_completion(p_need_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs;
  v_completed_slots integer := 0;
  v_active_selected_slots integer := 0;
  v_effective_required integer := 0;
begin
  select * into n
    from public.needs
   where id = p_need_id
   for update;

  if not found then
    return false;
  end if;

  if n.status = 'COMPLETED' then
    return true;
  end if;

  if n.status not in ('ACTIVE','SELECTION') then
    return false;
  end if;

  select coalesce(sum(s.covered_slots), 0)::integer
    into v_completed_slots
    from public.need_selections s
    join public.agreements a on a.selection_id = s.id
   where s.need_id = p_need_id
     and s.status = 'SELECTED'
     and a.status = 'COMPLETED';

  -- When remaining search was explicitly closed, evaluate against active selected slots
  if n.remaining_search_closed_at is not null then
    select coalesce(sum(s.covered_slots), 0)::integer
      into v_active_selected_slots
      from public.need_selections s
     where s.need_id = p_need_id
       and s.status = 'SELECTED';
    v_effective_required := v_active_selected_slots;
  else
    v_effective_required := n.required_slots;
  end if;

  if v_effective_required < 1 or v_completed_slots < v_effective_required then
    return false;
  end if;

  perform set_config('uskoci.need_lifecycle', 'COMPLETE', true);

  update public.needs
     set status = 'COMPLETED',
         updated_at = statement_timestamp()
   where id = p_need_id
     and status in ('ACTIVE','SELECTION');

  return found;
end;
$function$
