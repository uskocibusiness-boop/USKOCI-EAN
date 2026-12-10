CREATE OR REPLACE FUNCTION private.ai_test_stt_price_microusd(p_audio_bytes bigint, p_transcript_chars integer)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select ceil(
    -- input: seconds x 25 tokens x 3.50 microUSD per token
    (greatest(p_audio_bytes, 0)::numeric / 32000.0) * 25 * 3.50
    -- output: conservative token bound x 21.00 microUSD per token
    + greatest(ceil((greatest(p_audio_bytes, 0)::numeric / 32000.0) / 60.0 * 175), ceil(greatest(p_transcript_chars, 0)::numeric / 2.0)) * 21.00
  )::bigint;
$function$
