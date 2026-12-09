#!/bin/bash
# Rebuild the DEV-schema lab from scratch: schema (no rows) + reference rows + lab parity fixups.
set -euo pipefail
S=${LAB_DIR:?set LAB_DIR to a work directory}; DSN=postgresql://supabase_admin:lab@localhost:54329/postgres
docker rm -f uskoci-lab >/dev/null 2>&1 || true
docker run -d --name uskoci-lab -e POSTGRES_PASSWORD=lab -p 54329:5432 public.ecr.aws/supabase/postgres:17.6.1.054 >/dev/null
for i in $(seq 1 90); do docker exec -e PGPASSWORD=lab uskoci-lab psql -U supabase_admin -h localhost -d postgres -Atc "select 1" >/dev/null 2>&1 && break; sleep 2; done
sleep 3
docker cp $(dirname "$0")/lab_fixups.sql uskoci-lab:/tmp/fix.sql; docker cp $(dirname "$0")/rls_private.sql uskoci-lab:/tmp/rls.sql
docker exec -e PGPASSWORD=lab uskoci-lab psql -q -v ON_ERROR_STOP=1 -U supabase_admin -h localhost -d postgres -f /tmp/fix.sql
docker exec -e PGPASSWORD=lab uskoci-lab psql -q -v ON_ERROR_STOP=1 -U supabase_admin -h localhost -d postgres -f /tmp/rls.sql
python3 -I $(dirname "$0")/lab_load.py $S/lab/dev_schema.json $DSN | head -1
python3 -I $(dirname "$0")/load_ref.py $S/lab/dev_reference.json $DSN | wc -l
