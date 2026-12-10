CREATE OR REPLACE FUNCTION private.materialize_resolved_location(nid uuid, cid uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; s public.need_sensitive; f public.ai_structured_facts; geo jsonb; val jsonb; rec jsonb;
  exact_point jsonb; anchor jsonb; had_resolved boolean;
begin
  select * into n from public.needs where id=nid and requester_account_id=auth.uid() for update;
  if not found or n.status<>'DRAFT' or exists(select 1 from public.agreements where need_id=nid)
    or exists(select 1 from public.need_selections where need_id=nid) then raise exception 'LOCATION_REVIEW_NOT_EDITABLE' using errcode='42501'; end if;
  perform 1 from public.ai_conversations where id=cid and account_id=auth.uid() and status='OPEN' for update;
  if not found then raise exception 'LOCATION_REVIEW_NOT_FOUND' using errcode='42501'; end if;
  select * into s from public.need_sensitive where need_id=nid;
  had_resolved:=s.resolved_location is not null;
  select public_topology into geo from public.need_geography where need_id=nid;
  select * into f from public.ai_structured_facts where conversation_id=cid and fact_key='need.resolved_location' and superseded_at is null;
  if found then
    if f.status<>'CONFIRMED' or f.source<>'EXPLICIT_USER_ANSWER' or f.confirmed_by_user_id is distinct from auth.uid() or f.confirmed_at is null then
      raise exception 'LOCATION_CONFIRMATION_REQUIRED' using errcode='22023'; end if;
    val:=private.normalize_resolved_location(f.fact_value,n.task_country_code,geo,nullif(btrim(s.exact_address),''));
    rec:=jsonb_build_object('value',val,'confirmedByAccountId',f.confirmed_by_user_id,'confirmedAt',f.confirmed_at);
    if private.resolved_location_record_valid(rec,n.task_country_code,geo,s.exact_address,n.requester_account_id) is distinct from true then
      raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    select p into exact_point from jsonb_array_elements(val->'points') p where p->>'slot'='start';
    select p into anchor from jsonb_array_elements(val->'points') p
      where p->>'slot'=case when geo->>'mode'='AREA_BASED' and geo ? 'serviceArea' then 'serviceArea' else 'start' end;
  end if;
  if rec is not null or had_resolved or (geo->>'mode'='REMOTE' and s.need_id is not null) then
    insert into public.need_sensitive(need_id,exact_address,access_notes,exact_lat,exact_lng,resolved_location)
    values(nid,coalesce(s.exact_address,''),coalesce(s.access_notes,''),
      (exact_point->>'latitudeE6')::numeric/1000000,(exact_point->>'longitudeE6')::numeric/1000000,rec)
    on conflict(need_id) do update set resolved_location=excluded.resolved_location,exact_lat=excluded.exact_lat,exact_lng=excluded.exact_lng,updated_at=statement_timestamp();
    update public.needs set approximate_lat=round(round((anchor->>'latitudeE6')::numeric/2000)/500,3),
      approximate_lng=round(round((anchor->>'longitudeE6')::numeric/2000)/500,3) where id=nid;
  end if;
end;
$function$
