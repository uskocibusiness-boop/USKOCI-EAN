import { applicationSelectionErrors } from './applicationSelectionClientService';
import type { Ishod } from './ports';
import { failure, positiveInteger, readReceipt, record, sameId, timestamp, uuid } from './serverReceipt';
import { supabaseKlijent } from './supabaseClient';
import { APPLICATION_SCOPE_V2_UNAVAILABLE, APPLICATION_SCOPE_V2_UNAVAILABLE_MESSAGE, applicationScopeV2Built } from './applicationServiceOfferGate';

const supabase = new Proxy({} as ReturnType<typeof supabaseKlijent>, {
  get: (_target, prop) => (supabaseKlijent() as never)[prop],
});

const staleApplicationErrors: Readonly<Record<string, string>> = {
  ...applicationSelectionErrors,
  RESPONSE_NOT_OWNED: 'Ova prijava nije dostupna na ovom nalogu.',
  RESPONSE_NOT_AWAITING_REVIEW: 'Prijava više ne čeka ovu proveru. Učitajte aktuelno stanje.',
  RESPONSE_ALREADY_CURRENT: 'Prijava je već usklađena. Učitajte aktuelno stanje.',
  SCOPE_NOTE_TOO_LONG: 'Napomena je predugačka. Skratite je pre slanja.',
};

// PKG-036: audited against the live remaining-search writer. Keep the retry-key
// wording local: a close-search command is not an application/offer command.
const remainingSearchErrors: Readonly<Record<string, string>> = {
  AUTH_REQUIRED: 'Prijavite se da nastavite.',
  ACCOUNT_CLOSING: 'Radnja je zaustavljena zbog postupka zatvaranja naloga. Osvežite prikaz.',
  NEED_ID_REVISION_REQUIRED: 'Ponovo otvorite zadatak i pregledajte aktuelne podatke.',
  CLIENT_REQUEST_ID_INVALID: 'Zahtev nije spreman. Ponovo otvorite zadatak.',
  IDEMPOTENCY_KEY_REUSED: 'Ovaj zahtev već pripada drugoj radnji. Učitajte aktuelno stanje zadatka.',
  NEED_NOT_FOUND: 'Zadatak nije dostupan.',
  NEED_NOT_OWNED: 'Potragu može da zatvori samo osoba koja je objavila zadatak.',
  STALE_REVIEW_REQUIRED: 'Zadatak je izmenjen. Pregledajte važeće uslove.',
  REMAINING_SEARCH_CLOSE_REQUIRES_DOGOVOR: 'Najpre izaberite prijavu i napravite Dogovor. Ako odustajete od celog zadatka, otkažite zadatak.',
  NEED_REMAINING_SEARCH_NOT_OPEN: 'Ovaj zadatak više nema otvorenu potragu. Učitajte aktuelno stanje.',
  REMAINING_SEARCH_CLOSE_REQUIRES_SELECTED_CAPACITY: 'Trenutno nema izabranih ljudi. Pregledajte Dogovore i prijave pre zatvaranja potrage.',
  NO_REMAINING_SEARCH: 'Sva mesta su već popunjena. Učitajte aktuelno stanje zadatka.',
};
export const knownRemainingSearchRefusal = (kod: string) => Object.prototype.hasOwnProperty.call(remainingSearchErrors, kod);

export type RemainingSearchCloseReceipt = {
  needId: string;
  revision: number;
  requiredSlots: number;
  closedRemainingSlots: number | null;
  remainingSearchClosed: true;
  closedAt: string;
  idempotentReplay: boolean;
  authoritative: true;
};

export type Ru4RazresiPrijavuInput = {
  prijavaId: string;
  potrebaId: string;
  ocekivanaVerzija: number;
  ocekivanaPotrebaRevizija: number;
  clientRequestId: string;
  akcija: 'KEEP' | 'UPDATE' | 'WITHDRAW';
  pokrivenaMesta?: number | null;
  cenaRsd?: number | null;
  predlozeniPocetak?: string | null;
  predlozeniKraj?: string | null;
  napomena?: string | null;
  providerCapacity?: 'PRIVATE' | 'BUSINESS';
  capacityReview?: { categoryId: string; revision: number };
  executionScope?: 'ON_SITE'|'REMOTE';
};

export const ru4Production = {
  async remainingSearchState(needId: string): Promise<{ closed: boolean; closedAt: string | null }> {
    const { data, error } = await supabase
      .from('needs')
      .select('remaining_search_closed_at')
      .eq('id', needId)
      .maybeSingle();
    if (error || !data || !Object.hasOwn(data, 'remaining_search_closed_at')) throw new Error('REMAINING_SEARCH_STATE_READ_FAILED');
    const raw = data.remaining_search_closed_at;
    if (raw !== null && !timestamp(raw)) throw new Error('REMAINING_SEARCH_STATE_INVALID');
    return { closed: raw !== null, closedAt: raw };
  },

  async closeRemainingSearch(
    needId: string,
    expectedRevision: number,
    clientRequestId: string,
    reason = '',
  ): Promise<Ishod<RemainingSearchCloseReceipt>> {
    return readReceipt<RemainingSearchCloseReceipt>({ write: true, rpc: 'rpc_close_remaining_search', args: {
      p_need_id: needId,
      p_expected_revision: expectedRevision,
      p_client_request_id: clientRequestId,
      p_reason: reason,
    }, errors: remainingSearchErrors, fallback: 'REMAINING_SEARCH_CLOSE_FAILED', invalid: 'REMAINING_SEARCH_CLOSE_INVALID_RESPONSE',
    decode: raw => {
      const receipt = record(raw);
      if (!receipt || receipt.authoritative !== true || receipt.remainingSearchClosed !== true
        || !sameId(receipt.needId, needId) || !positiveInteger(receipt.revision) || receipt.revision !== expectedRevision
        || !positiveInteger(receipt.requiredSlots) || !timestamp(receipt.closedAt)
        || typeof receipt.idempotentReplay !== 'boolean') return null;
      const rawClosed = receipt.closedRemainingSlots;
      const closedRemainingSlots = rawClosed === undefined && receipt.idempotentReplay === true ? null
        : positiveInteger(rawClosed) && rawClosed <= receipt.requiredSlots ? rawClosed : undefined;
      if (closedRemainingSlots === undefined) return null;
      return { needId: receipt.needId, revision: receipt.revision, requiredSlots: receipt.requiredSlots,
        closedRemainingSlots, remainingSearchClosed: true, closedAt: receipt.closedAt,
        idempotentReplay: receipt.idempotentReplay, authoritative: true };
    } });
  },

  async resolveChangedApplication(input: Ru4RazresiPrijavuInput): Promise<Ishod<{ status: string; version: number; priceBasis?: 'TOTAL' | 'HOURLY'; executionScope?: 'ON_SITE' | 'REMOTE' }>> {
    if (!uuid(input.prijavaId) || !uuid(input.potrebaId) || !positiveInteger(input.ocekivanaVerzija) || !positiveInteger(input.ocekivanaPotrebaRevizija))
      return failure('STALE_RESPONSE_RESOLUTION_UNCONFIRMED', 'Ponovo otvorite prijavu i pregledajte aktuelne podatke.');
    if (input.executionScope!==undefined && (input.akcija==='WITHDRAW' || !input.capacityReview || (input.executionScope!=='ON_SITE' && input.executionScope!=='REMOTE'))) return failure('APPLICATION_EXECUTION_SCOPE_INVALID','Proverite način izvršenja.');
    if (input.executionScope !== undefined && !applicationScopeV2Built())
      return failure(APPLICATION_SCOPE_V2_UNAVAILABLE, APPLICATION_SCOPE_V2_UNAVAILABLE_MESSAGE);
    return readReceipt<{ status: string; version: number; priceBasis?: 'TOTAL' | 'HOURLY'; executionScope?: 'ON_SITE' | 'REMOTE' }>({
      write: true, rpc: input.executionScope ? 'rpc_resolve_stale_response_with_scope_v2' : 'rpc_resolve_stale_response_after_need_edit', args: {
        p_response_id: input.prijavaId,
        p_expected_response_version: input.ocekivanaVerzija,
        p_expected_need_revision: input.ocekivanaPotrebaRevizija,
        p_client_request_id: input.clientRequestId,
        p_action: input.akcija,
        p_covered_slots: input.pokrivenaMesta ?? null,
        p_price_rsd: input.cenaRsd ?? null,
        p_proposed_start_at: input.predlozeniPocetak ?? null,
        p_proposed_end_at: input.predlozeniKraj ?? null,
        p_scope_note: input.napomena ?? null,
        ...(input.capacityReview ? {p_provider_capacity:input.providerCapacity??null,p_expected_capacity_revision:input.capacityReview.revision} : {}),
        ...(input.executionScope?{p_execution_scope:input.executionScope}:{}),
      }, errors: staleApplicationErrors, fallback: 'STALE_RESPONSE_RESOLUTION_FAILED', invalid: 'STALE_RESPONSE_RESOLUTION_UNCONFIRMED',
      decode: raw => {
        const receipt = record(raw);
        const withdrawn = input.akcija === 'WITHDRAW';
        const expectedStatus = withdrawn ? 'WITHDRAWN' : 'SUBMITTED';
        // An ACK belongs to the exact owned command, not just a similar status.
        if (!receipt || receipt.authoritative !== true || typeof receipt.idempotentReplay !== 'boolean'
          || !sameId(receipt.responseId, input.prijavaId) || !sameId(receipt.needId, input.potrebaId)
          || receipt.needRevision !== input.ocekivanaPotrebaRevizija || receipt.action !== input.akcija
          || receipt.status !== expectedStatus || !positiveInteger(receipt.version)
          || receipt.version !== input.ocekivanaVerzija + (withdrawn ? 0 : 1) || receipt.executionScope!==input.executionScope) return null;
        const basis = receipt.applicationPriceBasis;
        if (!withdrawn && ((basis !== 'TOTAL' && basis !== 'HOURLY') || receipt.currency !== 'RSD')) return null;
        if (input.akcija === 'UPDATE' && (receipt.priceRsd !== input.cenaRsd || receipt.coveredSlots !== input.pokrivenaMesta)) return null;
        if (input.capacityReview && !withdrawn) {
          const cap = record(receipt.providerCapacity);
          if (!cap || !sameId(cap.categoryId,input.capacityReview.categoryId) || !positiveInteger(cap.revision)
            || (cap.capacity!=='PRIVATE' && cap.capacity!=='BUSINESS')
            || (input.providerCapacity ? cap.capacity!==input.providerCapacity : cap.revision!==input.capacityReview.revision)) return null;
        }
        return { status: expectedStatus, version: receipt.version,
          ...(basis === 'TOTAL' || basis === 'HOURLY' ? {priceBasis: basis} : {}),
          ...(input.executionScope ? {executionScope: input.executionScope} : {}) };
      },
    });
  },
};
