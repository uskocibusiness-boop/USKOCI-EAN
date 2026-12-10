CREATE OR REPLACE FUNCTION private.wake_push_worker()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_base text;
  v_key text;
  v_transaction text := pg_current_xact_id()::text;
begin
  -- One best-effort wake per top-level transaction, even for many insert statements.
  -- Transaction-local state rolls back with a savepoint/transaction; it never owns a job.
  if current_setting('uskoci.push_wake_transaction', true) = v_transaction then
    return;
  end if;
  perform set_config('uskoci.push_wake_transaction', v_transaction, true);
  begin
    select s.decrypted_secret into v_base from vault.decrypted_secrets s where s.name='uskoci_edge_base_url';
    select s.decrypted_secret into v_key from vault.decrypted_secrets s where s.name='uskoci_edge_worker_key';
    if v_base is null or v_base !~ '^(https://[a-z0-9]{20}[.]supabase[.]co|http://supabase_kong_[a-z0-9_-]+:8000)$' then
      raise warning 'USKOCI_PUSH_WAKE_NOT_CONFIGURED BASE_URL';
      return;
    end if;
    if v_key is null or length(v_key) not between 16 and 4096 or v_key !~ '^[A-Za-z0-9._~-]+$' then
      raise warning 'USKOCI_PUSH_WAKE_NOT_CONFIGURED WORKER_KEY';
      return;
    end if;
    perform net.http_post(
      url := v_base || '/functions/v1/uskoci-push-transport',
      body := '{"action":"tick"}'::jsonb,
      headers := jsonb_build_object('Content-Type','application/json','apikey',v_key),
      -- Same outer transport deadline as recovery Cron; Edge still owns its 50s cap.
      timeout_milliseconds := 60000
    );
  exception when others then
    -- Never expose SQLERRM, URL, headers or provider payloads in logs.
    -- Keep the durable event; the next recovery Cron still handles it.
    raise warning 'USKOCI_PUSH_WAKE_FAILED SQLSTATE=%', SQLSTATE;
  end;
end;
$function$
