CREATE OR REPLACE FUNCTION private.my_application_state(p_raw_status text, p_submitted_revision integer, p_current_revision integer, p_need_status text, p_has_agreement boolean)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case
    when p_has_agreement or p_raw_status = 'SELECTED' then 'SELECTED'
    when p_raw_status = 'WITHDRAWN' then 'WITHDRAWN'
    when p_raw_status in ('STALE','STALE_REVIEW_REQUIRED')
         or p_submitted_revision is distinct from p_current_revision then 'STALE_REVIEW_REQUIRED'
    when p_raw_status in ('NOT_SELECTED','EXPIRED')
         or p_need_status not in ('PUBLISHED','SELECTION') then 'CLOSED'
    when p_raw_status = 'VIEWED' then 'VIEWED'
    when p_raw_status = 'SHORTLISTED' then 'SHORTLISTED'
    when p_raw_status in ('SUBMITTED','DELIVERED') then 'SUBMITTED'
    else 'CLOSED'
  end
$function$
