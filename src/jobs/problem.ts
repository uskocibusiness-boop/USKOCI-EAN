import { explain } from '../data/errors'
import type { Language } from '../region'
import type { Translator } from '../i18n'
import { reasonText } from '../../supabase/functions/_shared/moderation/messages.ts'

export function issue(error: unknown, t: Translator, language: Language) {
  if (error == null) return
  const code = String(typeof error === 'object' && 'code' in error ? error.code : '')
  if (code.startsWith('PUBLIC_')) {
    return reasonText(language,code.substring(7) as Parameters<typeof reasonText>[1]) || t('Proverite tekst pre objave.')
  }
  switch (code) {
    case 'DUPLICATE_QUESTION': return t('Ovo pitanje je već postavljeno.')
    case 'QUESTION_PENDING':
    case 'TURN_IN_PROGRESS': return t('Prethodna poruka se još obrađuje.')
    case 'REQUEST_PENDING': return t('Proverite da li je prethodna poruka sačuvana.')
    case 'MESSAGE_SIZE': return t('Skratite poruku ili pošaljite manje slika odjednom.')
    case 'MODEL_BUDGET': return t('Dostignut je limit za razgovore. Pokušajte kasnije.')
    case 'INTERVIEW_INTERRUPTED': return t('Odgovor nije stigao. Možete ponovo poslati poruku.')
    case 'PROFILE_CHANGED': return t('U međuvremenu ste izmenili radni profil. Otvorite najnoviju verziju pre izmene.')
    case 'TIME_EXPIRED': return t('Izabrano vreme je prošlo. Unesite novi termin.')
    case 'NOT_READY': return t('Dopunite podatke u razgovoru i ponovo pregledajte predlog.')
    case 'INVALID_MEDIA': return t('Prilog više nije dostupan. Dodajte ga ponovo.')
    case 'ALREADY_PUBLISHED': return t('Ovaj predlog je već potvrđen.')
    case 'LOCATION_REQUIRED':
    case 'INVALID_LOCATION': return t('Izaberite mesto i potvrdite pin u blizini.')
    case 'BUSINESS_UNAVAILABLE':
    case 'CAPACITY_REQUIRED': return t('Proverite u kom svojstvu možete da radite ovaj posao.')
    case 'REVIEW_CLOSED': return t('Rok za ocenjivanje je istekao.')
    case 'ALREADY_REVIEWED': return t('Već ste ocenili saradnju.')
    case 'INVALID_REVIEW': return t('Izaberite od jedne do pet zvezdica.')
    case 'DETAIL_REQUIRED':
    case 'INVALID_DETAIL': return t('Napišite kratak razlog.')
    case 'SCHEDULE_CONFLICT': return t('Termin se preklapa sa već dogovorenim poslom.')
    case 'ALREADY_APPLIED': return t('Već ste poslali prijavu za ovaj zadatak.')
    case 'CAPACITY_CHANGED':
    case 'PRICE_CHANGED': return t('Promenio se broj mesta ili iznos. Proverite ponudu.')
    case 'WORK_REQUIRED': return t('Za prijavu je potreban aktivan radni profil.')
    case 'INVALID_PRICE': return t('Proverite iznos i valutu.')
    case 'CLOSED': return t('Zadatak više ne prima prijave.')
    case 'CHAT_CLOSED': return t('Slanje poruka više nije dostupno.')
    case 'ACTIVE_AGREEMENTS': return t('Prvo rešite aktivne dogovore.')
    default: return explain(t,error)
  }
}
