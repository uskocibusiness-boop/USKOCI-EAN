-- Standalone transactional test, run as postgres in the disposable local stack.
begin;
update private.markets set state='TRIAL',terms_version='trial.1',privacy_version='trial.1'
  where id='RS' and state<>'LIVE';
insert into auth.users(id,email_confirmed_at) values
  ('b1111111-1111-4444-a111-111111111111',now()),('b2222222-2222-4444-a222-222222222222',now());
insert into auth.sessions(id,user_id,created_at) values
  ('b1111111-1111-4444-b111-111111111111','b1111111-1111-4444-a111-111111111111',now()),
  ('b2222222-2222-4444-b222-222222222222','b2222222-2222-4444-a222-222222222222',now());
set local role anon;
do $$
begin
  assert jsonb_array_length(public.uskoci_markets())>0;
  assert not has_function_privilege('public.uskoci_read(text,jsonb)','execute');
  assert not has_schema_privilege('private','usage');
end $$;
set local role authenticated;
set local "request.jwt.claims" = '{"role":"authenticated","sub":"b1111111-1111-4444-a111-111111111111","session_id":"b1111111-1111-4444-b111-111111111111"}';
do $$
declare
  consent jsonb:='{"name":"Željko Đurić","market":"RS","adult":true,"agreed":true,"language":"sr-Latn","termsVersion":"trial.1","privacyVersion":"trial.1"}';
  stamp uuid:=gen_random_uuid();
  rename_id uuid:=gen_random_uuid();
  first_result jsonb;
begin
  assert not has_schema_privilege('private','usage');
  assert not (public.uskoci_read('account.self')->>'ready')::boolean;
  begin
    perform public.uskoci_commit('account.accept',consent-'adult',stamp);
    raise exception 'Missing age check';
  exception when sqlstate 'P0001' then assert sqlerrm='CONSENT_REQUIRED'; end;
  begin
    perform public.uskoci_commit('account.accept',consent||'{"termsVersion":"older"}',stamp);
    raise exception 'Outdated agreement accepted';
  exception when sqlstate 'P0001' then assert sqlerrm='CONSENT_REQUIRED'; end;
  perform public.uskoci_commit('account.accept',consent,stamp);
  assert (public.uskoci_read('account.self')->>'ready')::boolean;
  first_result:=public.uskoci_commit('account.rename','{"name":"Љуба Симић","version":1}',rename_id);
  assert first_result=public.uskoci_commit('account.rename','{"name":"Љуба Симић","version":1}',rename_id);
  assert public.uskoci_read('account.self')#>>'{profile,name}'='Љуба Симић';
  assert (select count(*) from public.changes where revision=2)=1;
  begin
    perform public.uskoci_commit('account.rename','{"name":"Other","version":1}',rename_id);
    raise exception 'Different body on replay';
  exception when sqlstate 'P0001' then assert sqlerrm='REQUEST_REUSED'; end;
  begin
    perform public.uskoci_commit('account.rename','{"name":"Other","version":1}',gen_random_uuid());
    raise exception 'Stale profile';
  exception when sqlstate 'P0001' then assert sqlerrm='STALE'; end;
end $$;
set local "request.jwt.claims" = '{"role":"authenticated","sub":"b2222222-2222-4444-a222-222222222222","session_id":"b2222222-2222-4444-b222-222222222222"}';
do $$
begin
  assert not exists(select from public.changes);
  assert (public.uskoci_read('account.self','{"userId":"b1111111-1111-4444-a111-111111111111"}')->'profile')='null'::jsonb;
end $$;
reset role;
delete from auth.sessions where id='b2222222-2222-4444-b222-222222222222';
set local role authenticated;
do $$
begin
  perform public.uskoci_read('account.self');
  raise exception 'Session already revoked';
exception when sqlstate 'P0001' then assert sqlerrm='SESSION_EXPIRED'; end $$;
rollback;
