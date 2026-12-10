CREATE OR REPLACE FUNCTION private.agreement_messages_v1_view(v jsonb, schema_name text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select (v - 'messages') || jsonb_build_object('schema', schema_name, 'messages', (
    select coalesce(jsonb_agg(case when m->>'kind' = 'VOICE'
        then (m - 'voice') || jsonb_build_object('kind', 'TEXT', 'body', 'Glasovna poruka. Ažuriraj aplikaciju da je poslušaš.')
        else m - 'voice' end order by o), '[]'::jsonb)
    from jsonb_array_elements(v->'messages') with ordinality t(m, o)));$function$
