-- Canonical cancellation clock only. This does not admit cancelled Agreements
-- to any periodic deletion rule; that policy interpretation remains separate.
ALTER TABLE public.agreement_execution
 ADD COLUMN cancelled_at timestamptz,
 ADD COLUMN cancelled_at_source text,
 ADD CONSTRAINT agreement_execution_cancelled_clock_check CHECK (
  (cancelled_at IS NULL AND cancelled_at_source IS NULL)
  OR (cancelled_at IS NOT NULL AND isfinite(cancelled_at) AND state='CANCELLED'
   AND cancelled_at_source IN('SERVER_TRANSITION','MATCHED_EVENT','MATCHED_MUTUAL_RECEIPT')));

-- Historical clocks require exact surviving canonical server evidence. There is
-- no updated_at fallback, observation-time backdating, or manufactured receipt.
WITH evidence AS (
 SELECT x.agreement_id,e.created_at AS at,'MATCHED_EVENT'::text AS source
 FROM public.agreement_execution x JOIN public.agreements a ON a.id=x.agreement_id
 JOIN public.user_activity_events e ON e.entity_id=a.id AND e.entity_type='AGREEMENT'
  AND e.event_type='AGREEMENT_CANCELLED' AND e.entity_version=a.current_version
  AND e.dedupe_key='agreement-cancelled:'||a.id::text
  AND e.recipient_user_id IN(a.requester_account_id,a.worker_account_id)
 WHERE a.status='CANCELLED' AND x.state='CANCELLED' AND x.agreement_version=a.current_version
  AND isfinite(e.created_at) AND e.created_at>=a.created_at AND e.created_at<=statement_timestamp()
 UNION ALL
 SELECT x.agreement_id,m.responded_at,'MATCHED_MUTUAL_RECEIPT'
 FROM public.agreement_execution x JOIN public.agreements a ON a.id=x.agreement_id
 JOIN private.agreement_mutual_cancellations_v1 m ON m.agreement_id=a.id AND m.agreement_version=a.current_version
  AND m.status='ACCEPTED' AND m.proposer_account_id IN(a.requester_account_id,a.worker_account_id)
  AND m.responder_account_id IN(a.requester_account_id,a.worker_account_id) AND m.proposer_account_id<>m.responder_account_id
 WHERE a.status='CANCELLED' AND x.state='CANCELLED' AND x.agreement_version=a.current_version
  AND m.responded_at IS NOT NULL AND isfinite(m.responded_at) AND m.responded_at>=m.created_at
  AND m.responded_at>=a.created_at AND m.responded_at<=statement_timestamp()
), exact AS (
 SELECT agreement_id,min(at) at,CASE WHEN bool_or(source='MATCHED_EVENT') THEN 'MATCHED_EVENT' ELSE 'MATCHED_MUTUAL_RECEIPT' END source
 FROM evidence GROUP BY agreement_id HAVING count(DISTINCT at)=1
  AND count(*) FILTER(WHERE source='MATCHED_EVENT')<=1 AND count(*) FILTER(WHERE source='MATCHED_MUTUAL_RECEIPT')<=1
)
UPDATE public.agreement_execution x SET cancelled_at=e.at,cancelled_at_source=e.source
 FROM exact e WHERE x.agreement_id=e.agreement_id AND x.cancelled_at IS NULL;

CREATE OR REPLACE FUNCTION private.agreement_execution_cancelled_clock_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.cancelled_at IS NOT NULL OR NEW.cancelled_at_source IS NOT NULL OR NEW.state='CANCELLED' THEN
   RAISE EXCEPTION 'AGREEMENT_CANCELLATION_CLOCK_INVALID' USING ERRCODE='55000';END IF;
  RETURN NEW;
 END IF;
 IF OLD.state='CANCELLED' AND NEW.state IS DISTINCT FROM OLD.state THEN
  RAISE EXCEPTION 'AGREEMENT_CANCELLATION_CLOCK_IMMUTABLE' USING ERRCODE='55000';END IF;
 IF OLD.cancelled_at IS NOT NULL THEN
  IF (NEW.agreement_id,NEW.agreement_version,NEW.cancelled_at,NEW.cancelled_at_source)
    IS DISTINCT FROM(OLD.agreement_id,OLD.agreement_version,OLD.cancelled_at,OLD.cancelled_at_source) THEN
   RAISE EXCEPTION 'AGREEMENT_CANCELLATION_CLOCK_IMMUTABLE' USING ERRCODE='55000';END IF;
  RETURN NEW;
 END IF;
 IF NEW.cancelled_at IS NOT NULL OR NEW.cancelled_at_source IS NOT NULL THEN
  RAISE EXCEPTION 'AGREEMENT_CANCELLATION_CLOCK_INVALID' USING ERRCODE='55000';END IF;
 IF OLD.state<>'CANCELLED' AND NEW.state='CANCELLED' THEN
  IF NOT EXISTS(SELECT 1 FROM public.agreements a WHERE a.id=NEW.agreement_id AND a.status='CANCELLED'
   AND a.current_version=NEW.agreement_version) THEN
   RAISE EXCEPTION 'AGREEMENT_CANCELLATION_CLOCK_INVALID' USING ERRCODE='55000';END IF;
  NEW.cancelled_at:=statement_timestamp();NEW.cancelled_at_source:='SERVER_TRANSITION';
 END IF;
 RETURN NEW;
END $function$;
REVOKE ALL ON FUNCTION private.agreement_execution_cancelled_clock_v1() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.agreement_execution_cancelled_clock_v1() TO postgres;
CREATE TRIGGER agreement_execution_cancelled_clock_v1 BEFORE INSERT OR UPDATE ON public.agreement_execution
 FOR EACH ROW EXECUTE FUNCTION private.agreement_execution_cancelled_clock_v1();
