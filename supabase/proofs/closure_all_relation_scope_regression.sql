-- Read-only inventory and scope/patch preflight. Does not authorize or execute deletion.
DO $test$
DECLARE rn text;scope text;n bigint;a uuid:=gen_random_uuid();g uuid:=gen_random_uuid();
BEGIN
 FOREACH rn IN ARRAY private.closure_redaction_relations_v5() LOOP
 scope:=private.closure_redaction_scope_v5(rn);
 IF scope IS NULL OR to_regclass(rn) IS NULL THEN RAISE EXCEPTION 'MISSING_SCOPE %',rn;END IF;
 EXECUTE format('select count(*) from %s t where (%s)',rn::regclass,scope) INTO n USING a;
 IF n<>0 THEN RAISE EXCEPTION 'UNEXPECTED_FOREIGN_SCOPE %',rn;END IF;
 END LOOP;
END $test$;
SELECT cardinality(private.closure_redaction_relations_v5()) verified_scope_queries, 'PASS: all scopes compile and nonexistent owner matches no rows' result;