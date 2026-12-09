// Region work areas (owner decision 22.11.2026). Codes and labels mirror the DEV
// functions private.worker_region_districts_v1 / worker_region_label_v1
// (migration 20261122084958); a REGION matches a task inside its districts.
// Mirrored for the app in src/contracts/workerRegions.ts; a test keeps all three equal.
export const WORKER_REGIONS = Object.freeze({
  'RS-VO': 'Cela Vojvodina', 'RS-BG': 'Ceo Beograd',
  'RS-SZ': 'Šumadija i Zapadna Srbija', 'RS-JI': 'Južna i Istočna Srbija',
  'RS-BACKA': 'Bačka', 'RS-BANAT': 'Banat', 'RS-SREM': 'Srem',
  'RS-01': 'Severnobački okrug', 'RS-02': 'Srednjobanatski okrug', 'RS-03': 'Severnobanatski okrug',
  'RS-04': 'Južnobanatski okrug', 'RS-05': 'Zapadnobački okrug', 'RS-06': 'Južnobački okrug',
  'RS-07': 'Sremski okrug', 'RS-08': 'Mačvanski okrug', 'RS-09': 'Kolubarski okrug',
  'RS-10': 'Podunavski okrug', 'RS-11': 'Braničevski okrug', 'RS-12': 'Šumadijski okrug',
  'RS-13': 'Pomoravski okrug', 'RS-14': 'Borski okrug', 'RS-15': 'Zaječarski okrug',
  'RS-16': 'Zlatiborski okrug', 'RS-17': 'Moravički okrug', 'RS-18': 'Raški okrug',
  'RS-19': 'Rasinski okrug', 'RS-20': 'Nišavski okrug', 'RS-21': 'Toplički okrug',
  'RS-22': 'Pirotski okrug', 'RS-23': 'Jablanički okrug', 'RS-24': 'Pčinjski okrug',
});
/** Practical "no limit" for a worker's areas; protects geocoding and matching. */
export const WORKER_AREA_LIMIT = 200;
/** Services on one profile: the same bound as signed review, Save, capacity and application service in SQL. */
// ROOT MASTER 09.12.2026 (Dopune 1–3): no arbitrary business limit on worker services. These are technical
// bounds of one profile document (Gemini context, review screen, JSONB rows), shared by Edge, SQL and the app:
// services per profile, service×mode slots (2 per service) and the byte size of one typed capture/plan list.
export const WORKER_SERVICE_LIMIT = 100;
export const WORKER_SERVICE_MODE_LIMIT = 2 * WORKER_SERVICE_LIMIT;
export const WORKER_CAPTURE_BYTES = 262144;
