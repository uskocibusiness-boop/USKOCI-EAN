/** The build-flag value that enables the native voice-message controls. */
export const VOICE_MESSAGES_BUILT = '1';

/**
 * The history reader always uses V2. This flag gates only the native recorder/player
 * controls and their local lifecycle cleanup for builds without voice capture.
 */
export function voiceMessagesBuilt(buildFlag: unknown = process.env.EXPO_PUBLIC_VOICE_MESSAGES): boolean {
  return buildFlag === VOICE_MESSAGES_BUILT;
}
