-- Lab-only parity with hosted Supabase (GoTrue/Storage API create these on DEV).
create or replace function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claim', true), ''), nullif(current_setting('request.jwt.claims', true), ''))::jsonb $$;
grant execute on function auth.jwt() to public;
alter table storage.buckets add column if not exists public boolean default false, add column if not exists avif_autodetection boolean default false,
 add column if not exists file_size_limit bigint, add column if not exists allowed_mime_types text[], add column if not exists owner_id text;
