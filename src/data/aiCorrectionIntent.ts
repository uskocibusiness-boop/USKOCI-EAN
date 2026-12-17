import { sesijaSada } from '../store/sesija';
import type { ReceiptAccount } from './serverReceipt';

const WORDS = {
  'task.details': ['Izmena zadatka', 'Napišite šta želite da promenite. Ostale podatke možete da ostavite iste.'],
  'task.title': ['Naslov zadatka', 'Napišite kakav naslov želite.'],
  'task.price': ['Cena i ponude', 'Napišite novi budžet ili da želite ponude. Navedite na šta se iznos odnosi.'],
  'task.time': ['Termin zadatka', 'Napišite novi termin ili da je vreme fleksibilno.'],
  'task.people': ['Broj ljudi', 'Napišite koliko osoba Vam je potrebno.'],
  'task.description': ['Opis zadatka', 'Napišite šta u opisu dodajete, menjate ili uklanjate.'],
  'task.location': ['Mesto i način rada', 'Napišite koje mesto, tačku rute ili način rada želite da promenite. Ostale podatke zadržavamo u istom razgovoru.'],
  'task.handoff': ['Način predaje', 'Napišite kako se preuzima rezultat: samo onlajn, lično preuzimanje ili slanje.'],
  'task.requirements': ['Uslovi zadatka', 'Napišite koji uslov želite da promenite i kako treba da glasi.'],
  'worker.details': ['Izmena radnog profila', 'Napišite šta želite da promenite. Nastavljamo isti razgovor; sačuvani profil ostaje isti do potvrde.'],
  'worker.skills': ['Usluge koje nudite', 'Napišite koju uslugu dodajete, menjate ili više ne nudite.'],
  'worker.area': ['Područje rada', 'Napišite gde želite da radite i da li radite na lokaciji ili na daljinu.'],
  'worker.identity': ['O meni', 'Napišite kako želite da Vas predstavimo drugim ljudima.'],
} as const;
export type AiCorrectionTarget = keyof typeof WORDS;
export type AiCorrectionIntent = Readonly<{ token: string; target: AiCorrectionTarget; title: string; hint: string; suggestedInput?: string }>;
type Handoff = Readonly<ReceiptAccount & { conversationId?: string; intent: AiCorrectionIntent }>;
const pending = new Map<string, Handoff>();
let sequence = 0;
const uuid=(value:string)=>/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
const owns = (owner: ReceiptAccount) => {
  const current = sesijaSada();
  return current.user?.id === owner.accountId && current.accountRevision === owner.accountRevision;
};

/** A local navigation hint, never a user message, fact patch, provider instruction or permission to save. */
export function rememberAiCorrection(owner: ReceiptAccount, target: AiCorrectionTarget, conversationId?: string): AiCorrectionIntent | null {
  if (!owns(owner) || (conversationId !== undefined && !uuid(conversationId))
      || (target.startsWith('task.') && !conversationId)) return null;
  const [title, hint] = WORDS[target];
  const intent = Object.freeze({ token: `ai-correction-${++sequence}`, target, title, hint });
  pending.set(intent.token, { ...owner, conversationId, intent });
  if (pending.size > 20) pending.delete(pending.keys().next().value!);
  return intent;
}

/** An explicit fresh application receipt may offer an editable, bounded prompt to JA MOGU.
 * The task title and selected application mode are context, never worker-profile facts.
 * It carries no other conversation, history, consent, or automatic submission. */
export function rememberApplicationServiceSuggestion(owner: ReceiptAccount, service: string,
  context: Readonly<{ taskTitle?: string; executionScope?: 'ON_SITE' | 'REMOTE' }> = {}): AiCorrectionIntent | null {
  if (!owns(owner) || typeof service !== 'string') return null;
  const label = service.trim();
  if (!label || label.length > 160 || /[\u0000-\u001f\u007f]/u.test(label)) return null;
  const topic = rememberAiCorrection(owner, 'worker.skills');
  if (!topic) return null;
  const title = typeof context.taskTitle === 'string' ? context.taskTitle.trim() : '';
  const taskContext = title && title.length <= 160 && !/[\u0000-\u001f\u007f]/u.test(title)
    ? ` Prijavio sam se na zadatak „${title}“.` : '';
  const modeContext = context.executionScope === 'REMOTE' ? ' Za prijavu sam izabrao rad na daljinu.'
    : context.executionScope === 'ON_SITE' ? ' Za prijavu sam izabrao rad na lokaciji.' : '';
  const intent = Object.freeze({ ...topic, suggestedInput: `Želim da dodam uslugu: ${label}.${taskContext}${modeContext}`,
    hint: `Ako nudite uslugu „${label}“, dopunite ili pošaljite predlog. Ništa nije dodato do potvrde.` });
  pending.set(intent.token, { ...owner, intent });
  return intent;
}

/** Owner, 17.12.2026: the trash beside a service opens JA MOGU with the removal written out; Gemini also takes the service out
 * of the description, and nothing changes until the review is confirmed. */
export function rememberServiceRemoval(owner: ReceiptAccount, service: string): AiCorrectionIntent | null {
  if (!owns(owner) || typeof service !== 'string') return null;
  const label = service.trim();
  if (!label || label.length > 160 || /[\u0000-\u001f\u007f]/u.test(label)) return null;
  const topic = rememberAiCorrection(owner, 'worker.skills');
  if (!topic) return null;
  const intent = Object.freeze({ ...topic, suggestedInput: `Uklonite uslugu ${label} iz mog profila.`,
    hint: `Pošaljite poruku. Uslugu „${label}“ i opis potvrđujete u pregledu.` });
  pending.set(intent.token, { ...owner, intent });
  return intent;
}

/** The same intent under a new one-use token, for the conversation that is opened in place of the current one. */
export function reissueAiCorrection(owner: ReceiptAccount, intent: AiCorrectionIntent): AiCorrectionIntent | null {
  if (!owns(owner)) return null;
  const next = Object.freeze({ ...intent, token: `ai-correction-${++sequence}` });
  pending.set(next.token, { ...owner, intent: next });
  return next;
}

/** One visit, for the same account generation and conversation. Worker entry may resume its server-owned open conversation. */
export function takeAiCorrection(token: unknown, owner: ReceiptAccount, kind: 'task' | 'worker', conversationId: string): AiCorrectionIntent | null {
  if (typeof token !== 'string') return null;
  const handoff = pending.get(token);
  if (!handoff || !owns(owner) || handoff.accountId !== owner.accountId || handoff.accountRevision !== owner.accountRevision
      || !uuid(conversationId) || !handoff.intent.target.startsWith(`${kind}.`)
      || (handoff.conversationId !== undefined && handoff.conversationId !== conversationId)) return null;
  pending.delete(token);
  return handoff.intent;
}

export function taskCorrectionTarget(key: string): AiCorrectionTarget {
  if (key === 'need.handoff') return 'task.handoff';
  if (key === 'need.title') return 'task.title';
  if (key === 'need.description') return 'task.description';
  if (key === 'need.people_needed') return 'task.people';
  if (/geography|location|address|country|access_notes/.test(key)) return 'task.location';
  if (/price|budget|currency|amount/.test(key)) return 'task.price';
  if (/schedule|starts|ends|time|date/.test(key)) return 'task.time';
  return 'task.requirements';
}
