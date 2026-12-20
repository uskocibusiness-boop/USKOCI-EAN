import type { MarketPolicy } from '../data/models.ts'
import { localTrial } from './document-policy.ts'

export const extraPages=['ai','ranking','deletion','support','site'] as const
export type DocumentKind='terms'|'privacy'|typeof extraPages[number]
export type PreviewPage={title:string; paragraphs:string[]}
type Preview={edition:string; notice:string; pages:Record<DocumentKind,PreviewPage>}

export function previewMarket(policy?:MarketPolicy) {
  return policy?.id==='RS' && localTrial(policy)
}

function plain(value:unknown, limit:number):value is string {
  return typeof value==='string' && value.length<=limit && !/[\u0000-\u0009\u000b-\u001f\u007f<>@]/.test(value)
}

// This shape cannot serve as a live acceptance proof. The first paragraph
// and the short notice are always explicitly marked as a trial by the owner.
export function previewDocument(value:unknown):Preview|undefined {
  if (!value || typeof value!=='object' || Array.isArray(value)) return
  const data=value as Record<string,unknown>
  if (data.preview!==true || data.market!=='RS' || data.language!=='sr-Latn'
    || !plain(data.edition,64) || !/^rs-proba\.\d+(\.\d+){0,4}$/.test(data.edition)
    || !plain(data.notice,640) || !data.notice.startsWith('NACRT ZA PROBU · ') || data.notice.includes('\n')) return
  const pages={} as Record<DocumentKind,PreviewPage>
  for (const key of ['terms','privacy',...extraPages] as const) {
    const text=data[key]
    if (!plain(text,100000)) return
    const [marker,title,...paragraphs]=text.split('\n\n')
    if (marker!=='NACRT ZA PROBU · '+data.edition || !title || title.includes('\n') || title.length>90
      || !paragraphs.length || paragraphs.some(row=>!row.trim())) return
    pages[key]={title,paragraphs}
  }
  return {edition:data.edition,notice:data.notice,pages}
}

export function previewHeading(text:string) {
  return /^\d{1,2}\. [^\n]{1,100}$/.test(text)
}
