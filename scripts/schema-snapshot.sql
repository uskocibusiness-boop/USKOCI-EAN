-- Read-only DEV export. Run in batches by replacing OFFSET and LIMIT literals.
-- The count must be queried in the same capture window; a changing catalog
-- fails the local complete-count check and requires a fresh capture.
SELECT n.nspname AS schema,
       p.proname AS name,
       n.nspname || '.' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')' AS identity,
       p.prokind AS kind,
       pg_get_userbyid(p.proowner) AS owner,
       p.proacl::text AS acl_raw,
       COALESCE((SELECT jsonb_agg(jsonb_build_object(
           'grantee', CASE WHEN a.grantee = 0 THEN 'PUBLIC' ELSE pg_get_userbyid(a.grantee) END,
           'grantor', pg_get_userbyid(a.grantor),
           'privilege', a.privilege_type,
           'grantable', a.is_grantable)
           ORDER BY a.grantee, a.grantor, a.privilege_type)
         FROM aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a), '[]'::jsonb) AS acl,
       pg_get_functiondef(p.oid) AS definition,
       md5(pg_get_functiondef(p.oid)) AS md5
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname IN ('public', 'private')
  AND p.prokind IN ('f', 'p', 'w')
  AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = p.oid AND d.deptype = 'e')
ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid)
LIMIT 10 OFFSET 0;
