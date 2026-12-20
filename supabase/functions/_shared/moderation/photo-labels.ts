// Shared by the mobile client and Edge. Only fixed labels and subject codes.
import type { Language } from '../region/markets.ts'
import { cyrillic } from './normalize.ts'

export type PhotoReason = 'OK' | 'CONTACT' | 'PRIVATE_DATA' | 'PRIVACY' | 'MINOR'
  | 'EXPLICIT' | 'UNSAFE' | 'UNCONFIRMED' | 'INVALID_MEDIA'

export const photoSubjects = ['WALL','FLOOR','WINDOW','ROOM','FURNITURE','PIPE','SINK','APPLIANCE',
  'VEHICLE','GARDEN','BOX','TOOL','GARMENT','DEVICE'] as const
export type PhotoSubject = typeof photoSubjects[number]
type Copy = Record<PhotoReason,string> & { lead: string; objects: Record<PhotoSubject,string> }

const copy: Record<Exclude<Language,'sr-Cyrl'>,Copy> = {
  'sr-Latn': {
    OK: 'Fotografija je prošla proveru.',
    CONTACT: 'Uklonite kontakt, vezu ili kod sa fotografije.',
    PRIVATE_DATA: 'Prekrijte lične podatke i dokumenta.',
    PRIVACY: 'Izaberite fotografiju bez prepoznatljivih drugih osoba.',
    MINOR: 'Radi zaštite dece izaberite drugu fotografiju.',
    EXPLICIT: 'Ova fotografija nije prikladna za javnu objavu.',
    UNSAFE: 'Zbog bezbednosti izaberite drugu fotografiju.',
    UNCONFIRMED: 'Provera nije uspela. Pokušajte ponovo ili izaberite drugu fotografiju.',
    INVALID_MEDIA: 'Fotografija nije ispravna. Izaberite drugu.',
    lead: 'Izgleda da je na fotografiji ',
    objects: {
      WALL: 'zid', FLOOR: 'pod', WINDOW: 'prozor', ROOM: 'prostorija', FURNITURE: 'komad nameštaja',
      PIPE: 'cev', SINK: 'lavabo ili sudopera', APPLIANCE: 'kućni aparat', VEHICLE: 'vozilo',
      GARDEN: 'bašta', BOX: 'kutija', TOOL: 'alat', GARMENT: 'odevni predmet', DEVICE: 'elektronski uređaj',
    },
  },
  bs: {
    OK: 'Fotografija je prošla provjeru.',
    CONTACT: 'Uklonite kontakt, poveznicu ili kod s fotografije.',
    PRIVATE_DATA: 'Prekrijte lične podatke i dokumente.',
    PRIVACY: 'Odaberite fotografiju bez prepoznatljivih drugih osoba.',
    MINOR: 'Radi zaštite djece odaberite drugu fotografiju.',
    EXPLICIT: 'Ova fotografija nije prikladna za javnu objavu.',
    UNSAFE: 'Radi sigurnosti odaberite drugu fotografiju.',
    UNCONFIRMED: 'Provjera nije uspjela. Pokušajte ponovo ili odaberite drugu fotografiju.',
    INVALID_MEDIA: 'Fotografija nije ispravna. Odaberite drugu.',
    lead: 'Izgleda da je na fotografiji ',
    objects: {
      WALL: 'zid', FLOOR: 'pod', WINDOW: 'prozor', ROOM: 'prostorija', FURNITURE: 'komad namještaja',
      PIPE: 'cijev', SINK: 'umivaonik ili sudoper', APPLIANCE: 'kućni aparat', VEHICLE: 'vozilo',
      GARDEN: 'bašta', BOX: 'kutija', TOOL: 'alat', GARMENT: 'odjevni predmet', DEVICE: 'elektronski uređaj',
    },
  },
  hr: {
    OK: 'Fotografija je prošla provjeru.',
    CONTACT: 'Uklonite kontakt, poveznicu ili kod s fotografije.',
    PRIVATE_DATA: 'Prekrijte osobne podatke i dokumente.',
    PRIVACY: 'Odaberite fotografiju na kojoj druge osobe nisu prepoznatljive.',
    MINOR: 'Radi zaštite djece odaberite drugu fotografiju.',
    EXPLICIT: 'Ova fotografija nije prikladna za javnu objavu.',
    UNSAFE: 'Radi sigurnosti odaberite drugu fotografiju.',
    UNCONFIRMED: 'Provjera nije uspjela. Pokušajte ponovno ili odaberite drugu fotografiju.',
    INVALID_MEDIA: 'Fotografija nije valjana. Odaberite drugu.',
    lead: 'Čini se da je na fotografiji ',
    objects: {
      WALL: 'zid', FLOOR: 'pod', WINDOW: 'prozor', ROOM: 'prostorija', FURNITURE: 'komad namještaja',
      PIPE: 'cijev', SINK: 'umivaonik ili sudoper', APPLIANCE: 'kućanski uređaj', VEHICLE: 'vozilo',
      GARDEN: 'vrt', BOX: 'kutija', TOOL: 'alat', GARMENT: 'odjevni predmet', DEVICE: 'elektronički uređaj',
    },
  },
  sl: {
    OK: 'Fotografija je uspešno prestala preverjanje.',
    CONTACT: 'Odstranite kontaktne podatke, povezavo ali kodo s fotografije.',
    PRIVATE_DATA: 'Prekrijte osebne podatke in dokumente.',
    PRIVACY: 'Izberite fotografijo, na kateri druge osebe niso prepoznavne.',
    MINOR: 'Zaradi zaščite otrok izberite drugo fotografijo.',
    EXPLICIT: 'Fotografija ni primerna za javno objavo.',
    UNSAFE: 'Zaradi varnosti izberite drugo fotografijo.',
    UNCONFIRMED: 'Preverjanje ni uspelo. Poskusite znova ali izberite drugo fotografijo.',
    INVALID_MEDIA: 'Fotografija ni veljavna. Izberite drugo.',
    lead: 'Videti je, da je na fotografiji ',
    objects: {
      WALL: 'stena', FLOOR: 'talna površina', WINDOW: 'okno', ROOM: 'prostor', FURNITURE: 'kos pohištva',
      PIPE: 'cev', SINK: 'umivalnik ali pomivalno korito', APPLIANCE: 'gospodinjski aparat', VEHICLE: 'vozilo',
      GARDEN: 'vrt', BOX: 'škatla', TOOL: 'orodje', GARMENT: 'oblačilo', DEVICE: 'elektronska naprava',
    },
  },
  mk: {
    OK: 'Фотографијата ја помина проверката.',
    CONTACT: 'Отстранете ги контактот, врската или кодот од фотографијата.',
    PRIVATE_DATA: 'Покријте ги личните податоци и документите.',
    PRIVACY: 'Изберете фотографија на која другите лица не се препознатливи.',
    MINOR: 'За заштита на децата изберете друга фотографија.',
    EXPLICIT: 'Оваа фотографија не е соодветна за јавна објава.',
    UNSAFE: 'Заради безбедност изберете друга фотографија.',
    UNCONFIRMED: 'Проверката не успеа. Обидете се повторно или изберете друга фотографија.',
    INVALID_MEDIA: 'Фотографијата не е исправна. Изберете друга.',
    lead: 'Изгледа дека на фотографијата има ',
    objects: {
      WALL: 'ѕид', FLOOR: 'под', WINDOW: 'прозорец', ROOM: 'просторија', FURNITURE: 'парче мебел',
      PIPE: 'цевка', SINK: 'мијалник', APPLIANCE: 'апарат за домаќинство', VEHICLE: 'возило',
      GARDEN: 'градина', BOX: 'кутија', TOOL: 'алат', GARMENT: 'парче облека', DEVICE: 'електронски уред',
    },
  },
  sq: {
    OK: 'Fotografia e kaloi kontrollin.',
    CONTACT: 'Hiqni të dhënat e kontaktit, lidhjen ose kodin nga fotografia.',
    PRIVATE_DATA: 'Mbuloni të dhënat personale dhe dokumentet.',
    PRIVACY: 'Zgjidhni një fotografi ku personat e tjerë nuk mund të njihen.',
    MINOR: 'Për të mbrojtur fëmijët, zgjidhni një fotografi tjetër.',
    EXPLICIT: 'Kjo fotografi nuk është e përshtatshme për publikim.',
    UNSAFE: 'Për arsye sigurie, zgjidhni një fotografi tjetër.',
    UNCONFIRMED: 'Kontrolli nuk u krye. Provoni përsëri ose zgjidhni një fotografi tjetër.',
    INVALID_MEDIA: 'Fotografia nuk është e vlefshme. Zgjidhni një tjetër.',
    lead: 'Duket se në fotografi ka ',
    objects: {
      WALL: 'një mur', FLOOR: 'një dysheme', WINDOW: 'një dritare', ROOM: 'një dhomë', FURNITURE: 'një mobilie',
      PIPE: 'një tub', SINK: 'një lavaman', APPLIANCE: 'një pajisje shtëpiake', VEHICLE: 'një automjet',
      GARDEN: 'një kopsht', BOX: 'një kuti', TOOL: 'një vegël', GARMENT: 'një veshje', DEVICE: 'një pajisje elektronike',
    },
  },
  en: {
    OK: 'The photo passed the check.',
    CONTACT: 'Remove contact details, links or codes from the photo.',
    PRIVATE_DATA: 'Cover personal details and documents.',
    PRIVACY: 'Choose a photo where other people cannot be recognized.',
    MINOR: 'To protect children, choose a different photo.',
    EXPLICIT: 'This photo is unsuitable for public sharing.',
    UNSAFE: 'For safety, choose a different photo.',
    UNCONFIRMED: 'The check was inconclusive. Try again or choose a different photo.',
    INVALID_MEDIA: 'There is a problem with the photo. Choose another one.',
    lead: 'The photo appears to show ',
    objects: {
      WALL: 'a wall', FLOOR: 'a floor', WINDOW: 'a window', ROOM: 'a room', FURNITURE: 'a piece of furniture',
      PIPE: 'a pipe', SINK: 'a sink', APPLIANCE: 'a household appliance', VEHICLE: 'a vehicle',
      GARDEN: 'a garden', BOX: 'a box', TOOL: 'a tool', GARMENT: 'an item of clothing', DEVICE: 'an electronic device',
    },
  },
}

const reviewAdvice = {
  'sr-Latn': 'Fotografiju nismo mogli da odobrimo. Izaberite drugu ili se obratite podršci.',
  'sr-Cyrl': 'Фотографију нисмо могли да одобримо. Изаберите другу или се обратите подршци.',
  bs: 'Fotografiju nismo mogli odobriti. Odaberite drugu ili se obratite podršci.',
  hr: 'Fotografiju nismo mogli odobriti. Odaberite drugu ili se obratite podršci.',
  sl: 'Fotografije nismo mogli odobriti. Izberite drugo ali se obrnite na podporo.',
  mk: 'Не можевме да ја одобриме фотографијата. Изберете друга или обратете се до поддршката.',
  sq: 'Nuk mundëm ta miratonim fotografinë. Zgjidhni një tjetër ose kontaktoni mbështetjen.',
  en: 'We couldn’t approve this photo. Choose another or contact support.',
} satisfies Record<Language,string>

export function photoLabels(language: Language, reason: PhotoReason, subject?: PhotoSubject | null, finalReview = false) {
  const localized = copy[language === 'sr-Cyrl' ? 'sr-Latn' : language]
  const render = (text: string) => language === 'sr-Cyrl' ? cyrillic(text) : text
  if (!Object.hasOwn(localized,reason) || typeof localized[reason] !== 'string' ||
    (subject != null && !photoSubjects.includes(subject))) throw new Error('INVALID_PHOTO_STATUS')
  return {
    reply: finalReview && reason === 'UNCONFIRMED' ? reviewAdvice[language] : render(localized[reason]),
    ...(subject && reason === 'OK' && { description: render(localized.lead + localized.objects[subject] + '.') }),
  }
}
