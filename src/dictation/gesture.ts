import type { Phase } from './session.ts'

type Point = { pageX: number; pageY: number; timestamp: number; identifier: number | string }
export type VoiceTouch = Point & { id: string; stopping: boolean }

// The microphone can move to the centre as the composer expands. Use screen
// coordinates and a real responder release, never the edge of a press target.
export function voiceTouch(id: string, stopping: boolean, event: Point): VoiceTouch {
  const { pageX, pageY, timestamp, identifier } = event
  return { id, stopping, pageX, pageY, timestamp, identifier }
}

export function swipedAway(touch: VoiceTouch, event: Point) {
  const up = touch.pageY - event.pageY
  return touch.identifier !== event.identifier || (up >= 90 && up > Math.abs(event.pageX - touch.pageX))
}

export function releaseVoice(touch: VoiceTouch, event: Point, phase: Phase, ready: boolean) {
  const elapsed = event.timestamp - touch.timestamp
  if (!Number.isFinite(elapsed) || elapsed < 0 || swipedAway(touch,event)) return 'cancel'
  if (!touch.stopping && elapsed < 400) return 'latch'
  if (phase === 'confirmed' || phase === 'capture' || (phase === 'device' && ready)) return 'finish'
  // Permission or native startup must not outlive a held gesture. Once
  // capture has started, a release can finish while the socket gets ready.
  if (phase === 'checking' || phase === 'permission' || phase === 'speechPermission' ||
      phase === 'starting' || phase === 'device') return 'cancel'
  // An interrupted or expired take only offers editing.
  return 'ignore'
}
