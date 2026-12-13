ALTER TABLE private.data_export_artifacts
 ADD COLUMN part_sha256 text[],
 ADD COLUMN uploaded_part_count integer NOT NULL DEFAULT 0,
 ADD COLUMN worker_claim_id uuid;
-- Existing admitted artifacts have one part and keep their original exact object path.
UPDATE private.data_export_artifacts SET part_sha256=ARRAY[sha256],
 uploaded_part_count=CASE WHEN verified_at IS NOT NULL THEN 1 ELSE 0 END,worker_claim_id=id;
ALTER TABLE private.data_export_artifacts
 ALTER COLUMN part_sha256 SET NOT NULL,
 DROP CONSTRAINT data_export_artifacts_byte_length_check,
 ADD CONSTRAINT data_export_artifacts_byte_length_check CHECK (byte_length>0),
 ADD CONSTRAINT export_artifact_parts_shape CHECK (
   array_ndims(part_sha256)=1 AND array_lower(part_sha256,1)=1
   AND cardinality(part_sha256)=(byte_length-1)/8388608+1
   AND array_position(part_sha256,NULL) IS NULL
   AND array_to_string(part_sha256,',') ~ '^[a-f0-9]{64}(,[a-f0-9]{64})*$'
   AND uploaded_part_count BETWEEN 0 AND cardinality(part_sha256));
-- A bounded raw part may split a UTF8 character; it is not an independent JSON document.
UPDATE storage.buckets SET allowed_mime_types=ARRAY['application/octet-stream'] WHERE id='data-export-artifacts';
