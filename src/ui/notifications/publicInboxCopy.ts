import type { Notification } from 'expo-notifications';
import { publicPushTarget } from './pushTarget';

// Exact current transport title/body pairs. Keep the foreground allow-list
// aligned with the Edge formatter; no retired-client copies are required.
const publicInboxCopies = Object.freeze([
 ['Novi zadatak za Vas', 'Pojavila se nova prilika koja može da Vam odgovara.'],
 ['Nova prijava', 'Stigla je nova prijava na Vaš zadatak.'],
 ['Prijava je izmenjena', 'Jedna prijava na Vaš zadatak je ažurirana.'],
 ['Prijava je pregledana', 'Vaša prijava je pregledana.'],
 ['U užem ste izboru', 'Vaša prijava je izdvojena za dalji izbor.'],
 ['Vaša prijava je izabrana', 'Otvorite Dogovor.'],
 ['Prijava nije izabrana', 'Vaša prijava za ovaj zadatak nije izabrana.'],
 ['Proverite prijavu', 'Zadatak je promenjen nakon Vaše prijave.'],
 ['Prijava je povučena', 'Jedna prijava više nije aktivna.'],
 ['Prijava je istekla', 'Ova prijava više nije aktivna.'],
 ['Zadatak je izmenjen', 'Promenjeni su podaci zadatka koji pratite.'],
 ['Zadatak je otkazan', 'Zadatak više nije aktivan.'],
 ['Potraga je završena', 'Termin Vašeg zadatka je prošao. Otvorite zadatak za pregled.'],
 ['Dogovor je ažuriran', 'Promenjeni su uslovi Dogovora.'],
 ['Predložena je izmena Dogovora', 'Proverite predložene uslove.'],
 ['Izmena nije prihvaćena', 'Predlog izmene Dogovora nije prihvaćen.'],
 ['Dogovor je otkazan', 'Otvorite Dogovor da vidite trenutno stanje.'],
 ['Status Dogovora je promenjen', 'Otvorite Dogovor da vidite sledeći korak.'],
 ['Potvrdite završetak', 'Zadatak je označen kao gotov.'],
 ['Nova poruka u Dogovoru', 'Imate novu poruku.'],
 ['Podaci Dogovora su dostupni', 'Otvorite Dogovor da vidite podatke kojima sada imate pristup.'],
 ['Prijavljen je problem u Dogovoru', 'Otvorite Dogovor da vidite prijavljeni problem.'],
 ['Stigla Vam je nova ocena', 'Pogledajte novu ocenu saradnje.'],
 ['Novo pitanje za zadatak', 'Stiglo je novo pitanje.'],
 ['Stigao je odgovor', 'Na pitanje za zadatak je odgovoreno.'],
 ['USKOČI', 'Imate novo obaveštenje. Otvorite aplikaciju.'],
].map(([title, body]) => Object.freeze({ title, body })));

export function isPublicInboxCopy(title: unknown, body: unknown): boolean {
 return typeof title === 'string' && typeof body === 'string'
  && publicInboxCopies.some(copy => copy.title === title && copy.body === body);
}

/** Shared unchanged foreground admission: neither presentation nor a read hint
 * accepts task/chat content, payload routing or arbitrary native decoration.
 */
export function isPublicInboxNotification(notification: Notification): boolean {
 const request = notification?.request, content = request?.content, trigger = request?.trigger;
 if (!request || typeof request.identifier !== 'string' || request.identifier.length < 1 || request.identifier.length > 256
  || !trigger || typeof trigger !== 'object' || !('type' in trigger) || trigger.type !== 'push' || !content || typeof content !== 'object' || Array.isArray(content)) return false;
 const data = content.data, value = content as unknown as Record<string, unknown>;
 if (!isPublicInboxCopy(content.title, content.body)
  || !publicPushTarget(data)) return false;
 const target = publicPushTarget(data);
 if (target?.kind === 'MESSAGE_EVENT'
  && (content.title !== 'Nova poruka u Dogovoru' || content.body !== 'Imate novu poruku.')) return false;
 if (target?.kind === 'OPPORTUNITY_EVENT'
  && (content.title !== 'Novi zadatak za Vas'
   || content.body !== 'Pojavila se nova prilika koja može da Vam odgovara.')) return false;
 if (target?.kind === 'APPLICATION_EVENT'
  && !(target.eventType === 'RESPONSE_RECEIVED'
   ? content.title === 'Nova prijava' && content.body === 'Stigla je nova prijava na Vaš zadatak.'
   : content.title === 'Prijava je izmenjena' && content.body === 'Jedna prijava na Vaš zadatak je ažurirana.')) return false;
 if (['subtitle', 'categoryIdentifier', 'summaryArgument', 'launchImageName', 'targetContentIdentifier', 'threadIdentifier']
  .some(key => value[key] != null && value[key] !== '')) return false;
 if (value.attachments != null && (!Array.isArray(value.attachments) || value.attachments.length !== 0)) return false;
 if (content.sound != null && content.sound !== 'default') return false;
 if (value.interruptionLevel != null && value.interruptionLevel !== 'active' && value.interruptionLevel !== 'passive') return false;
 // Android can render a remote image that is not part of content.attachments.
 if (trigger.remoteMessage?.notification?.imageUrl != null) return false;
 return true;
}

/** Identifier is bounded deduplication only; it is never a route, account or message identity. */
export function publicInboxNotificationId(value: unknown): string | null {
 const notification = value as Notification;
 return isPublicInboxNotification(notification) ? notification.request.identifier : null;
}
