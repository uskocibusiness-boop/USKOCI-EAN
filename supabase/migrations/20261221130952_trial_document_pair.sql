-- A reader for the two in-app documents only. A public website contact may
-- appear verbatim. Never allow markup, control codes or private mailboxes.
alter domain gateway.trial_page drop constraint trial_page_check;
alter domain gateway.trial_page add constraint trial_page_check check (
  char_length(value) between 32 and 100000 and value like 'NACRT ZA PROBU%'
  and translate(value,chr(10),'') !~ '[[:cntrl:]<>]'
  and regexp_replace(value,
    '(^|[[:space:](])((kontakt|privatnost)@uskoci[.]rs|office@poverenik[.]rs)(?=$|[[:space:],;)]|[.]([[:space:]]|$))',
    '\1','g') !~ '@'
);

-- The original single-row trial edition stays the sole switch. Its optional
-- translation is read only when it belongs to exactly the same edition.
alter table gateway.trial_documents
  add column site_version text check (site_version ~ '^[0-9]{1,3}[.][0-9]{1,3}$'),
  add column english_edition text,
  add column english_notice text check (length(btrim(english_notice)) between 20 and 640 and english_notice !~ '[[:cntrl:]<>@]'),
  add column english_terms gateway.trial_page,
  add column english_privacy gateway.trial_page,
  add constraint paired_translation check (
    num_nonnulls(english_edition,english_notice,english_terms,english_privacy)=0 or
    (num_nonnulls(english_edition,english_notice,english_terms,english_privacy)=4 and
      english_edition=edition and
      starts_with(english_terms,'NACRT ZA PROBU · '||edition||chr(10)||chr(10)) and
      starts_with(english_privacy,'NACRT ZA PROBU · '||edition||chr(10)||chr(10)))
  );

create function public.uskoci_preview_pair(language text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('preview',true,'language',$1,'market',d.market,
    'edition',d.edition,'version',d.site_version,
    'notice',case when $1='en' then d.english_notice else d.notice end,
    'terms',case when $1='en' then d.english_terms else d.terms end,
    'privacy',case when $1='en' then d.english_privacy else d.privacy end)
  from gateway.trial_documents d
  where d.market='RS' and gateway.rs_trial()
    and ($1='sr-Latn' or ($1='en' and d.english_edition=d.edition))
    and starts_with(d.terms,'NACRT ZA PROBU · '||d.edition||chr(10)||chr(10))
    and starts_with(d.privacy,'NACRT ZA PROBU · '||d.edition||chr(10)||chr(10))
$$;
revoke all on function public.uskoci_preview_pair(text) from public,anon,authenticated,service_role;
grant execute on function public.uskoci_preview_pair(text) to anon,authenticated;

-- Existing Android builds reject every @ sign. Only that legacy projection
-- spells these public addresses out. The new reader returns the source text.
create or replace function public.uskoci_trial_documents() returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('preview',true,'language','sr-Latn','market',d.market,'edition',d.edition,
      'notice',d.notice,'terms',replace(d.terms,'@',' [at] '),'privacy',replace(d.privacy,'@',' [at] '),
      'ai',replace(d.ai,'@',' [at] '),'ranking',replace(d.ranking,'@',' [at] '),
      'deletion',replace(d.deletion,'@',' [at] '),'support',replace(d.support,'@',' [at] '),
      'site',replace(d.site,'@',' [at] '))
    from gateway.trial_documents d where d.market='RS' and gateway.rs_trial()
$$;
