import type { Translator } from '@/i18n'

export function explain(t: Translator, error: unknown) {
  if (!error) return undefined
  const code = typeof error === 'object' && 'code' in error ? error.code : ''
  switch (code) {
    case 'invalid_credentials': return t('Proverite adresu e-pošte i lozinku.')
    case 'email_not_confirmed': return t('Prvo potvrdite adresu e-pošte kodom iz poruke.')
    case 'email_address_invalid': return t('Proverite adresu e-pošte.')
    case 'weak_password': return t('Izaberite dužu lozinku koju niste ranije koristili.')
    case 'same_password': return t('Nova lozinka mora se razlikovati od prethodne.')
    case 'otp_expired':
    case 'otp_disabled': return t('Kod je netačan ili je istekao. Zatražite novi kod.')
    case 'over_email_send_rate_limit':
    case 'over_request_rate_limit':
    case 'TOO_FAST': return t('Sačekajte malo pa pokušajte ponovo.')
    case 'SESSION_EXPIRED': return t('Prijava je istekla. Prijavite se ponovo.')
    case 'STALE':
    case 'ACCOUNT_CHANGED': return t('Podaci su se promenili. Osvežite prikaz pre potvrde.')
    case 'ACCOUNT_REQUIRED': return t('Proverite podatke i uslove u nalogu.')
    case 'INVALID_NAME': return t('Upišite ime od 2 do 60 znakova, bez brojeva i adrese.')
    case 'MARKET_CLOSED': return t('Usluga još nije dostupna za izabranu zemlju.')
    case 'CONSENT_REQUIRED': return t('Proverite trenutno važeće uslove i potvrdite da imate najmanje 18 godina.')
    case 'INVALID_INPUT': return t('Proverite unesene podatke.')
    case 'UNAVAILABLE': return t('Ovaj sadržaj više nije dostupan.')
    case 'REQUEST_REUSED': return t('Zahtev je već obrađen. Proverite poslednje sačuvane podatke.')
    default:
      // Auth may reject a request before the SDK can map the response to a known code.
      if (typeof error === 'object' && 'name' in error &&
          (error.name === 'AuthApiError' || error.name === 'AuthRetryableFetchError') &&
          'status' in error && typeof error.status === 'number' && error.status >= 400 && error.status < 600) {
        return t('Zahtev nije uspeo. Pokušajte ponovo.')
      }
      return t('Veza je prekinuta. Proverite mrežu pa pokušajte ponovo.')
  }
}
