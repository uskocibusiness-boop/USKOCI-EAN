-- The publication boundary belongs to the row, independent of clocks and replay dates.
-- The old default stays with existing rows. The second default applies on insert only.
do $apply_186$
begin
  lock table private.jobs in access exclusive mode;
  if not exists (
    select from pg_catalog.pg_proc p
    where p.oid='private.slot_cost(private.jobs,integer[])'::regprocedure
      and not p.prosecdef and p.provolatile='i'
      and encode(sha256(convert_to(replace(p.prosrc,E'\r\n',E'\n'),'UTF8')),'hex')
        ='b54f0566f5c35d28e833efdafd26bbc3e6199467480908fb95324f7ab73b1df6'
  ) then raise exception 'Unexpected private.slot_cost definition'; end if;
  alter table private.jobs add column whole_rsd_slots boolean not null default false;
  alter table private.jobs alter column whole_rsd_slots set default true;

-- Keep the same descending slot order. Change only the unit of division for eligible totals.
create or replace function private.slot_cost(j private.jobs,slot_ids integer[]) returns bigint
language sql immutable set search_path = '' as $$
  select case j.basis
    when 'TOTAL' then case
      when j.whole_rsd_slots and j.market='RS' and j.currency='RSD' and j.price_mode='MY_PRICE'
        and j.price_minor%100=0 and j.price_minor>=100*j.people
      then (select sum((j.price_minor/100/j.people+(n<=(j.price_minor/100)%j.people)::int)*100)
        from unnest(slot_ids) n)
      else (select sum(j.price_minor/j.people+(n<=j.price_minor%j.people)::int)
        from unnest(slot_ids) n)
    end
    when 'PER_PERSON' then j.price_minor*cardinality(slot_ids)
    when 'HOURLY' then j.price_minor
  end::bigint
$$;
end $apply_186$;
