-- Each card on a page asks these four questions. Keep the same STABLE,
-- invoker-only SELECTs, including redaction and the default coarse location.
-- A static PL/pgSQL expression reuses its query plan within the connection.
-- No account, permission, coordinate or result is cached across statements.

create or replace function private.market_peer_hidden(person_id uuid) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select exists(select from private.accounts a where a.id=$1 and a.status<>'ACTIVE')
  );
end
$$;

create or replace function private.active_person(person_id uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  return (
    select jsonb_build_object('id',a.id,
      'name',case when a.status='ACTIVE' and not private.profile_restricted(a.id) then a.display_name else null end,
      'avatarId',case when a.status='ACTIVE' and not private.profile_restricted(a.id) then a.avatar_id else null end,
      'rating',r.average,'reviews',r.n)
      from private.accounts a cross join lateral (
        select count(*) n,round(avg(v.score),2) average from private.reviews v
          where v.recipient_id=a.id and private.review_public(v)
      ) r where a.id=person_id
  );
end
$$;

create or replace function private.person(person_id uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  return (
    select case when private.market_peer_hidden($1) then jsonb_build_object(
      'id',null,'name',null,'avatarId',null,'rating',null,'reviews',0) else private.active_person($1) end
  );
end
$$;

create or replace function private.job_locations(jid uuid,allow_exact boolean default false) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  return (
    select coalesce(jsonb_agg(jsonb_build_object('placeId',p.place_id,'name',coalesce(p.locality,c.name))
      || case when p.locality is not null then jsonb_build_object('city',p.locality,'area',p.area)
           else '{}'::jsonb end
      || case when allow_exact then private.geo_json(p.exact_point)||jsonb_build_object('note',p.note)
           || case when p.private_label is not null then jsonb_build_object('privateLabel',p.private_label)
                   else '{}'::jsonb end
         else private.geo_json(private.approximate(p.exact_point)) end order by p.position),'[]'::jsonb)
    from private.job_points p join private.places c on c.id=p.place_id where p.job_id=jid
  );
end
$$;
