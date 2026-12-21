-- Ne skraćuje rok za obostrane ili pojedinačne ocene. Zadržava provere mera i skrivenog teksta.
create or replace function private.review_public(r private.reviews) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return not r.hidden and not private.restricted('REVIEW',r.agreement_id,r.author_id) and exists(
    select from private.agreements g where g.id=r.agreement_id and g.state='DONE' and (
      g.done_at+interval '336 hours'<=now() or exists(
        select from private.reviews other where other.agreement_id=r.agreement_id and other.author_id=r.recipient_id)));
end
$$;

-- Ime i slika imaju istu proveru u jednom pozivu, bez pamćenja između redova.
create or replace function private.active_person(person_id uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  visible boolean:=not private.profile_restricted(person_id);
begin
  return (
    select jsonb_build_object('id',a.id,
      'name',case when a.status='ACTIVE' and visible then a.display_name else null end,
      'avatarId',case when a.status='ACTIVE' and visible then a.avatar_id else null end,
      'rating',r.average,'reviews',r.n)
      from private.accounts a cross join lateral (
        select count(*) n,round(avg(v.score),2) average from private.reviews v
          where v.recipient_id=a.id and private.review_public(v)
      ) r where a.id=person_id
  );
end
$$;
