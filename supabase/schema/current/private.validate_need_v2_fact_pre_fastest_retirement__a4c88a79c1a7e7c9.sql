CREATE OR REPLACE FUNCTION private.validate_need_v2_fact_pre_fastest_retirement(p_key text, p_value jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_type text;
  v_text text;
  v_num numeric;
  v_item jsonb;
  v_geo jsonb;
  v_mode text;
  v_start jsonb;
  v_end jsonb;
  v_service jsonb;
  v_waypoints jsonb;
  v_key text;
begin
  select value_type into v_type
    from private.need_fact_registry
   where fact_key=p_key and schema_version='NEED_FACT_V2';

  if not found then
    raise exception 'V2_FACT_KEY_INVALID' using errcode='22023',detail=coalesce(p_key,'NULL');
  end if;
  if p_value is null or p_value='null'::jsonb then
    raise exception 'V2_FACT_VALUE_REQUIRED' using errcode='22023',detail=p_key;
  end if;

  if v_type in ('TEXT','ENUM','TIMESTAMPTZ') then
    if jsonb_typeof(p_value)<>'string' then
      raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key;
    end if;
    v_text:=nullif(btrim(p_value#>>'{}'),'');
    if v_text is null then raise exception 'V2_FACT_VALUE_REQUIRED' using errcode='22023',detail=p_key; end if;
  elsif v_type='INTEGER' then
    if jsonb_typeof(p_value)<>'number' then raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key; end if;
    begin v_num:=(p_value#>>'{}')::numeric; exception when others then raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key; end;
    if trunc(v_num)<>v_num then raise exception 'V2_FACT_INTEGER_REQUIRED' using errcode='22023',detail=p_key; end if;
  elsif v_type='BOOLEAN' then
    if jsonb_typeof(p_value)<>'boolean' then raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key; end if;
  elsif v_type='TEXT_ARRAY' then
    if jsonb_typeof(p_value)<>'array' or jsonb_array_length(p_value)>50 then
      raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key;
    end if;
    for v_item in select value from jsonb_array_elements(p_value)
    loop
      if jsonb_typeof(v_item)<>'string'
         or coalesce(char_length(btrim(v_item#>>'{}')),0)<1
         or char_length(v_item#>>'{}')>500 then
        raise exception 'V2_FACT_ARRAY_ITEM_INVALID' using errcode='22023',detail=p_key;
      end if;
    end loop;
  elsif v_type='OBJECT' then
    if jsonb_typeof(p_value)<>'object' then raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key; end if;
  end if;

  case p_key
    when 'need.title' then
      if char_length(v_text)>140 then raise exception 'V2_TITLE_INVALID' using errcode='22023'; end if;
    when 'need.description' then
      if char_length(v_text)>6000 then raise exception 'V2_DESCRIPTION_INVALID' using errcode='22023'; end if;
    when 'need.category' then
      if char_length(v_text)>120 then raise exception 'V2_CATEGORY_INVALID' using errcode='22023'; end if;
    when 'need.price_mode' then
      if v_text not in ('FASTEST','MY_PRICE','OFFERS') then raise exception 'V2_PRICE_MODE_INVALID' using errcode='22023'; end if;
    when 'need.price_basis' then
      -- Support HOURLY alongside TOTAL and PER_PERSON
      if v_text not in ('TOTAL','PER_PERSON','HOURLY') then raise exception 'V2_PRICE_BASIS_INVALID' using errcode='22023'; end if;
    when 'need.price_rsd' then
      if v_num<1 or v_num>100000000 then raise exception 'V2_PRICE_INVALID' using errcode='22023'; end if;
    when 'need.schedule_kind' then
      if v_text not in ('FIXED_WINDOW','FLEXIBLE','REMOTE_ANYTIME','TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE') then
        raise exception 'V2_SCHEDULE_KIND_INVALID' using errcode='22023';
      end if;
    when 'need.starts_at','need.ends_at' then
      begin perform v_text::timestamptz; exception when others then raise exception 'V2_TIMESTAMP_INVALID' using errcode='22023',detail=p_key; end;
    when 'need.people_needed' then
      if v_num<1 or v_num>50 then raise exception 'V2_PEOPLE_INVALID' using errcode='22023'; end if;
    when 'need.minimum_experience_years' then
      if v_num<0 or v_num>60 then raise exception 'V2_EXPERIENCE_INVALID' using errcode='22023'; end if;
    when 'need.exact_address' then
      if char_length(v_text)>1000 then raise exception 'V2_EXACT_ADDRESS_INVALID' using errcode='22023'; end if;
    when 'need.access_notes' then
      if char_length(v_text)>2000 then raise exception 'V2_ACCESS_NOTES_INVALID' using errcode='22023'; end if;
    when 'need.task_geography' then
      v_geo:=p_value;
      for v_key in select jsonb_object_keys(v_geo)
      loop
        if v_key not in ('mode','start','end','waypoints','serviceArea') then
          raise exception 'V2_TASK_GEOGRAPHY_KEY_INVALID' using errcode='22023',detail=v_key;
        end if;
      end loop;
      v_mode:=nullif(btrim(v_geo->>'mode'),'');
      if v_mode not in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED','REMOTE') then
        raise exception 'V2_TASK_GEOGRAPHY_MODE_INVALID' using errcode='22023';
      end if;
      v_start:=coalesce(v_geo->'start','null'::jsonb);
      v_end:=coalesce(v_geo->'end','null'::jsonb);
      v_service:=coalesce(v_geo->'serviceArea','null'::jsonb);
      v_waypoints:=coalesce(v_geo->'waypoints','[]'::jsonb);
      if jsonb_typeof(v_waypoints)<>'array' or jsonb_array_length(v_waypoints)>20 then
        raise exception 'V2_TASK_GEOGRAPHY_WAYPOINTS_INVALID' using errcode='22023';
      end if;
      if not private.need_v2_location_ref_valid(v_start)
         or not private.need_v2_location_ref_valid(v_end)
         or not private.need_v2_location_ref_valid(v_service) then
        raise exception 'V2_TASK_GEOGRAPHY_LOCATION_INVALID' using errcode='22023';
      end if;
      for v_item in select value from jsonb_array_elements(v_waypoints)
      loop
        if not private.need_v2_location_ref_valid(v_item) then
          raise exception 'V2_TASK_GEOGRAPHY_LOCATION_INVALID' using errcode='22023';
        end if;
      end loop;
      if v_mode='REMOTE' and (v_start<>'null'::jsonb or v_end<>'null'::jsonb or v_service<>'null'::jsonb or jsonb_array_length(v_waypoints)>0) then
        raise exception 'V2_REMOTE_MUST_HAVE_NO_PHYSICAL_GEOGRAPHY' using errcode='22023';
      elsif v_mode='STATIONARY' and (v_start='null'::jsonb or v_end<>'null'::jsonb or v_service<>'null'::jsonb or jsonb_array_length(v_waypoints)>0) then
        raise exception 'V2_STATIONARY_GEOGRAPHY_INVALID' using errcode='22023';
      elsif v_mode='POINT_TO_POINT' and (v_start='null'::jsonb or v_end='null'::jsonb or v_service<>'null'::jsonb or jsonb_array_length(v_waypoints)>0) then
        raise exception 'V2_POINT_TO_POINT_GEOGRAPHY_INVALID' using errcode='22023';
      elsif v_mode='MULTI_STOP' and (v_start='null'::jsonb or v_service<>'null'::jsonb or (v_end='null'::jsonb and jsonb_array_length(v_waypoints)=0)) then
        raise exception 'V2_MULTI_STOP_GEOGRAPHY_INVALID' using errcode='22023';
      elsif v_mode='AREA_BASED' and (v_end<>'null'::jsonb or jsonb_array_length(v_waypoints)>0 or (v_start='null'::jsonb and v_service='null'::jsonb)) then
        raise exception 'V2_AREA_GEOGRAPHY_INVALID' using errcode='22023';
      end if;
    else null;
  end case;
end;
$function$
