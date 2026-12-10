CREATE OR REPLACE FUNCTION private.mutual_cancel_settle_v1(p_agreement_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare m private.agreement_mutual_cancellations_v1; v text;
begin
  select * into m from private.agreement_mutual_cancellations_v1 where agreement_id = p_agreement_id and status = 'PENDING' for update;
  if not found then return; end if;
  v := private.mutual_cancel_effective_status_v1(m);
  if v <> 'PENDING' then
    update private.agreement_mutual_cancellations_v1 set status = v, responded_at = statement_timestamp() where id = m.id;
  end if;
end
$function$
