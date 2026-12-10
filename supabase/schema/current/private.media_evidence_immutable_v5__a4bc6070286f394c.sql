CREATE OR REPLACE FUNCTION private.media_evidence_immutable_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin raise exception 'MEDIA_EVIDENCE_IMMUTABLE' using errcode='55000';end $function$
