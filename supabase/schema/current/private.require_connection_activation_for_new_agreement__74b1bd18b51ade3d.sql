CREATE OR REPLACE FUNCTION private.require_connection_activation_for_new_agreement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  s public.need_selections%rowtype;
  a private.connection_activations%rowtype;
  p private.connection_policy_versions%rowtype;
begin
  select * into s from public.need_selections where id = new.selection_id;
  if not found then
    raise exception 'CONNECTION_ACTIVATION_REQUIRED' using errcode='23514', detail='selection_missing';
  end if;

  select * into a from private.connection_activations where agreement_id = new.id;
  if not found then
    raise exception 'CONNECTION_ACTIVATION_REQUIRED' using errcode='23514', detail='activation_missing';
  end if;

  select * into p
    from private.connection_policy_versions
   where policy_key=a.policy_key and version=a.policy_version;
  if not found then
    raise exception 'CONNECTION_ACTIVATION_REQUIRED' using errcode='23514', detail='policy_missing';
  end if;

  if a.requester_account_id <> new.requester_account_id
     or a.beneficiary_account_id <> new.requester_account_id
     or a.need_id <> new.need_id
     or a.selection_id <> new.selection_id
     or a.response_id <> new.selected_response_id
     or a.worker_account_id <> new.worker_account_id
     or a.worker_profile_id <> new.worker_profile_id
     or a.units <> s.covered_slots
     or a.activation_reason <> 'SELECTION'
     or a.platform_cost_rsd <> 0
     or a.state <> 'SATISFIED'
     or p.beneficiary_role <> 'REQUESTER'
     or p.activation_reason <> 'SELECTION'
     or p.charge_mode <> 'PROMOTIONAL_FREE'
     or p.unit_basis <> 'HEADCOUNT'
     or p.platform_cost_rsd <> 0
     or a.policy_snapshot <> p.policy_snapshot then
    raise exception 'CONNECTION_ACTIVATION_REQUIRED' using errcode='23514', detail='activation_binding_mismatch';
  end if;

  return null;
end;
$function$
