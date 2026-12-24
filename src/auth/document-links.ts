// These are the contact points and references in the Serbian pair.
// Keep punctuation in the text. Never turn arbitrary server content into a URI.
export const privacyEmail = 'privatnost@uskoci.rs'
const contacts=new Map([
  'kontakt@uskoci.rs', privacyEmail, 'office@poverenik.rs',
  'https://ai.google.dev/gemini-api/terms',
  'https://ai.google.dev/gemini-api/docs/usage-policies',
  'https://www.poverenik.rs', 'https://poverenik.rs/kontakt/',
].map(text=>[text,text.includes('@') ? 'mailto:'+text : text] as const))

export type DocumentPart={text:string; url?:string}

export function documentParts(line:string):DocumentPart[] {
  const parts:DocumentPart[]=[]
  let start=0
  if (line.includes('@') || line.includes('https://')) {
    for (const match of line.matchAll(/[^\s()]+/gu)) {
      const text=match[0].replace(/[.,;:]$/u,'')
      const url=contacts.get(text)
      if (!url) continue
      if (start<match.index) parts.push({text:line.slice(start,match.index)})
      parts.push({text,url})
      start=match.index+text.length
    }
  }
  if (start<line.length || !parts.length) parts.push({text:line.slice(start)})
  return parts
}
