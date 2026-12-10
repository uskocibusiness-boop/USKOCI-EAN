CREATE OR REPLACE FUNCTION private.review_tags_valid(tags text[])
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select tags is not null and coalesce(array_ndims(tags),1)=1
 and cardinality(tags) between 0 and 3 and array_position(tags,null) is null
 and tags <@ private.review_tag_catalog()
 and cardinality(tags)=(select count(distinct t) from unnest(tags) t); $function$
