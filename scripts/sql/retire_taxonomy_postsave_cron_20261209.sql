-- 09.12.2026 — ROOT MASTER (Dopuna 2/3): povlačenje V1 post-save worker-a na DEV-u.
-- V2 Save/potvrda upisuju katalog i povezivanje sinhrono; okidač taxonomy_queue_review_after_save_v1 izlazi
-- odmah za V2 pregled i kada postoji ROOT katalog, pa outbox ne dobija nove redove. Cron je svakog minuta
-- pozivao Edge koji je 7 dana vraćao samo nule. Ovaj paket gasi Cron; Edge funkcija se briše posebno.
-- SQL outbox/batch tabele i funkcije ostaju (istorijski podaci i closure/erasure digesti ih navode).
BEGIN;
DO $pre$ BEGIN
 IF (SELECT md5(command) FROM cron.job WHERE jobname='uskoci_taxonomy_postsave_tick_dev') IS DISTINCT FROM 'b1e89b08b31a550f0ccce47ddcf3cb08'
  OR (SELECT schedule FROM cron.job WHERE jobname='uskoci_taxonomy_postsave_tick_dev') IS DISTINCT FROM '* * * * *'
 THEN RAISE EXCEPTION 'POSTSAVE_CRON_PREIMAGE_MISMATCH'; END IF;
END $pre$;
SELECT cron.unschedule('uskoci_taxonomy_postsave_tick_dev');
DO $post$ BEGIN
 IF EXISTS(SELECT 1 FROM cron.job WHERE jobname='uskoci_taxonomy_postsave_tick_dev') THEN RAISE EXCEPTION 'POSTSAVE_CRON_POSTIMAGE_MISMATCH'; END IF;
END $post$;
COMMIT;
