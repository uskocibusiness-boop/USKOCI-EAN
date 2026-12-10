CREATE OR REPLACE FUNCTION private.guard_ai_proposal_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid := auth.uid();
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  -- Internal RPCs bypass all checks
  if current_setting('uskoci.ai_mutation', true) is not null then
    return new;
  end if;

  -- Ownership check
  if new.account_id is distinct from uid then
    raise exception using errcode='42501', message='PROPOSAL_NOT_OWNED_BY_CALLER';
  end if;

  -- Immutable content fields
  if new.action_kind is distinct from old.action_kind then
    raise exception using errcode='42501', message='PROPOSAL_ACTION_KIND_IMMUTABLE';
  end if;
  if new.payload is distinct from old.payload then
    raise exception using errcode='42501', message='PROPOSAL_PAYLOAD_IMMUTABLE';
  end if;
  if new.conversation_id is distinct from old.conversation_id then
    raise exception using errcode='42501', message='PROPOSAL_CONVERSATION_IMMUTABLE';
  end if;

  -- Status transition enforcement
  if new.status is distinct from old.status then
    if not (
      (old.status = 'PROPOSED' and new.status in ('CONFIRMED','REJECTED'))
    ) then
      raise exception using errcode='22023',
        message='INVALID_PROPOSAL_STATUS_TRANSITION',
        detail = old.status || ' -> ' || new.status;
    end if;

    -- Server-derive decision timestamp
    new.decided_at := statement_timestamp();
  end if;

  -- Reject fabrication: cannot set decided_at without transitioning status
  if new.status = old.status then
    if new.decided_at is distinct from old.decided_at then
      raise exception using errcode='42501',
        message='DECIDED_AT_REQUIRES_STATUS_TRANSITION';
    end if;
  end if;

  return new;
end;
$function$
