import { agreementClientService } from './agreementClientService';
import { applicationClientService } from './applicationClientService';
import { applicationSelectionClientService } from './applicationSelectionClientService';
import { aiNeedV2Production } from './aiNeedV2Production';
import { candidateClientService } from './candidateClientService';
import { contactClientService } from './contactClientService';
import { lazniIzvor } from './lazniIzvor';
import { needClientService } from './needClientService';
import { publicProfileClientService } from './publicProfileClientService';
import { responseClientService } from './responseClientService';
import { supabaseIzvor } from './supabaseIzvor';
import { supabaseKonfigurisan } from './supabaseClient';
import { workerProfileClientService } from './workerProfileClientService';
import { Izvor } from './ports';
import { homeAttentionClientService } from './homeAttentionClientService';
import { homeAgreementsClientService } from './homeAgreementsClientService';

// Eksplicitna kompoziciona granica.
//
// Lazni izvor je dozvoljen SAMO u testu ili uz izricit DEV prekidac.
// Produkcijski put NIKAD ne pada tiho na lazni izvor: ako Supabase nije
// konfigurisan, puca odmah i glasno, jer bi tiho prebacivanje znacilo da
// aplikacija radi na izmisljenim podacima a niko to ne vidi.

const uTestu = process.env.NODE_ENV === 'test' || process.env.JEST_WORKER_ID !== undefined;
const izricitLazni = process.env.EXPO_PUBLIC_USE_FAKE_SOURCE === '1';

const koristiLazniIzvor = uTestu || izricitLazni;

if (!koristiLazniIzvor && !supabaseKonfigurisan()) {
  throw new Error(
    'SUPABASE_NIJE_KONFIGURISAN: produkcijski put ne sme da padne na lazni izvor. ' +
      'Postavite EXPO_PUBLIC_SUPABASE_URL i EXPO_PUBLIC_SUPABASE_ANON_KEY, ' +
      'ili za DEV eksplicitno EXPO_PUBLIC_USE_FAKE_SOURCE=1.',
  );
}

// Each service below owns its reads and commands. The Supabase adapter supplies
// only the remaining shared operations; AI intake uses its separate V2 boundary.
const produkcijskiIzvor: Izvor = {
  ...supabaseIzvor,
  ...applicationClientService,
  ...applicationSelectionClientService,
  ...candidateClientService,
  ...workerProfileClientService,
  ...publicProfileClientService,
  ...contactClientService,
  ...responseClientService,
  ...needClientService,
  ...agreementClientService,
  ...homeAttentionClientService,
  dogovoriZaPocetnu: homeAgreementsClientService.summary,
  podsetniciDogovoraZaPocetnu: homeAgreementsClientService.promptsPage,
  poreklo: 'supabase',
};

export const izvor: Izvor = koristiLazniIzvor ? lazniIzvor : produkcijskiIzvor;

// The signed conversation/review/Save/publish path always uses V2, including
// when the non-AI test/demo source is selected explicitly.
export const aiNeedV2Izvor = aiNeedV2Production;
