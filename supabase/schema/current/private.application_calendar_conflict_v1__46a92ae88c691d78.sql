CREATE OR REPLACE FUNCTION private.application_calendar_conflict_v1(p_response_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r record; s timestamptz; e timestamptz;
begin
 select a.worker_profile_id,a.status,a.submitted_against_need_revision,v.need_revision,v.proposed_start_at,v.proposed_end_at,
 n.revision,n.status as need_status,n.schedule_kind,n.starts_at,n.ends_at
 into r from public.marketplace_responses a
 join public.needs n on n.id=a.need_id
 join public.marketplace_response_versions v on v.response_id=a.id and v.version=a.current_version
 where a.id=p_response_id;
 if not found or r.status not in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
 or r.need_status not in ('PUBLISHED','SELECTION')
 or r.submitted_against_need_revision is distinct from r.revision or r.need_revision is distinct from r.revision then return false; end if;
 s:=coalesce(r.proposed_start_at,case when r.schedule_kind='FIXED_WINDOW' then r.starts_at end);
 e:=coalesce(r.proposed_end_at,case when r.schedule_kind='FIXED_WINDOW' then r.ends_at end);
 -- Match the selection writer's point probe for legacy start-only tasks; never invent a duration.
 if r.schedule_kind='FIXED_WINDOW' and r.ends_at is null and r.proposed_start_at is null and r.proposed_end_at is null
 and s is not null and isfinite(s) then e:=s+interval '1 microsecond'; end if;
 if (r.proposed_start_at is null)<>(r.proposed_end_at is null)
 or s is null or e is null or not isfinite(s) or not isfinite(e) or s>=e or e<=statement_timestamp() then return false; end if;
 return private.worker_calendar_conflict(r.worker_profile_id,s,e,null);
end;
$function$
