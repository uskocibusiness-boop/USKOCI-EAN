-- Realtime evaluates several subscriptions for the same change in a
-- single transaction. A socket can outlive its session. Deny that socket
-- all rows without aborting the other devices' visibility checks. Keep
-- the strict session error for all application RPCs.
create or replace function gateway.live_user() returns uuid
language plpgsql stable security definer set search_path = '' as $$
begin
  return private.uid();
exception when raise_exception then
  if sqlerrm='SESSION_EXPIRED' then return null; end if;
  raise;
end $$;
