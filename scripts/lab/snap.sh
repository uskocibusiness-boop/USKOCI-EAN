#!/bin/bash
# snap.sh <out.json> : export lab schema metadata (labx excluded) plus catalog rows
S=${LAB_DIR:?set LAB_DIR to a work directory}
docker cp $(dirname "$0")/labx_export.sql uskoci-lab:/tmp/labx.sql
docker exec -e PGPASSWORD=lab uskoci-lab psql -q -U supabase_admin -h localhost -d postgres -f /tmp/labx.sql >/dev/null 2>&1 || true
docker exec -e PGPASSWORD=lab uskoci-lab psql -At -U supabase_admin -h localhost -d postgres -c "select labx.schema_export()||jsonb_build_object('catalog',(select jsonb_agg(to_jsonb(c) order by id) from private.work_taxonomy_categories c),'catalog_modes',(select jsonb_agg(to_jsonb(m) order by category_id,execution_scope) from private.work_taxonomy_category_modes m),'control',(select to_jsonb(c) from private.work_taxonomy_control c))" > "$1"
