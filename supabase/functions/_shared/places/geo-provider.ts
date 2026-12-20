import { bounded } from '../deadline.ts'
import type { Language, MarketCode } from '../region/markets.ts'

export type GeoInput = { mode: 'SEARCH'; text: string } | { mode: 'REVERSE'; latitude: number; longitude: number }
export type GeoTransport = (url: URL, init: RequestInit) => Promise<Response>
export type GeoContext = { market: MarketCode; language: Language }

type GeoCode = 'INVALID_INPUT' | 'GEO_UNRESOLVED' | 'GEO_RETRY' | 'RATE_LIMITED'
export class GeoFault extends Error {
  readonly code: GeoCode
  constructor(code: GeoCode) {
    super(code)
    this.code = code
  }
}

const maxBytes = 131_072
const deadline = 6_500
export const resultLimit = 5

function endpoint(input: GeoInput, context: GeoContext, token: string) {
  const { language,market } = context
  const search = input.mode === 'SEARCH'
  const url = new URL(search ? 'https://eu1.locationiq.com/v1/search' : 'https://eu1.locationiq.com/v1/reverse')
  const params = url.searchParams
  params.set('key',token)
  params.set('format','json')
  params.set('addressdetails','1')
  params.set('accept-language',language.startsWith('sr-') ? language + ',sr' : language)
  if (input.mode === 'SEARCH') {
    params.set('q',input.text)
    params.set('limit',String(resultLimit))
    params.set('countrycodes',market.toLowerCase())
  } else {
    params.set('lat',String(input.latitude))
    params.set('lon',String(input.longitude))
    params.set('zoom','18')
  }
  return url
}

async function responseJson(response: Response, signal: AbortSignal): Promise<unknown> {
  const length = response.headers.get('content-length')
  const type = response.headers.get('content-type')?.split(';')[0]?.trim().toLowerCase()
  if (!response.body || signal.aborted || type !== 'application/json'
    || (length !== null && (!/^\d+$/.test(length) || Number(length) > maxBytes))) {
    void response.body?.cancel().catch(() => {})
    throw new GeoFault('GEO_RETRY')
  }
  const reader = response.body.getReader()
  const stop = () => { void reader.cancel().catch(() => {}) }
  signal.addEventListener('abort',stop,{once:true})
  try {
    const decoder = new TextDecoder('utf-8',{fatal:true})
    let count = 0
    let text = ''
    while (!signal.aborted) {
      const chunk = await reader.read()
      if (signal.aborted) break
      if (chunk.done) return JSON.parse(text + decoder.decode())
      count += chunk.value.byteLength
      if (count > maxBytes) break
      text += decoder.decode(chunk.value,{stream:true})
    }
    throw new GeoFault('GEO_RETRY')
  } finally {
    signal.removeEventListener('abort',stop)
    stop()
  }
}

/** One request after quota admission. A URL contains credentials and
 * private location data. Do not log it, follow redirects or retry it. */
export async function locationIQ(input: GeoInput, context: GeoContext, token: string,
  transport: GeoTransport, parent?: AbortSignal): Promise<unknown> {
  try {
    return await bounded(parent,deadline,async signal => {
      const response = await transport(endpoint(input,context,token), {
        method:'GET',headers:{Accept:'application/json'},signal,
        redirect:'error',cache:'no-store',credentials:'omit',referrerPolicy:'no-referrer',
      })
      if (response.status !== 200 && response.status !== 404) {
        void response.body?.cancel().catch(() => {})
        throw new GeoFault(response.status === 429 ? 'RATE_LIMITED' : 'GEO_RETRY')
      }
      const body = await responseJson(response,signal)
      if (response.status === 404) {
        const absent = !!body && typeof body === 'object' && 'error' in body && body.error === 'Unable to geocode'
        throw new GeoFault(absent ? 'GEO_UNRESOLVED' : 'GEO_RETRY')
      }
      return body
    })
  } catch (error) {
    // Fetch errors can include the entire URL. Never forward their message.
    if (error instanceof GeoFault) throw error
    throw new GeoFault('GEO_RETRY')
  }
}
