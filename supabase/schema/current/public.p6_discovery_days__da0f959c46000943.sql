CREATE OR REPLACE FUNCTION public.p6_discovery_days(kind text, starts timestamp with time zone, ends timestamp with time zone, zone text, anchor_at timestamp with time zone)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare first_day text; last_day text; today date; instant timestamptz; local_time timestamp; z text:=coalesce(zone,'UTC');
begin
 if starts is not null and isfinite(starts) then
  first_day:=to_char(date_trunc('milliseconds',starts) at time zone z,'YYYY-MM-DD');
 end if;
 if ends is not null and isfinite(ends) then
  instant:=date_trunc('milliseconds',ends); local_time:=instant at time zone z;
  if to_char(local_time,'HH24:MI:SS')='00:00:00' then instant:=instant-interval '1 millisecond'; end if;
  last_day:=to_char(instant at time zone z,'YYYY-MM-DD');
 end if;
 if first_day is not null then return array[first_day,case when last_day>=first_day then last_day when kind='FIXED_WINDOW' then first_day else '9999-12-31' end]; end if;
 if last_day is not null then return case when kind='FIXED_WINDOW' then null else array['0000-01-01',last_day] end; end if;
 today:=(anchor_at at time zone z)::date;
 return case kind
  when 'TODAY_FLEXIBLE' then array[today::text,today::text]
  when 'TOMORROW_FLEXIBLE' then array[(today+1)::text,(today+1)::text]
  when 'WEEK_FLEXIBLE' then array[today::text,(today+(7-extract(isodow from today)::integer))::text]
  when 'FLEXIBLE' then array['0000-01-01','9999-12-31']
  when 'REMOTE_ANYTIME' then array['0000-01-01','9999-12-31'] else null end;
exception when invalid_parameter_value or datetime_field_overflow then return null;
end $function$
