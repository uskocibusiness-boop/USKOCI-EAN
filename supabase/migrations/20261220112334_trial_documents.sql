-- A preview is never a legal edition, a proof of notice, or a LIVE fallback.
-- The database owner may load sanitized, unapproved text for RS in isolation.
-- No PII, credentials, undisclosed reports, approval files or signed copies.
create domain gateway.trial_page as text check (
  char_length(value) between 32 and 100000 and value like 'NACRT ZA PROBU%'
  and translate(value,chr(10),'') !~ '[[:cntrl:]<>@]'
);

create table gateway.trial_documents (
  market text primary key check(market='RS'),
  edition text not null check(edition ~ '^rs-proba[.][0-9]+([.][0-9]+){0,4}$' and length(edition)<=64),
  notice text not null check(length(btrim(notice)) between 20 and 640 and notice !~ '[[:cntrl:]<>@]'),
  terms gateway.trial_page not null,
  privacy gateway.trial_page not null,
  ai gateway.trial_page not null,
  ranking gateway.trial_page not null,
  deletion gateway.trial_page not null,
  support gateway.trial_page not null,
  site gateway.trial_page not null
);
alter table gateway.trial_documents enable row level security;
revoke all on table gateway.trial_documents from public,anon,authenticated,service_role;

-- Reuse the public list of enabled markets. Neither function has elevated
-- privileges or access to private.legal_documents / acceptance_proofs.
create function gateway.rs_trial() returns boolean
language sql stable security invoker set search_path = '' as $$
  select public.uskoci_markets() @> '[{"id":"RS","state":"TRIAL",
    "termsVersion":"trial.1","privacyVersion":"trial.1"}]'::jsonb
$$;
revoke all on function gateway.rs_trial() from public,anon,authenticated,service_role;
grant execute on function gateway.rs_trial() to anon,authenticated;
create policy read_trial_documents on gateway.trial_documents for select to anon,authenticated
  using (market='RS' and (select gateway.rs_trial()));
grant select on table gateway.trial_documents to anon,authenticated;

create function public.uskoci_trial_documents() returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('preview',true,'language','sr-Latn','market',d.market,'edition',d.edition,
      'notice',d.notice,'terms',d.terms,'privacy',d.privacy,'ai',d.ai,'ranking',d.ranking,
      'deletion',d.deletion,'support',d.support,'site',d.site)
    from gateway.trial_documents d where d.market='RS' and gateway.rs_trial()
$$;
revoke all on function public.uskoci_trial_documents() from public,anon,authenticated,service_role;
grant execute on function public.uskoci_trial_documents() to anon,authenticated;
