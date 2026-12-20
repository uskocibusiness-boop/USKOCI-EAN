-- A direct denial of a change is not itself a change. Restrict the exception
-- to complete sentences. The common safety and privacy rules still apply.
alter function private.public_text_reason(text,text) rename to public_text_rule;

create function private.public_text_reason(value text, kind text default 'TASK')
returns text language sql immutable parallel safe set search_path = '' as $$
  select private.public_text_rule(value,
    case when kind = 'ANSWER' and private.service_key(value) ~
      '^(?:ne )?(?:nema dodatnih uslova|nema dodatnih uvjeta|nema dodatnih troskova|bez dodatnih troskova|nema promene cene|nema promjene cijene|cena se ne menja|cijena se ne mijenja|uslovi se ne menjaju|uvjeti se ne mijenjaju|no extra costs|no change in price|no new requirements)$'
    then 'QUESTION' else kind end)
$$;

revoke all on function private.public_text_reason(text,text) from public, anon, authenticated, service_role;
