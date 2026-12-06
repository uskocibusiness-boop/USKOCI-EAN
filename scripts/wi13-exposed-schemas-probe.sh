#!/usr/bin/env bash
# WI-13: read-only probe of which schemas the hosted Data API exposes. No writes, no user data.
# Usage: SUPABASE_URL=https://<ref>.supabase.co SUPABASE_PUBLISHABLE_KEY=sb_publishable_... bash scripts/wi13-exposed-schemas-probe.sh
# Expected: every non-public schema -> 406 PGRST106 "Only the following schemas are exposed: public, graphql_public";
# a private function name on the public path -> 404 PGRST202; OpenAPI root with a publishable key -> 401.
set -u
: "${SUPABASE_URL:?}" "${SUPABASE_PUBLISHABLE_KEY:?}"
K="$SUPABASE_PUBLISHABLE_KEY"; U="$SUPABASE_URL"
for sc in private rls_private auth storage extensions; do
  printf '%-12s ' "$sc"; curl -s -w ' HTTP %{http_code}\n' -X POST -H "apikey: $K" -H 'Content-Type: application/json' -H "Content-Profile: $sc" "$U/rest/v1/rpc/x" -d '{}' | head -c 200; echo
done
printf '%-12s ' 'private-fn'; curl -s -o /dev/null -w 'HTTP %{http_code}\n' -X POST -H "apikey: $K" -H 'Content-Type: application/json' "$U/rest/v1/rpc/closure_blockers_v5" -d '{"a":"00000000-0000-4000-8000-000000000001"}'
printf '%-12s ' 'openapi'; curl -s -o /dev/null -w 'HTTP %{http_code}\n' -H "apikey: $K" "$U/rest/v1/"
printf '%-12s ' 'graphql'; curl -s -w ' HTTP %{http_code}\n' -X POST -H "apikey: $K" -H 'Content-Type: application/json' "$U/graphql/v1" -d '{"query":"{ __typename }"}' | head -c 200; echo
