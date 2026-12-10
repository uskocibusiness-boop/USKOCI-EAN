CREATE OR REPLACE FUNCTION private.inbox_signal_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  begin
    perform realtime.send('{}'::jsonb, 'changed', 'inbox:' || new.recipient_user_id::text, true);
  exception when others then
    null; -- A hint that cannot be sent is caught up on the next focus or foreground read.
  end;
  return null;
end
$function$
