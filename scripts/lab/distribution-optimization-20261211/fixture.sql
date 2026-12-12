-- Local parity fixture. Geometry leaves are controlled rectangles; this is not
-- native PostGIS or concurrency proof. All old/new matcher/time bodies are real.
CREATE SCHEMA private;CREATE SCHEMA extensions;
CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role;
CREATE TABLE public.needs(id uuid PRIMARY KEY,requester_account_id uuid,execution_location_mode text,
 verified_identity_required boolean DEFAULT false,published_at timestamptz,revision integer,
 starts_at timestamptz,ends_at timestamptz,schedule_kind text,task_timezone text,
 task_country_code text,approximate_city text,approximate_lat numeric,approximate_lng numeric);
CREATE TABLE public.app_profiles(id uuid PRIMARY KEY,account_id uuid,kind text,profile_status text,
 radius_km integer,worker_dispatch_eligible_since timestamptz,rating_worker numeric);
CREATE TABLE public.worker_match_preferences(worker_profile_id uuid PRIMARY KEY,proactive_notifications boolean,
 timezone text,approximate_lat numeric,approximate_lng numeric);
CREATE TABLE public.marketplace_responses(id uuid,need_id uuid,worker_account_id uuid,status text,
 created_at timestamptz,submitted_against_need_revision integer,response_kind text);
CREATE TABLE public.opportunity_deliveries(worker_account_id uuid,need_id uuid,need_revision integer,created_at timestamptz DEFAULT now());
CREATE TABLE public.need_sensitive(need_id uuid PRIMARY KEY,resolved_location jsonb);
CREATE TABLE private.worker_ai_saves(account_id uuid,review_id uuid,created_at timestamptz);
CREATE TABLE private.worker_ai_reviews(id uuid PRIMARY KEY,account_id uuid,envelope jsonb);
CREATE TABLE private.account_blocks(blocker_account_id uuid,blocked_account_id uuid,active boolean);
CREATE TABLE private.account_lineage_v5(account_id uuid PRIMARY KEY,lineage text);
CREATE TABLE private.worker_calendar_events(id uuid,agreement_id uuid,worker_profile_id uuid,state text,starts_at timestamptz,ends_at timestamptz);
CREATE TABLE private.locality_boundaries_v1(source_ref text,country_code text,boundary jsonb);
CREATE TABLE private.rs_district_boundary(code text,geom jsonb);
CREATE TABLE private.fixture_taxonomy(account_id uuid PRIMARY KEY,on_tier text,remote_tier text);
CREATE FUNCTION extensions.ST_MakePoint(double precision,double precision) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$SELECT jsonb_build_array($1,$2)$$;
CREATE FUNCTION extensions.ST_SetSRID(jsonb,integer) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$SELECT $1$$;
CREATE FUNCTION extensions.ST_Covers(jsonb,jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
 SELECT ($2->>0)::numeric BETWEEN ($1->>0)::numeric AND($1->>2)::numeric
  AND ($2->>1)::numeric BETWEEN ($1->>1)::numeric AND($1->>3)::numeric$$;
CREATE FUNCTION private.taxonomy_scope_fit_v2(uuid,uuid,text) RETURNS text LANGUAGE sql STABLE AS $$
 SELECT CASE $3 WHEN 'ON_SITE' THEN on_tier ELSE remote_tier END FROM private.fixture_taxonomy WHERE account_id=$2$$;
CREATE FUNCTION private.taxonomy_scope_fit_batch_v2(uuid,uuid[],text)
 RETURNS TABLE(worker_account_id uuid,tier text) LANGUAGE sql STABLE AS $$
 SELECT account_id,CASE $3 WHEN 'ON_SITE' THEN on_tier ELSE remote_tier END
 FROM private.fixture_taxonomy WHERE $2 IS NULL OR account_id=ANY($2)$$;
