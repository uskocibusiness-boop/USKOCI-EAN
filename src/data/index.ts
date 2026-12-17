import { agreementClientService } from './agreementClientService';
import { applicationClientService } from './applicationClientService';
import { applicationSelectionClientService } from './applicationSelectionClientService';
import { aiNeedV2Production } from './aiNeedV2Production';
import { candidateClientService } from './candidateClientService';
import { contactClientService } from './contactClientService';
import { needClientService } from './needClientService';
import { publicProfileClientService } from './publicProfileClientService';
import { responseClientService } from './responseClientService';
import { supabaseIzvor } from './supabaseIzvor';
import { supabaseKonfigurisan } from './supabaseClient';
import { Izvor } from './ports';
import { homeAgreementsClientService } from './homeAgreementsClientService';

// The app always reads the real server: a build without Supabase configuration fails at start, loudly.
if (!supabaseKonfigurisan()) {
  throw new Error('SUPABASE_NIJE_KONFIGURISAN: postavite EXPO_PUBLIC_SUPABASE_URL i EXPO_PUBLIC_SUPABASE_ANON_KEY.');
}

// Each service below owns its reads and commands. The Supabase adapter supplies
// only the remaining shared operations; AI intake uses its separate V2 boundary.
export const izvor: Izvor = {
  ...supabaseIzvor,
  ...applicationClientService,
  ...applicationSelectionClientService,
  ...candidateClientService,
  ...publicProfileClientService,
  ...contactClientService,
  ...responseClientService,
  ...needClientService,
  ...agreementClientService,
  dogovoriZaPocetnu: homeAgreementsClientService.summary,
};

// The signed conversation/review/Save/publish path uses V2.
export const aiNeedV2Izvor = aiNeedV2Production;
