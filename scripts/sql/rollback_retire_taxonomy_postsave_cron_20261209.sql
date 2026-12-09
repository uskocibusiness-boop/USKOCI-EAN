-- Rollback: vraća Cron sa doslovnom prethodnom komandom (posle ponovnog postavljanja Edge funkcije iz git-a).
BEGIN;
DO $pre$ BEGIN
 IF EXISTS(SELECT 1 FROM cron.job WHERE jobname='uskoci_taxonomy_postsave_tick_dev') THEN RAISE EXCEPTION 'POSTSAVE_CRON_ALREADY_SCHEDULED'; END IF;
END $pre$;
SELECT cron.schedule('uskoci_taxonomy_postsave_tick_dev','* * * * *','
 SELECT net.http_post(
  url := (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name=''uskoci_edge_base_url'')||''/functions/v1/uskoci-taxonomy-postsave-worker'',
  headers := jsonb_build_object(''Content-Type'',''application/json'',''apikey'',
    (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name=''uskoci_edge_worker_key'')),
  body := ''{}''::jsonb,
  timeout_milliseconds := 26000
 ) AS request_id
 WHERE EXISTS(SELECT 1 FROM private.work_taxonomy_review_outbox_control_v1 WHERE singleton AND enabled);
 ');
DO $post$ BEGIN
 IF (SELECT md5(command) FROM cron.job WHERE jobname='uskoci_taxonomy_postsave_tick_dev') IS DISTINCT FROM 'b1e89b08b31a550f0ccce47ddcf3cb08' THEN RAISE EXCEPTION 'POSTSAVE_CRON_ROLLBACK_MISMATCH'; END IF;
END $post$;
COMMIT;
