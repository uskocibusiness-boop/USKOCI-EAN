import { cyrillic } from '../moderation/normalize.ts'
import { isLanguage, type Language } from '../region/markets.ts'
import { readCapacity } from './details.ts'
import { key } from './text.ts'
import type { CatalogNode, InterviewInput } from './types.ts'

type Example = readonly [string, string]
type Trade = {
  title: RegExp
  sr: Example
  variants: Record<'sl'|'mk'|'sq'|'en',Example> & Partial<Record<'bs'|'hr', Example>>
}

// A job title can prompt a choice, never enrol someone in a whole branch.
const trades: Trade[] = [
  {
    title: /\b(?:moler(?:ka)?|soboslikar(?:ka)?|slikopleskar(?:ka)?|bojadisuvac|bojaxhi|house painter)\b/,
    sr: ['Molerski radovi','Krečenje zidova'],
    variants: {
      hr: ['Soboslikarski radovi','Bojanje zidova'], sl: ['Slikopleskarska dela','Pleskanje sten'],
      mk: ['Молерски работи','Бојадисување ѕидови'], sq: ['Punime bojatisjeje','Lyerje muresh'],
      en: ['Painting and decorating','Wall painting'],
    },
  },
  {
    title: /\b(?:vodoinstalater(?:ka)?|vodovodar(?:ka)?|hidraulik|plumber)\b/,
    sr: ['Vodoinstalaterski radovi','Popravka slavina'],
    variants: {
      hr: ['Vodoinstalaterski radovi','Popravak slavine'], sl: ['Vodovodna dela','Popravilo pipe'],
      mk: ['Водоводни работи','Поправка на чешма'], sq: ['Punime hidraulike','Riparim rubineti'],
      en: ['Plumbing','Tap repair'],
    },
  },
  {
    title: /\b(?:krojac(?:ica)?|sivilja|sivacica|siviljec|rrobaqepes[ei]?|tailor|seamstress)\b/,
    sr: ['Krojačke usluge','Skraćivanje odeće'],
    variants: {
      bs: ['Krojačke usluge','Skraćivanje odjeće'], hr: ['Krojačke usluge','Skraćivanje odjeće'],
      sl: ['Krojaške storitve','Krajšanje oblačil'], mk: ['Кројачки услуги','Скратување облека'],
      sq: ['Shërbime rrobaqepësie','Shkurtim rrobash'], en: ['Tailoring','Hemming clothes'],
    },
  },
]

function labels(trade: Trade, language: Language): Example {
  return language === 'sr-Latn' || language === 'sr-Cyrl' ? trade.sr : trade.variants[language] ?? trade.sr
}

function question(trade: Trade, language: Language) {
  const [all,one] = labels(trade,language)
  const sr = 'Da li nudite sve iz oblasti „@“ ili samo pojedine usluge, na primer „#“?'
  const text = {
    'sr-Latn': sr, 'sr-Cyrl': sr,
    bs: 'Nudite li sve iz oblasti „@“ ili samo pojedine usluge, na primjer „#“?',
    hr: 'Nudite li sve iz područja „@” ili samo pojedine usluge, primjerice „#”?',
    sl: 'Ali ponujate vse storitve s področja »@« ali le posamezne storitve, na primer »#«?',
    mk: 'Дали ги нудите сите услуги од областа „@“ или само одделни услуги, на пример „#“?',
    sq: 'A i ofroni të gjitha shërbimet në fushën “@” apo vetëm disa, për shembull “#”?',
    en: 'Do you offer everything under “@” or just specific services such as “#”?',
  }[language].replace('@',all).replace('#',one)
  return language === 'sr-Cyrl' ? cyrillic(text) : text
}

type Dictionary = ReadonlyMap<string,CatalogNode>

function identify(text: string, dictionary: Dictionary) {
  const words = key(text.replace(/(?<!\p{L})në(?!\p{L})/giu,'in'))
  if (words.length > 150 || /\b(?:ne|nisam|nisem|bez|nemam|trazim|treba|ili|not|no|need|want|or|nuk|jo)\b/.test(words)) return
  const matches = trades.filter(trade => trade.title.test(words))
  if (matches.length !== 1) return
  const trade = matches[0]!
  const broad = dictionary.get(key(trade.sr[0]))
  const narrow = dictionary.get(key(trade.sr[1]))
  if (broad?.kind === 'SERVICE' && narrow?.kind === 'SERVICE' && narrow.parentId === broad.id) {
    return { trade, broad, narrow }
  }
}

export function tradeQuestion(input: InterviewInput, dictionary: Dictionary): string | undefined {
  if (input.role !== 'WORKER' || input.focus || !isLanguage(input.language)) return
  const match = identify(input.text, dictionary)
  return match && question(match.trade,input.language)
}

/** Resolve a short reply only against this immediately preceding question
 * and its matching user statement. Never interpret a generic "yes" as all. */
export function tradeReply(input: InterviewInput, dictionary: Dictionary) {
  const prompt = input.history?.at(-1)
  const claim = input.history?.at(-2)
  if (input.role !== 'WORKER' || input.focus || input.facts?.services.length || !isLanguage(input.language)
    || prompt?.role !== 'assistant' || claim?.role !== 'user') return
  const match = identify(claim.text,dictionary)
  if (!match || prompt.text !== question(match.trade,input.language)) return
  const answer = key(input.text).replace(/^(?:samo|only|vetem|le) /,'')
  const [all,one] = labels(match.trade,input.language)
  const broad = /^(?:sve|sve usluge|sve navedeno|vse|vse storitve|site|site uslugi|te gjitha|all|everything|all services)$/.test(key(input.text))
  const selected = broad || key(all) === answer ? match.broad : key(one) === answer ? match.narrow : undefined
  const capacity = readCapacity(claim.text)
  return { broad: match.broad,selected,capacity: capacity === 'unclear' ? undefined : capacity }
}
