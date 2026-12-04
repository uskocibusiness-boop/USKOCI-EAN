/**
 * WI-50 / O-06 (owner decision): the app makes NO vibration. This is still the one place a tick would be made, so the
 * decision lives in one line: `tick` keeps its signature for every caller (Press, voice, outcomes) and does nothing.
 * The callers' own work (the tap's callback, the animation, audio) is untouched. Removing the call sites and the
 * `expo-haptics` dependency are later, separate steps (the dependency only after a native build proves it).
 * Android system push-channel vibration is a separate decision (WI-34) and is not made here.
 */
export type Tick =
  /** A choice changed: a chip, a segment, a checkbox, a star, a sheet landing on a stop. */
  | 'select'
  /** A switch went on or off. */
  | 'toggleOn' | 'toggleOff'
  /** The main action, on release (Send, Publish, Confirm, Save). */
  | 'light'
  /** A destructive confirmation (Delete, Cancel, Discard changes). */
  | 'medium'
  /** An outcome the server confirmed (a sent message, "Objavljeno", "Dogovoreno!"). */
  | 'success'
  /** A command failed (a send, a recording, a publication, an offline block). */
  | 'error'
  /** Hold to talk: recording really began / the finger was released to send. */
  | 'gestureStart' | 'gestureEnd'
  /** A gesture was called off (the recording was dragged away). */
  | 'cancel';

/** No vibration, by owner decision. Never throws. */
export function tick(_kind: Tick): void {}

/** Kept for callers and tests that reset tick state; there is none. */
export function forgetTicks(): void {}
