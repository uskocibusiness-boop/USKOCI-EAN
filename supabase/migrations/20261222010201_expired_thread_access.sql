-- Enforce the same eligibility boundary during a multi-page sweep.
create or replace function private.can_chat(actor uuid,t private.threads,writing boolean) returns boolean
language plpgsql stable set search_path = '' as $$
declare j private.jobs; a private.applications; g private.agreements; members integer;
begin
  if t.id is null or actor is null or writing is null then return false; end if;
  select * into j from private.jobs where id=t.job_id;
  if not found then return false; end if;
  if t.application_id is not null then
    select * into a from private.applications where id=t.application_id and job_id=t.job_id;
    if not found then return false; end if;
    if actor not in (j.owner_id,a.worker_id) or private.contact_restricted(j.owner_id,a.worker_id) then return false; end if;
    if not writing then
      -- Private agreements age separately, including a departure while others work on.
      -- No additional lookup on a new exchange, a still-pending application or a write.
      if (a.state='SELECTED' and t.last_at<=transaction_timestamp()-interval '8760 hours')
        or (a.state in ('WITHDRAWN','DECLINED','EXPIRED') and j.state in ('FINISHED','CANCELLED','EXPIRED')
          and t.last_at<=transaction_timestamp()-interval '720 hours') then
        return not private.rs_thread_due(t,j);
      end if;
      return true;
    end if;
    if not private.allowed(a.worker_id) or not private.allowed(j.owner_id) then return false; end if;
    if a.state='PENDING' then
      return private.is_open(j) and (actor=j.owner_id or t.last_position>0);
    end if;
    return exists(select from private.agreements x where x.application_id=a.id and x.state not in ('CANCELLED','DONE'));
  end if;
  if actor<>j.owner_id then
    select * into g from private.agreements x where x.job_id=j.id and x.worker_id=actor;
    if not found or g.state='CANCELLED' or private.contact_restricted(actor,j.owner_id) or (writing and g.state='DONE')
      then return false; end if;
  end if;
  if not writing and t.last_position>0 then
    if j.state in ('FINISHED','CANCELLED','EXPIRED') and t.last_at<=transaction_timestamp()-interval '8760 hours' then
      return not private.rs_thread_due(t,j);
    end if;
    return true;
  end if;
  if not private.allowed(j.owner_id) then return false; end if;
  select count(*) into members from private.agreements x where x.job_id=j.id and x.state not in ('CANCELLED','DONE')
    and private.allowed(x.worker_id) and not private.contact_restricted(x.worker_id,j.owner_id);
  return members>=2;
end $$;
