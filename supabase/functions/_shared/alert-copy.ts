import { isCurrencyCode, isLanguage, type Language } from './region/markets.ts'
import { formatMoney, isPriceMinor } from './region/money.ts'

export type Preview = 'SUMMARY' | 'TASK' | 'PLACE'
export type AlertSummary = {
  cue?: string; title?: string; amount?: number; basis?: string; currency?: string
  byAgreement?: boolean; place?: string
}

// The same fixed phrases are used in the app and the Edge worker. Incoming
// strings can only choose a known phrase, never become the headline.
const locale = { 'sr-Latn':0, 'sr-Cyrl':1, bs:2, hr:3, sl:4, mk:5, sq:6, en:7 } satisfies Record<Language,number>
type Phrases = readonly [string,string,string,string,string,string,string,string]
const labels = {
  NOTICE: [
    'Imate novo obaveštenje', 'Имате ново обавештење', 'Čeka vas obavještenje.', 'Čeka vas obavijest.',
    'Čaka vas obvestilo.', 'Ве чека известување.', 'Keni një njoftim të ri.', 'You have a new notification.',
  ],
  MESSAGE: [
    'Nova poruka', 'Нова порука', 'Nova poruka', 'Nova poruka',
    'Novo sporočilo', 'Нова порака', 'Mesazh i ri', 'New message',
  ],
  TASK_MATCH: [
    'Novi zadatak za vas', 'Нови задатак за вас', 'Zadatak za vas', 'Zadatak za vas',
    'Naloga za vas', 'Задача за вас', 'Detyrë për ju', 'A task for you',
  ],
  APPLICATION: [
    'Novosti o prijavi', 'Новости о пријави', 'Novosti o prijavi', 'Novosti o prijavi',
    'Novosti glede prijave', 'Новости за пријавата', 'Të reja për aplikimin', 'Application update',
  ],
  OFFER: [
    'Stigla vam je ponuda', 'Стигла вам је понуда', 'Novosti o ponudi', 'Novosti o ponudi',
    'Novosti glede ponudbe', 'Новости за понудата', 'Të reja për ofertën', 'Offer update',
  ],
  SELECTION: [
    'Izabrani ste za zadatak', 'Изабрани сте за задатак', 'Vaša prijava je izabrana', 'Vaša prijava je odabrana',
    'Vaša prijava je izbrana', 'Вашата пријава е избрана', 'Aplikimi juaj u përzgjodh', 'Your application was selected',
  ],
  AGREEMENT: [
    'Novosti o dogovoru', 'Новости о договору', 'Novosti o dogovoru', 'Novosti o dogovoru',
    'Novosti glede dogovora', 'Новости за договорот', 'Të reja për marrëveshjen', 'Agreement update',
  ],
  QUESTION: [
    'Pitanje o vašem zadatku', 'Питање о вашем задатку', 'Novo pitanje o zadatku', 'Novo pitanje o zadatku',
    'Novo vprašanje o nalogi', 'Ново прашање за задачата', 'Pyetje e re për detyrën', 'New question about your task',
  ],
  ANSWER: [
    'Autor je odgovorio na vaše pitanje', 'Аутор је одговорио на ваше питање', 'Odgovor na vaše pitanje', 'Odgovor na vaše pitanje',
    'Odgovor na vaše vprašanje', 'Одговор на вашето прашање', 'Përgjigje për pyetjen tuaj', 'Your question has an answer',
  ],
  REVIEW: [
    'Objavljena je ocena', 'Објављена је оцена', 'Novosti o ocjeni', 'Novosti o ocjeni',
    'Novosti glede ocene', 'Новости за оцената', 'Të reja për vlerësimin', 'Review update',
  ],
  REMINDER: [
    'Podsetnik iz vašeg rasporeda', 'Подсетник из вашег распореда', 'Podsjetnik za dogovor', 'Podsjetnik za dogovor',
    'Opomnik za dogovor', 'Потсетник за договорот', 'Kujtesë për marrëveshjen', 'Agreement reminder',
  ],
  SUPPORT: [
    'Poruka podrške', 'Порука подршке', 'Odgovor podrške', 'Odgovor podrške',
    'Odgovor podpore', 'Одговор од поддршката', 'Përgjigje nga mbështetja', 'Reply from support',
  ],
  ACCOUNT: [
    'Novosti o nalogu', 'Новости о налогу', 'Novosti o računu', 'Novosti o računu',
    'Novosti glede računa', 'Новости за сметката', 'Të reja për llogarinë', 'Account update',
  ],
  DECLINED: [
    'Autor zadatka nije prihvatio vašu prijavu', 'Аутор задатка није прихватио вашу пријаву', 'Prijava nije prihvaćena', 'Prijava nije prihvaćena',
    'Prijava ni sprejeta', 'Пријавата не е прифатена', 'Aplikimi nuk u pranua', 'Application declined',
  ],
  SUBMITTED: [
    'Izvršilac je prijavio završetak', 'Извршилац је пријавио завршетак', 'Provjerite završetak zadatka', 'Provjerite završetak zadatka',
    'Preverite zaključek naloge', 'Проверете ја завршената задача', 'Verifikoni përfundimin e detyrës', 'Review task completion',
  ],
  CONFIRMED: [
    'Autor zadatka je potvrdio završetak', 'Аутор задатка је потврдио завршетак', 'Završetak je potvrđen', 'Završetak je potvrđen',
    'Zaključek je potrjen', 'Завршувањето е потврдено', 'Përfundimi u konfirmua', 'Completion confirmed',
  ],
  AUTO_CONFIRMED: [
    'Završetak je automatski potvrđen', 'Завршетак је аутоматски потврђен', 'Završetak je automatski potvrđen', 'Završetak je automatski potvrđen',
    'Zaključek je samodejno potrjen', 'Завршувањето е автоматски потврдено', 'Përfundimi u konfirmua automatikisht', 'Completion confirmed automatically',
  ],
  PROBLEM: [
    'Druga strana je prijavila problem', 'Друга страна је пријавила проблем', 'Prigovor na završetak', 'Prigovor na završetak',
    'Ugovor glede zaključka', 'Приговор за завршувањето', 'Kundërshtim për përfundimin', 'Completion disputed',
  ],
  CANCEL_PROPOSED: [
    'Druga strana predlaže prekid dogovora', 'Друга страна предлаже прекид договора', 'Prijedlog za prekid dogovora', 'Prijedlog za prekid dogovora',
    'Predlog za prekinitev dogovora', 'Предлог за прекин на договорот', 'Kërkesë për ndërprerjen e marrëveshjes', 'Request to end the agreement',
  ],
  CANCEL_ACCEPTED: [
    'Vaš predlog za prekid je prihvaćen', 'Ваш предлог за прекид је прихваћен', 'Prekid dogovora je prihvaćen', 'Prekid dogovora je prihvaćen',
    'Prekinitev dogovora je sprejeta', 'Прекинот на договорот е прифатен', 'Ndërprerja e marrëveshjes u pranua', 'Request to end the agreement accepted',
  ],
  CANCELLED: [
    'Druga strana je prekinula dogovor', 'Друга страна је прекинула договор', 'Dogovor je prekinut', 'Dogovor je prekinut',
    'Dogovor je prekinjen', 'Договорот е прекинат', 'Marrëveshja u ndërpre', 'Agreement ended',
  ],
  CANCEL_DECLINED: [
    'Vaš predlog za prekid nije prihvaćen', 'Ваш предлог за прекид није прихваћен', 'Prekid dogovora nije prihvaćen', 'Prekid dogovora nije prihvaćen',
    'Prekinitev dogovora ni sprejeta', 'Прекинот на договорот не е прифатен', 'Ndërprerja e marrëveshjes nuk u pranua', 'Request to end the agreement declined',
  ],
  CANCEL_EXPIRED: [
    'Predlog za prekid je istekao', 'Предлог за прекид је истекао', 'Prijedlog za prekid je istekao', 'Prijedlog za prekid je istekao',
    'Predlog za prekinitev je potekel', 'Предлогот за прекин истече', 'Kërkesa për ndërprerje skadoi', 'Request to end the agreement expired',
  ],
  CANCEL_RETRACTED: [
    'Druga strana je povukla predlog za prekid', 'Друга страна је повукла предлог за прекид', 'Prijedlog za prekid je povučen', 'Prijedlog za prekid je povučen',
    'Predlog za prekinitev je umaknjen', 'Предлогот за прекин е повлечен', 'Kërkesa për ndërprerje u tërhoq', 'Request to end the agreement withdrawn',
  ],
} satisfies Record<string,Phrases>
const units = {
  OFFERS: [
    'Traže se ponude', 'Траже се понуде', 'Po dogovoru', 'Po dogovoru',
    'Po dogovoru', 'По договор', 'Me marrëveshje', 'By agreement',
  ],
  PER_PERSON: [
    'po osobi', 'по особи', 'po osobi', 'po osobi',
    'na osebo', 'по лице', 'për person', 'per person',
  ],
  HOURLY: [
    'po satu po osobi', 'по сату по особи', 'po satu', 'po satu',
    'na uro', 'на час', 'në orë', 'per hour',
  ],
  TOTAL: [
    'ukupno', 'укупно', 'ukupno', 'ukupno',
    'skupaj', 'вкупно', 'gjithsej', 'total',
  ],
} satisfies Record<string,Phrases>

type Cue = keyof typeof labels

// A notification can be displayed on a locked phone. Never disclose a
// dispute, dismissal or request to end an agreement outside the inbox.
function lockCue(cue: Cue): Cue {
  if (cue.startsWith('CANCEL') || cue === 'PROBLEM') return 'AGREEMENT'
  return cue === 'DECLINED' ? 'APPLICATION' : cue
}

const contactWords = /^(?:kontakt.*|pozovi.*|zovite|javite|vajber|viber|whatsapp|telegram|instagram|imejl|mejl|email|контакт.*|позови.*|зовите|јавите|вајбер|телеграм|инстаграм|имејл|мејл)$/i
const addressWords = /^(ul|ulic.*|bulevar.*|trg.*|adres.*|ulaz.*|sprat.*|broj.*|bb|cesta|naselj.*|blok.*|rrug.*|street|avenue|road|floor|apartment|flat|https?|www|улиц.*|ул|булевар.*|трг.*|адрес.*|улаз.*|влез.*|кат|број|блок.*|плоштад.*|насел.*)$/i

// The DB already restricts these fields to public task data. Reject
// unexpected contact, address, invisible character or coordinate syntax.
function safeLabel(input: unknown, max: number) {
  if (typeof input !== 'string' || input.length > max ||
      !/^[A-Za-zÀ-ÖØ-öø-ſЀ-џ ,’'–-]+$/.test(input) || /[\n\r]/.test(input)) return ''
  const value = input.trim().replace(/ +/g,' ')
  if (!/[A-Za-zÀ-ÖØ-öø-ſЀ-џ]/.test(value) ||
      value.split(/[ ,’'–-]+/).some(word => addressWords.test(word) || contactWords.test(word))) return ''
  return value
}

function price(summary: AlertSummary, language: Language) {
  const i = locale[language]
  if (summary.byAgreement === true) return units.OFFERS[i]
  const { amount, basis, currency } = summary
  if (summary.byAgreement !== false || !isPriceMinor(amount) || !isCurrencyCode(currency)
    || (basis !== 'TOTAL' && basis !== 'PER_PERSON' && basis !== 'HOURLY')) return ''
  return formatMoney({ minor:amount, currency },language) + ' ' + units[basis][i]
}

export function alertCopy(summary: AlertSummary | undefined, rawLanguage: string, preview?: Preview, inbox = false) {
  const language = isLanguage(rawLanguage) ? rawLanguage : 'en'
  const cue = typeof summary?.cue === 'string' && Object.hasOwn(labels,summary.cue) ? summary.cue as Cue : 'NOTICE'
  const shown = inbox ? cue : lockCue(cue)
  // A declined application is also an APPLICATION on the lock screen. Do
  // not tell a worker they received a new applicant or expose the decision.
  const headline = cue === 'APPLICATION' && language === 'sr-Latn' ? 'Stigla vam je prijava'
    : cue === 'APPLICATION' && language === 'sr-Cyrl' ? 'Стигла вам је пријава'
    : labels[shown][locale[language]]
  if (!summary || shown !== cue || cue === 'NOTICE' || cue === 'SUPPORT' || cue === 'ACCOUNT'
    || (preview !== 'TASK' && preview !== 'PLACE')) return { headline, detail:'' }

  // A price is the advertised amount, never a specific person's bid, pay
  // or share. Do not imply one in a private chat, reminder or agreement.
  const publicListing = cue === 'TASK_MATCH' || cue === 'APPLICATION' || cue === 'QUESTION' || cue === 'ANSWER'
  const title = safeLabel(summary.title,100)
  if (!title) return { headline, detail:'' }
  const detail = [title, publicListing && price(summary,language),
    preview === 'PLACE' && safeLabel(summary.place,65)].filter(Boolean).join(' · ')
  return { headline, detail }
}
