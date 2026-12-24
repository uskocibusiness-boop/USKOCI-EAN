import type { AgreementDetail } from '../agreements/models.ts'
import { validPoint } from '../map/geometry.ts'
import type { MapPoint } from '../map/types.ts'
import { localityName } from '../places/locality.ts'
import type { Language } from '../region/index.ts'
import type { ExactJobPlace, Job } from './models.ts'

type Task = Pick<Job,'mine'|'mode'|'restricted'>
type Contract = Pick<AgreementDetail,'taskId'|'owner'|'restricted'|'state'|'exactPlaces'> & {
  task: Task & Pick<Job,'id'>
}

export function ownerStops(job: Task & Pick<Job,'exactPlaces'>) {
  return job.mine && job.mode==='ON_SITE' && !job.restricted ? job.exactPlaces : null
}

// A cached detail can briefly outlive the right to open it. Only a current
// participant view may use exact pins. Never promote public places to exact.
export function agreementStops(g: Contract, current: boolean) {
  if (!current || g.restricted!==false || g.task.restricted || g.task.id!==g.taskId ||
    g.task.mine!==g.owner || g.task.mode!=='ON_SITE') return null
  switch (g.state) {
    case 'ACTIVE': case 'AWAITING': case 'PROBLEM': case 'CANCEL_PENDING': return g.exactPlaces
    default: return null
  }
}

type Stop = Pick<ExactJobPlace,'privateLabel'|'note'|'area'> & { city?: string | null }

// A private address is the approved street and number or object as recorded.
// Keep the locality and the author's arrival instructions on separate lines.
export function stopText(point: Stop, fallback: string, language: Language) {
  const address = point.privateLabel?.trim()
  const locality = localityName(point,language) || fallback
  return {
    title: address || locality,
    locality: address && address!==locality ? locality : '',
    note: point.note?.trim() || '',
  }
}

/** Only the selected coordinates cross the app boundary, on an explicit tap.
 * Public markers are approximate. They must never start turn-by-turn guidance. */
export function googleMapsUrl(point:MapPoint,exact:boolean) {
  if (!validPoint(point)) return null
  const {latitude,longitude}=point
  const coordinates=exact ? [latitude,longitude] : [latitude.toFixed(3),longitude.toFixed(3)]
  const pair=encodeURIComponent(coordinates.join(','))
  return exact
    ? 'https://www.google.com/maps/dir/?api=1&destination='+pair+'&dir_action=navigate'
    : 'https://www.google.com/maps/search/?api=1&query='+pair
}
