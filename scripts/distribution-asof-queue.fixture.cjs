'use strict';
const {fixture:contextFixture,NEED,OWNER,id,read,current,preimages}=require('./distribution-asof-context.fixture.cjs');
async function fixture(){
 const db=await contextFixture();
 try{
  await db.exec(`CREATE SCHEMA auth;
   CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS $$SELECT coalesce(current_setting('request.jwt.claim.role',true),'authenticated')$$;
   CREATE OR REPLACE FUNCTION private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT false$$;
   CREATE TABLE private.dispatch_schedule(need_id uuid PRIMARY KEY,next_run_at timestamptz,updated_at timestamptz DEFAULT statement_timestamp());
   CREATE TABLE private.marketplace_config(key text PRIMARY KEY,value jsonb);
   INSERT INTO private.marketplace_config VALUES('match_v1_dispatch','{"validMinutes":1440,"workerNotifyPerTransaction":50}');
   CREATE TABLE public.need_selections(need_id uuid,status text,covered_slots integer);
   CREATE TABLE public.dispatch_rounds(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),need_id uuid,need_revision integer,round_no integer,urgency text,
    batch_size integer,target_responses integer,candidate_limit_used integer,budget_source text,status text,deadline_at timestamptz,stop_reason text);
   ALTER TABLE public.opportunity_deliveries ALTER COLUMN id SET DEFAULT gen_random_uuid(),ADD COLUMN worker_profile_id uuid,
    ADD COLUMN dispatch_round_id uuid,ADD COLUMN match_score numeric,ADD COLUMN score_components jsonb,ADD COLUMN reason_codes text[],
    ADD COLUMN status text,ADD COLUMN expires_at timestamptz,ADD COLUMN created_at timestamptz DEFAULT statement_timestamp();
   CREATE UNIQUE INDEX fixture_delivery_dedupe ON public.opportunity_deliveries(worker_account_id,need_id,need_revision);
   ALTER TABLE public.worker_match_preferences ADD COLUMN timezone text DEFAULT 'Europe/Belgrade';
   ALTER TABLE public.app_profiles ADD COLUMN rating_worker numeric;
   CREATE FUNCTION private.account_reputation(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '{"averageRating":4.5}'::jsonb$$;
   CREATE TABLE private.fixture_events(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),recipient uuid,need_id uuid,dedupe text UNIQUE,payload jsonb);
   CREATE TABLE private.fixture_transport(fail boolean NOT NULL);
   INSERT INTO private.fixture_transport VALUES(false);
   CREATE FUNCTION private.emit_event(p_recipient uuid,p_role text,p_event_type text,p_entity_type text,p_entity_id uuid,
    p_entity_version integer,p_title text,p_body text,p_dedupe_key text,p_urgency text,p_payload jsonb,p_expires_at timestamptz)
   RETURNS uuid LANGUAGE plpgsql AS $$DECLARE result uuid;BEGIN
    IF (SELECT fail FROM private.fixture_transport) THEN RAISE EXCEPTION 'FIXTURE_TRANSPORT_FAILED'; END IF;
    INSERT INTO private.fixture_events(recipient,need_id,dedupe,payload) VALUES(p_recipient,p_entity_id,p_dedupe_key,p_payload)
     ON CONFLICT(dedupe) DO NOTHING RETURNING id INTO result;RETURN result;END$$;
   UPDATE public.needs SET status='DRAFT';`);
  for(const name of ['match_detail_without_calendar','match_detail'])await db.exec(preimages.find(f=>f.name===name).definition.trim().replace(/;$/,'')+';');
  await db.exec(current('private.match_detail_for_calendar_interval'));await db.exec(current('private.worker_need_match_v1'));
  await db.exec(preimages.find(f=>f.name==='enqueue_on_need_change').definition.trim().replace(/;$/,'')+';');
  await db.exec(`CREATE TRIGGER needs_enqueue_dispatch AFTER INSERT OR UPDATE OF status,revision ON public.needs FOR EACH ROW EXECUTE FUNCTION private.enqueue_on_need_change();`);
  await db.exec(read('asof-orchestration.sql'));
  return db;
 }catch(error){await db.close();throw error;}
}
const publish=db=>db.query("UPDATE public.needs SET status='PUBLISHED',published_at=statement_timestamp() WHERE id=$1",[NEED]);
const wave=async db=>(await db.query('SELECT private.dispatch_next_wave($1) value',[NEED])).rows[0].value;
module.exports={fixture,publish,wave,NEED,OWNER,id};
