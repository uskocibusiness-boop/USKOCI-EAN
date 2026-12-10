CREATE OR REPLACE FUNCTION private.mutual_cancel_receipt_v1(m private.agreement_mutual_cancellations_v1, p_uid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object('schema', 'MUTUAL_CANCEL_V1', 'proposalId', m.id, 'agreementId', m.agreement_id,
    'agreementVersion', m.agreement_version, 'status', private.mutual_cancel_effective_status_v1(m),
    'proposedByMe', m.proposer_account_id = p_uid, 'createdAt', m.created_at, 'expiresAt', m.expires_at,
    'respondedAt', m.responded_at,
    -- The proposer's note, as long as their own message still carries it (a closure replaces a closing sender's text).
    'note', (select nullif(substr(msg.body, char_length(x.prefix) + 1), '')
               from public.agreement_messages msg, (select 'Predlažem sporazumni prekid Dogovora. Napomena: '::text as prefix) x
              where msg.id = m.message_id and left(msg.body, char_length(x.prefix)) = x.prefix));
$function$
