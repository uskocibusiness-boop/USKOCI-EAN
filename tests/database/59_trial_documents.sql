-- Only synthetic previews. The local contract harness always rolls this back.
grant execute on function pg_temp.expect(boolean,text) to anon,authenticated;
do $$
declare
  body text:='NACRT ZA PROBU' || chr(10) || 'Synthetic, non-binding preview only.';
  response jsonb;
begin
  perform pg_temp.expect(not has_table_privilege('anon','gateway.trial_documents','insert')
    and not has_table_privilege('authenticated','gateway.trial_documents','update')
    and not has_table_privilege('authenticated','gateway.trial_documents','delete')
    and not has_table_privilege('service_role','gateway.trial_documents','select')
    and not has_function_privilege('service_role','public.uskoci_trial_documents()','execute')
    and (select relrowsecurity from pg_class where oid='gateway.trial_documents'::regclass)
    and not (select prosecdef from pg_proc where oid='public.uskoci_trial_documents()'::regprocedure),
    'read-only RLS preview without definer privileges');

  update private.markets set state='TRIAL',terms_version='trial.1',privacy_version='trial.1' where id='RS';
  insert into gateway.trial_documents (market,edition,notice,terms,privacy,ai,ranking,deletion,support,site)
    values ('RS','rs-proba.1','Short synthetic trial notice.',body,body,body,body,body,body,body)
    on conflict(market) do update set edition=excluded.edition,notice=excluded.notice,terms=excluded.terms,
      privacy=excluded.privacy,ai=excluded.ai,ranking=excluded.ranking,deletion=excluded.deletion,
      support=excluded.support,site=excluded.site;
  begin
    update gateway.trial_documents set edition='trial.1' where market='RS';
    raise exception 'preview version overlaps a consent version';
  exception when check_violation then null; end;
  begin
    update gateway.trial_documents set privacy=body||'<html>' where market='RS';
    raise exception 'unexpected markup in preview';
  exception when check_violation then null; end;
  begin
    update gateway.trial_documents set terms='A signed document would be inappropriate here.' where market='RS';
    raise exception 'missing draft label';
  exception when check_violation then null; end;

  set local role anon;
  response:=public.uskoci_trial_documents();
  perform pg_temp.expect(response @> '{"market":"RS","language":"sr-Latn","preview":true,"edition":"rs-proba.1"}'
    and response->>'terms'=body and response->>'privacy'=body and response->>'deletion'=body
    and not (response ?| array['termsHash','privacyHash','privacySeen','review_id'])
    and public.uskoci_documents('RS','sr-Latn') is null,'separate public preview before signup');
  reset role;
  set local role authenticated;
  perform pg_temp.expect(response=public.uskoci_trial_documents(),'identical copy in settings');
  reset role;

  update private.markets set privacy_version='invalid' where id='RS';
  set local role anon;
  perform pg_temp.expect(public.uskoci_trial_documents() is null,'wrong trial edition');
  reset role;
  update private.markets set state='CLOSED',privacy_version='trial.1' where id='RS';
  set local role authenticated;
  perform pg_temp.expect(public.uskoci_trial_documents() is null
    and not exists(select from gateway.trial_documents),'market withdrawal hides direct preview access');
  reset role;
  update private.markets set state='LIVE',terms_version='release',privacy_version='release' where id='RS';
  set local role anon;
  perform pg_temp.expect(public.uskoci_trial_documents() is null
    and not exists(select from gateway.trial_documents),'no trial fallback for a live market');
  reset role;
end $$;
