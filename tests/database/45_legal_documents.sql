-- Synthetic editions only, always inside the transaction from scripts/local/contracts.py.
create function pg_temp.as_member(member_id uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member_id,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;
create function pg_temp.refuse(op text,body jsonb,code text,write_op boolean default false)
returns void language plpgsql as $$
begin
  if write_op then perform public.uskoci_commit(op,body,gen_random_uuid());
  else perform public.uskoci_read(op,body); end if;
  raise exception 'Unexpected grant for %',op;
exception when raise_exception then if sqlerrm<>code then raise; end if;
end $$;
grant execute on function pg_temp.expect(boolean,text),pg_temp.as_member(uuid,uuid),
  pg_temp.refuse(text,jsonb,text,boolean) to authenticated;

do $$
declare
  actor uuid:=gen_random_uuid(); guest uuid:=gen_random_uuid();
  sid uuid:=gen_random_uuid(); second uuid:=gen_random_uuid(); first_request uuid:=gen_random_uuid();
  docs jsonb; next_docs jsonb; receipt jsonb; confirmation jsonb; history jsonb; copy jsonb; ref jsonb;
  fields jsonb:='{"name":"Ana","language":"sl","market":"SI","adult":true,"agreed":true}';
begin
  if has_table_privilege('anon','private.legal_documents','select')
    or has_table_privilege('authenticated','private.acceptance_proofs','select')
    or has_table_privilege('service_role','private.legal_documents','update')
    or has_function_privilege('anon','private.document_text(text,text,text,text)','execute')
    or not has_function_privilege('anon','public.uskoci_documents(text,text)','execute')
    then raise exception 'Unexpected document grants'; end if;
  insert into auth.users(id,email_confirmed_at) values(actor,now()),(guest,now());
  insert into auth.sessions(id,user_id) values(sid,actor),(second,guest);
  update private.markets set state='LIVE',terms_version='sample-1',privacy_version='sample-1' where id='SI';
  perform pg_temp.expect(not (public.uskoci_markets() @> '[{"id":"SI"}]'::jsonb),'a missing pair excludes a live market');
  insert into private.legal_documents(market,language,kind,version,review_id,content,notice)
    values ('SI','sl','TERMS','sample-1',gen_random_uuid(),'Sample terms A',null),
           ('SI','en','TERMS','sample-1',gen_random_uuid(),'Unpaired English text',null),
           ('SI','sl','PRIVACY','sample-1',gen_random_uuid(),'Sample privacy A','Sample notice A'),
           ('SI','sl','PRIVACY','sample-2',gen_random_uuid(),'Sample privacy B','Sample notice B');
  begin
    update private.legal_documents set content='Changed' where market='SI' and language='sl' and kind='TERMS';
    raise exception 'Edited an existing version';
  exception when raise_exception then if sqlerrm<>'DOCUMENT_IMMUTABLE' then raise; end if; end;
  begin
    delete from private.legal_documents where market='SI';
    raise exception 'Removed a historical version';
  exception when raise_exception then if sqlerrm<>'DOCUMENT_IMMUTABLE' then raise; end if; end;

  set local role anon;
  docs:=public.uskoci_documents('SI','sl');
  if (docs->>'privacy'='Sample privacy A' and docs->>'notice'='Sample notice A'
      and docs->>'terms'='Sample terms A' and length(docs->>'privacyHash')=64 and not docs?'review_id'
      and public.uskoci_documents('SI','en') is null and public.uskoci_documents('RS','sr-Latn') is null
      and public.uskoci_markets() @> '[{"id":"SI","documentLanguages":["sl"]}]'::jsonb
      and public.uskoci_markets()::text not like '%Sample%') is not true then raise exception 'Unexpected public fields'; end if;
  reset role;
  perform pg_temp.as_member(actor,sid);
  set local role authenticated;
  confirmation:=fields||(docs-'terms'-'privacy'-'notice')||'{"privacySeen":true}';
  perform pg_temp.refuse('account.accept',confirmation-'privacySeen','CONSENT_REQUIRED',true);
  perform pg_temp.refuse('account.accept',confirmation||'{"privacySeen":false}','CONSENT_REQUIRED',true);
  perform pg_temp.refuse('account.accept',confirmation||'{"adult":false}','CONSENT_REQUIRED',true);
  perform pg_temp.refuse('account.accept',confirmation||'{"agreed":false}','CONSENT_REQUIRED',true);
  perform pg_temp.refuse('account.accept',confirmation||'{"language":"en"}','CONSENT_REQUIRED',true);
  perform pg_temp.refuse('account.accept',confirmation||'{"termsHash":"wrong"}','CONSENT_REQUIRED',true);
  perform pg_temp.refuse('account.accept',confirmation-'privacyHash','CONSENT_REQUIRED',true);
  receipt:=public.uskoci_commit('account.accept',confirmation,first_request);
  perform pg_temp.expect(public.uskoci_commit('account.accept',confirmation,first_request)=receipt,
    'acceptance receipt retry');
  perform pg_temp.expect(public.uskoci_read('account.self')->>'ready'='true','verified pair activates one account');
  history:=public.uskoci_read('account.acceptances');
  perform pg_temp.expect(jsonb_array_length(history)=1 and history#>>'{0,privacyNotifiedAt}' is not null
    and history#>>'{0,confirmedAdult}'='true' and history#>>'{0,termsAccepted}'='true'
    and history#>>'{0,privacyHash}'=docs->>'privacyHash' and history#>>'{0,termsHash}'=docs->>'termsHash',
    'independent adult confirmation, terms and privacy notice evidence');
  ref:=docs-'terms'-'privacy'-'notice'-'termsHash'-'privacyHash';
  perform pg_temp.expect(public.uskoci_read('account.documents',ref)=docs,'recover own exact copy');
  perform public.uskoci_commit('account.language','{"language":"en","version":1}',gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('account.self')#>>'{profile,language}'='en'
    and public.uskoci_read('account.acceptances')=history,'changing UI language does not alter historical proof');
  reset role;

  update private.markets set privacy_version='sample-2' where id='SI';
  set local role authenticated;
  next_docs:=public.uskoci_documents('SI','sl');
  perform pg_temp.expect(public.uskoci_read('account.self')->>'ready'='false'
    and next_docs->>'privacy'='Sample privacy B' and public.uskoci_read('account.documents',ref)=docs,
    'new edition requires an informed return, prior copy still accessible');
  perform pg_temp.refuse('account.accept',confirmation,'CONSENT_REQUIRED',true);
  begin
    perform public.uskoci_commit('account.accept',confirmation,first_request);
    raise exception 'Stale acceptance receipt authorized new terms';
  exception when raise_exception then if sqlerrm<>'CONSENT_REQUIRED' then raise; end if; end;
  perform pg_temp.refuse('messages.list','{}','ACCOUNT_REQUIRED');
  copy:=public.uskoci_commit('account.export','{"confirm":true}',gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('account.page',copy)::text like '%'||(docs->>'privacyHash')||'%',
    'export includes evidence while current terms are pending');
  confirmation:=fields||(next_docs-'terms'-'privacy'-'notice')||'{"privacySeen":true}';
  perform public.uskoci_commit('account.accept',confirmation,gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('account.self')->>'ready'='true'
    and jsonb_array_length(public.uskoci_read('account.acceptances'))=2,'reacceptance preserves the first edition');

  perform pg_temp.as_member(guest,second);
  perform public.uskoci_commit('account.accept',fields||'{"market":"RS","language":"sr-Latn",
    "termsVersion":"trial.1","privacyVersion":"trial.1"}',gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('account.self')->>'ready'='true'
    and not (public.uskoci_read('account.acceptances')->0 ? 'privacyNotifiedAt'),'legacy trial has no invented notice');
  perform pg_temp.refuse('account.documents',ref,'UNAVAILABLE');
  perform pg_temp.refuse('account.page',copy,'UNAVAILABLE');
  reset role;
  update private.legal_documents set withdrawn_at=clock_timestamp()
    where market='SI' and version='sample-2' and kind='PRIVACY';
  perform pg_temp.as_member(actor,sid);
  set local role authenticated;
  perform pg_temp.expect(public.uskoci_documents('SI','sl') is null and public.uskoci_read('account.self')->>'ready'='false',
    'withdrawal immediately disables the pair');
  perform pg_temp.refuse('account.accept',confirmation,'CONSENT_REQUIRED',true);
  perform pg_temp.refuse('account.documents',ref||'{"privacyVersion":"sample-2"}','UNAVAILABLE');
  reset role;
end $$;
