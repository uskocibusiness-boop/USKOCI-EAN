/** Compatibility marker sent by older APKs. Current clients await the exact
 * turn receipt; Edge must not send provider prose before admission. */
export const AI_PROVISIONAL_STREAM_HEADER = 'x-uskoci-ai-provisional-stream' as const;
export const AI_PROVISIONAL_STREAM_VERSION = 'v1' as const;
