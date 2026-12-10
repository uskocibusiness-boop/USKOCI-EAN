CREATE OR REPLACE FUNCTION private.validate_need_v2_fact_pre_location(p_key text, p_value jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if p_key='need.price_mode'
     and jsonb_typeof(p_value)='string'
     and p_value#>>'{}'='FASTEST' then
    raise exception 'V2_PRICE_MODE_RETIRED'
      using errcode='22023', detail='FASTEST';
  end if;

  perform private.validate_need_v2_fact_pre_fastest_retirement(p_key,p_value);
end
$function$
