import type { Phase, Session } from './session.ts'

// Pass an actual responder release, never a Pressable press-out. The latter
// can also mean that a parent scroll view took over the gesture.
export type Contact = { id: number | string; x: number; y: number; at: number }
const tapMs = 400
const travel = 96
const valid = (p: Contact) => Number.isFinite(p.at) && Number.isFinite(p.x) && Number.isFinite(p.y)
const readyToFinish = (phase: Phase, ready: boolean) =>
  phase === 'capture' || phase === 'confirmed' || (phase === 'device' && ready)

export function voiceGesture() {
  let owner: Session | undefined
  let down: Contact | undefined
  let latched = false
  let automatic = false

  function reset() {
    owner = down = undefined
    latched = automatic = false
  }
  function cancel() {
    const session = owner
    reset()
    session?.cancel()
  }
  function complete(ready: boolean, canSend: boolean) {
    const session = owner
    const send = automatic && canSend
    reset()
    if (!session) return
    if (readyToFinish(session.phase(),ready)) session.stop(send)
    else session.cancel()
  }
  function press(session: Session, point: Contact, ready: boolean, canSend: boolean) {
    if (owner && owner !== session) return
    if (!owner) {
      owner = session
      automatic = canSend
    } else if (down || !latched || !readyToFinish(session.phase(),ready)) {
      // A second touch during setup is an immediate abort, not queued consent.
      return cancel()
    }
    if (!valid(point)) return cancel()
    automatic = automatic && canSend
    down = point
  }
  function move(point: Contact, touches: number) {
    if (!down || point.at < down.at) return
    if (!valid(point) || point.id !== down.id || touches > 1 ||
        Math.hypot(point.x-down.x,point.y-down.y) >= travel) cancel()
  }
  function release(point: Contact, touches: number, ready: boolean, canSend: boolean) {
    if (!down || point.at < down.at) return
    move(point,touches)
    if (!down || !owner) return
    if (touches) return cancel()
    const short = point.at-down.at < tapMs
    down = undefined
    if (latched || !short) complete(ready,canSend)
    else latched = true
  }
  function accessible(session: Session, ready: boolean) {
    // Switch / Voice Access and screen-reader activation never authorize dispatch.
    if (owner === session) {
      if (!down) complete(ready,false)
    } else if (!owner) {
      owner = session
      automatic = false
      latched = true
    }
  }
  return { press, move, release, accessible, reset, cancel, owns: (take: Session) => take === owner }
}

// The separate edit action can keep a partial transcript, but never sends it.
export function reviewVoice(current: Session | null, displayed: Phase | undefined, ready: boolean) {
  if (!current || !displayed || current.phase() !== displayed) return
  if (displayed === 'partial' || readyToFinish(displayed,ready)) current.stop(false)
}
