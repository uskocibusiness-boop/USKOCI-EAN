import type { MarketPolicy } from '../data/models.ts'
import { localTrial } from './document-policy.ts'

export const extraPages=['ai','ranking','deletion','support','site'] as const
const required=['terms','privacy'] as const
export type DocumentKind=typeof required[number]
export type PreviewPage={title:string; paragraphs:string[]}
export type PreviewLanguage='sr-Latn' | 'en'

export function previewMarket(policy?:MarketPolicy) {
  return policy?.id==='RS' && localTrial(policy)
}

export const previewLanguage=(language:string):PreviewLanguage => language==='en'?'en':'sr-Latn'

function plain(value:unknown,limit:number,contacts:boolean):value is string {
  if (typeof value!=='string' || value.length>limit || /[\u0000-\u0009\u000b-\u001f\u007f<>]/.test(value)) return false
  if (!value.includes('@')) return true
  // The preview permits only public contact addresses printed in the source documents.
  return contacts && !value.replace(/(^|[\s(])(?:(?:kontakt|privatnost)@uskoci\.rs|office@poverenik\.rs)(?=$|[\s,;)]|\.(?:\s|$))/gu,'').includes('@')
}

function read<K extends string>(value:unknown,language:PreviewLanguage,keys:readonly K[],contacts:boolean) {
  if (!value || typeof value!=='object' || Array.isArray(value)) return
  const data=value as Record<string,unknown>
  if (data.preview!==true || data.market!=='RS' || data.language!==language
    || !plain(data.edition,64,false) || !/^rs-proba\.\d+(\.\d+){0,4}$/.test(data.edition)
    || !plain(data.notice,640,false) || !data.notice.startsWith('NACRT ZA PROBU · ') || data.notice.includes('\n')
    || !data.notice.slice('NACRT ZA PROBU · '.length).trim()) return
  const pages={} as Record<K,PreviewPage>
  for (const key of keys) {
    const text=data[key]
    if (!plain(text,100000,contacts)) return
    const [marker,title,...paragraphs]=text.split('\n\n')
    if (marker!=='NACRT ZA PROBU · '+data.edition || !title?.trim() || title.includes('\n') || title.length>90
      || !paragraphs.length || paragraphs.some(row=>!row.trim())) return
    pages[key]={title,paragraphs}
  }
  return {edition:data.edition,notice:data.notice,language,pages}
}

// Two complete texts from the same edition. A preview cannot serve as LIVE consent.
export function previewPair(value:unknown,language:PreviewLanguage='sr-Latn') {
  if (language!=='sr-Latn' && language!=='en') return
  const result=read(value,language,required,true)
  if (!result) return
  const display=(value as Record<string,unknown>).version
  const version=typeof display==='string' && /^\d{1,3}\.\d{1,3}$/.test(display) ? display : undefined
  // Edition markers identify the test payload, never the reader-facing copy.
  // Keep the exact edition in the consent digest and the TRIAL policy check.
  return {...result, version, notice:result.notice.slice('NACRT ZA PROBU · '.length)}
}

// The trial policy always says trial.1. Compare the actual delivered pair,
// including its notice and language, without retaining its text in the vault.
export async function previewDigest(pair:NonNullable<ReturnType<typeof previewPair>>) {
  const bytes=new TextEncoder().encode(JSON.stringify(pair))
  const digest=await crypto.subtle.digest('SHA-256',bytes)
  return Array.from(new Uint8Array(digest),b=>b.toString(16).padStart(2,'0')).join('')
}

// Used only by the offline preview of the older seven-page portal.
export function previewDocument(value:unknown) {
  return read(value,'sr-Latn',[...required,...extraPages] as const,false)
}

export function previewHeading(text:string) {
  return /^\d{1,2}\. [^\n]{1,100}$/.test(text)
}
