import type { Phase, Session } from './session.ts'

// A delayed press must not act on a permission prompt or the next take.
// Even a confirmed transcript always goes to the editor.
export function reviewVoice(current: Session | null, displayed: Phase | undefined, ready: boolean) {
  if (!current || current.phase() !== displayed) return
  if (displayed === 'capture' || displayed === 'confirmed' || displayed === 'partial' ||
      (displayed === 'device' && ready)) current.stop(false)
}
