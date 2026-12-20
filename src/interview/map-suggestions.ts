import type { MapPoint } from '../map/types.ts'
import { anchorFor } from '../places/anchor.ts'

/** This is only a fallback viewport, never a confirmed address. */
export function suggestedCity(label:string) {
  const last = label.split(',').at(-1)?.trim() ?? ''
  return last && anchorFor(last,'RS') ? last : ''
}

/** Keep only the last search or settled gesture. Older responses cannot
 * replace the location a person is looking at, including after unmount. */
export function mapLookups() {
  let serial = 0
  let timer:ReturnType<typeof setTimeout>|undefined
  const cancel = () => {
    serial++
    if (timer !== undefined) clearTimeout(timer)
    timer = undefined
  }
  function schedule<T>(job:MapPoint|string, request:()=>Promise<T>, receive:(value:T)=>void,
    failure:(error:unknown)=>void, delay=650) {
    cancel()
    if (typeof job === 'string' && !job.trim()) return
    const ticket = serial
    timer = setTimeout(async () => {
      timer = undefined
      if (ticket !== serial) return
      try {
        const result = await request()
        if (ticket === serial) receive(result)
      } catch(error) {
        if (ticket === serial) failure(error)
      }
    },delay)
  }
  return {schedule,cancel}
}
