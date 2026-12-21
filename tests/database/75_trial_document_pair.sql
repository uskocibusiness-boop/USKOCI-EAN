-- All test data is generated and rolled back by the contract harness.
grant execute on function pg_temp.expect(boolean,text) to anon,authenticated;
do $$
declare
  marker text:='NACRT ZA PROBU · rs-proba.2'||chr(10)||chr(10);
  note_text text:='NACRT ZA PROBU · Primer obaveštenja za probu.';
  a text:=marker||'Tekst'||chr(10)||chr(10)||'Potrebna je pomoć? kontakt@uskoci.rs.';
  b text:=marker||'Privacy'||chr(10)||chr(10)||'Write to privatnost@uskoci.rs or office@poverenik.rs.';
  alt text:=marker||'Test'||chr(10)||chr(10)||'Other trial document.';
  resp jsonb;
  bad text;
begin
  perform pg_temp.expect(not has_function_privilege('service_role','public.uskoci_preview_pair(text)','execute')
      and not (select prosecdef from pg_proc where oid='public.uskoci_preview_pair(text)'::regprocedure),
    'trial pair has no privileged access');
  update private.markets set state='TRIAL',terms_version='trial.1',privacy_version='trial.1' where id='RS';
  insert into gateway.trial_documents(market,edition,notice,terms,privacy,ai,ranking,deletion,support,site,site_version)
    values ('RS','rs-proba.2',note_text,a,b,alt,alt,alt,alt,alt,'1.1')
    on conflict(market) do update set edition=excluded.edition,notice=excluded.notice,terms=a,privacy=b,
      english_edition=null,english_terms=null,english_privacy=null,english_notice=null,site_version='1.1';
  perform pg_temp.expect(public.uskoci_preview_pair('en') is null,'no unrequested language fallback');
  foreach bad in array array[' example@example.org',' kontakt@uskoci.rs.example',' akontakt@uskoci.rs',' <a>'] loop
    begin
      update gateway.trial_documents set terms=a||bad;
      raise exception 'private address or HTML accepted';
    exception when check_violation then null; end;
  end loop;
  begin
    update gateway.trial_documents set english_terms=a;
    raise exception 'partial translation';
  exception when check_violation then null; end;
  update gateway.trial_documents set english_terms=alt,english_privacy=b,english_edition=edition,english_notice=note_text;
  begin
    update gateway.trial_documents set english_edition='rs-proba.3';
    raise exception 'mixed editions';
  exception when check_violation then null; end;
  set local role anon;
  resp:=public.uskoci_preview_pair('sr-Latn');
  perform pg_temp.expect(resp->>'terms'=a and resp->>'privacy'=b and resp->>'version'='1.1'
    and resp->>'language'='sr-Latn' and not (resp ?| array['site','deletion','ranking','ai','support','termsHash','privacySeen'])
    and public.uskoci_preview_pair('en')->>'terms'=alt
    and public.uskoci_preview_pair('other') is null
    and public.uskoci_documents('RS','sr-Latn') is null,
    'plain text and two documents only');
  perform pg_temp.expect(position('@' in public.uskoci_trial_documents()::text)=0,
    'installed build continues to open the preview');
  reset role;
  set local role authenticated;
  perform pg_temp.expect(public.uskoci_preview_pair('sr-Latn')=resp,'identical after sign-in');
  reset role;
  update private.markets set state='CLOSED' where id='RS';
  set local role anon;
  perform pg_temp.expect(public.uskoci_preview_pair('sr-Latn') is null and public.uskoci_preview_pair('en') is null,
    'closed market cannot show preview');
  reset role;
end $$;
