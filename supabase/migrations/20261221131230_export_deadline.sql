-- start_export already takes the earlier of the original JWT and session deadlines.
-- Impose a ceiling even for longer-lived tokens. A later refresh cannot extend a snapshot.
create function private.limit_export_deadline() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.expires_at is not null then
    new.expires_at := least(new.expires_at, new.created_at + interval '168 hours');
    if tg_op = 'UPDATE' then
      new.expires_at := least(new.expires_at, old.expires_at);
    end if;
  end if;
  return new;
end $$;

revoke all on function private.limit_export_deadline() from public, anon, authenticated, service_role;
create trigger limit_export_deadline
  before insert or update of created_at, expires_at on private.account_exports
  for each row execute function private.limit_export_deadline();

-- Only shorten outliers. Existing expiry checks and housekeeping share the same timestamp.
update private.account_exports
set expires_at = created_at + interval '168 hours'
where expires_at > created_at + interval '168 hours';
