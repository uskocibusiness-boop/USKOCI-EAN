-- Let the signed-in owner request closure before completing setup or accepting documents.
-- Preserve the existing signature, authorization, queue, and grants.
create or replace function gateway.uskoci_commit(op text,body jsonb,request_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  actor uuid:=private.uid();
  rid uuid:=request_id;
  digest bytea;
  saved private.receipts;
  answer jsonb;
  unfinished boolean:=false;
  selected_market text;
  selected_language private.ui_language;
begin
  if op is null or length(op)>64 or rid is null or jsonb_typeof(body) is distinct from 'object'
    or octet_length(body::text)>65536 then perform private.fail('INVALID_INPUT'); end if;
  if op='account.close' then
    perform pg_advisory_xact_lock(hashtextextended(actor::text,477));
    if body ? 'unfinished' then
      -- The form identifies a market and UI language, never a person or acceptance.
      if (body-'market'-'language') is distinct from '{"confirm":true,"unfinished":true}'::jsonb
        then perform private.fail('CONFIRM_REQUIRED'); end if;
      if jsonb_typeof(body->'market') is distinct from 'string'
        or jsonb_typeof(body->'language') is distinct from 'string'
        then perform private.fail('INVALID_INPUT'); end if;
      selected_language:=body->>'language';
      select m.id into selected_market from private.markets m where m.id=body->>'market' for key share;
      if not found then perform private.fail('INVALID_INPUT'); end if;
      if actor is distinct from private.uid() then perform private.fail('SESSION_EXPIRED'); end if;
      if private.closing(actor) then return private.close_account(actor,'{"confirm":true}'); end if;
      -- Never turn a stale setup screen into a request against a completed profile.
      if exists(select from private.accounts a where a.id=actor)
        then perform private.fail('ACCOUNT_CHANGED'); end if;
      unfinished:=true;
    elsif private.closing(actor) then return private.close_account(actor,body);
    end if;
  elsif op='account.accept' then
    perform private.account_guard(actor);
    if private.closing(actor) then perform private.fail('ACCOUNT_REQUIRED'); end if;
    if exists(select from private.accounts a where a.id=actor and a.status<>'ACTIVE')
      then perform private.fail('ACCOUNT_CHANGED'); end if;
    perform private.verify_acceptance(body);
  end if;
  if op in ('account.export','account.close') then
    if not unfinished then perform private.require_rights(actor); end if;
  elsif op<>'account.accept' then perform private.check_account(actor); end if;
  digest:=extensions.digest(body::text,'sha256');
  perform pg_advisory_xact_lock(hashtextextended(actor::text||rid::text,0));
  select * into saved from private.receipts r where r.user_id=actor and r.request_id=rid;
  if found then
    if saved.operation<>op or saved.fingerprint<>digest then perform private.fail('REQUEST_REUSED'); end if;
    return saved.result;
  end if;
  perform private.throttle(actor,'writes',90,60);
  if unfinished then
    -- Only a technical CLOSING record. No active profile, acceptance or preferences.
    insert into private.accounts(id,display_name,market,language,status)
      values(actor,'Korisnik',selected_market,selected_language,'CLOSING') on conflict(id) do nothing;
    if not found then perform private.fail('ACCOUNT_CHANGED'); end if;
    insert into private.account_closures(user_id) values(actor);
    perform private.scrub_account(actor);
    perform private.signal(actor,'account');
    answer:=private.close_account(actor,'{"confirm":true}');
  else
    answer:=private.write_domain(actor,op,body);
  end if;
  insert into private.receipts(user_id,request_id,operation,fingerprint,result) values(actor,rid,op,digest,answer);
  return answer;
exception when data_exception or not_null_violation or check_violation then
  perform private.fail('INVALID_INPUT');
end $$;
