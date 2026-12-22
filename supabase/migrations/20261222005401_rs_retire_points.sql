-- Keep the already displayed public map position. Repeating approximate()
-- on this result would move it a second time. NULL exact points are valid
-- only for retired locations, without the note or precise address.
alter table private.job_points add column archived_point extensions.geography(Point,4326),
  alter column exact_point drop not null,
  add constraint precise_or_retired check (
    (exact_point is not null and archived_point is null) or
    (exact_point is null and archived_point is not null and note is null and private_label is null)
  );

-- Pending on first entry into a terminal state, postponed during a hold,
-- then scheduled once for the end of the basic task record. No per-read writes.
alter table private.jobs add column point_review_at timestamptz default '-infinity';
create index rs_due_locations on private.jobs(point_review_at,id)
  where market='RS' and mode='ON_SITE' and state in ('EXPIRED','FINISHED','CANCELLED')
    and point_review_at is not null;

CREATE OR REPLACE FUNCTION private.job_locations(jid uuid, allow_exact boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
  return (
    select coalesce(jsonb_agg(jsonb_build_object('placeId',p.place_id,'name',coalesce(p.locality,c.name))
      || case when p.locality is not null then jsonb_build_object('city',p.locality,'area',p.area)
           else '{}'::jsonb end
      || case when allow_exact and p.exact_point is not null then private.geo_json(p.exact_point)||jsonb_build_object('note',p.note)
           || case when p.private_label is not null then jsonb_build_object('privateLabel',p.private_label)
                   else '{}'::jsonb end
         else private.geo_json(coalesce(p.archived_point,private.approximate(p.exact_point))) end order by p.position),'[]'::jsonb)
    from private.job_points p join private.places c on c.id=p.place_id where p.job_id=jid and (allow_exact is not true or p.exact_point is not null)
  );
end
$function$;

create function private.prune_locations(batch_size integer default 10) returns jsonb
language plpgsql set search_path='' set lock_timeout='50ms' as $$
declare
  cap integer:=greatest(0,least(coalesce(batch_size,0),40));
  j private.jobs; d private.drafts; ended timestamptz; retire_at timestamptz;
  at_time timestamptz:=transaction_timestamp();
  has_agreements boolean; removed int:=0; generalized int:=0; deferred int:=0; changed int;
begin
  for j in select x.* from private.jobs x where x.market='RS' and x.mode='ON_SITE'
     and x.state in ('EXPIRED','FINISHED','CANCELLED') and x.point_review_at<=at_time
     order by x.point_review_at,x.id limit cap for update skip locked
  loop
    begin
      select * into d from private.drafts where id=j.draft_id and owner_id=j.owner_id
        and kind='NEED' and market='RS' and stage in ('PUBLISHED','DELETED')
        and (result_id is null or result_id=j.id) for update nowait;
      if not found then raise lock_not_available; end if;

      has_agreements:=exists(select from private.agreements g where g.job_id=j.id);
      if has_agreements then
        ended:=private.rs_job_end(j);
        retire_at:=private.rs_year_after(private.rs_year_after(private.rs_year_after(ended)));
      else
        ended:=case when j.state='EXPIRED' then j.closes_at when j.state='CANCELLED' then j.changed_at end;
        retire_at:=ended+interval '720 hours';
      end if;
      if ended is null or ended>clock_timestamp() or not isfinite(ended)
        or private.rs_evidence('TASK',j.id) or private.rs_collaboration_hold(j.id,null)
        or exists(select from private.support_turn_links l join private.support_cases c on c.id=l.case_id
               where l.draft_id=d.id and (c.status<>'CLOSED' or c.target_excerpt is not null or cardinality(c.material_ids)>0))
      then
        update private.jobs set point_review_at=at_time+interval '1 hour' where id=j.id;
        deferred:=deferred+1;
        continue;
      end if;

      if retire_at<=at_time then
        delete from private.job_points where job_id=j.id;
        get diagnostics changed=row_count;
      else
        update private.job_points p set archived_point=private.approximate(p.exact_point),
          exact_point=null,private_label=null,note=null where p.job_id=j.id and p.exact_point is not null;
        get diagnostics changed=row_count;
      end if;
      if d.points<>'[]' or d.point_hints<>'[]' or d.facts ?| array['locations','locationChange','afterMap','mapRequest'] then
        update private.drafts set points='[]',point_hints='[]',
          facts=facts-array['locations','locationChange','afterMap','mapRequest'],version=version+1
          where id=d.id;
      end if;
      update private.jobs set point_review_at=case when retire_at>at_time then retire_at end
        where id=j.id;
      if retire_at<=at_time then removed:=removed+changed;
      else generalized:=generalized+changed; end if;
    exception when lock_not_available then
      update private.jobs set point_review_at=at_time+interval '1 minute' where id=j.id;
      deferred:=deferred+1;
    end;
  end loop;
  return jsonb_build_object('generalized',generalized,'removed',removed,'deferred',deferred);
end $$;
revoke all on function private.prune_locations(integer) from public,anon,authenticated,service_role;
