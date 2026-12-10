import { WORKER_AREA_LIMIT } from './workerRegions.mjs';

/** A failed area check is stated from its structured result. The message stays in the
 * conversation history, so the next turn's context carries it to Gemini. */
export function workerAreaFailureReply(code, place) {
  if (code === 'WORKER_AREA_AMBIGUOUS') return typeof place === 'string' && place.trim()
    ? `Postoji više mesta sa nazivom „${place.trim()}“. Područje rada nije promenjeno. Koju opštinu ili obližnji grad mislite?`
    : 'Postoji više mesta sa istim nazivom. Područje rada nije promenjeno. Navedite opštinu ili obližnji grad.';
  if (code === 'WORKER_AREA_UNRESOLVED' && typeof place === 'string' && place.trim())
    return `Mesto „${place.trim()}“ nije pronađeno u Srbiji, pa područje rada nije promenjeno. Napišite tačan naziv mesta ili navedite regiju, na primer „cela Vojvodina“.`;
  if (code === 'WORKER_AREA_INVALID' || code === 'WORKER_AREA_UNRESOLVED')
    return 'Područje rada nije promenjeno. Navedite grad, regiju ili udaljenost do 200 km, na primer „Beograd“, „cela Vojvodina“ ili „Novi Sad do 30 km“.';
  return 'Provera područja rada trenutno nije dostupna. Vaša poruka ostaje u razgovoru; prethodno područje i opis ostaju u nacrtu, uz ostale jasne izmene.';
}

/** Admit structured area proposals without interpreting or rewriting biography.
 * The resolver and DB validate area identities and shape. */
export function guardWorkerAreaOutput(output) {
  // REVIEW/BLOCK intentionally freeze the DB candidate. Never downgrade them
  // to CLARIFY, which would make an otherwise ignored patch writable.
  if (!['ALLOW', 'CLARIFY'].includes(output.safety)) return output;
  // Owner, 23.11.2026: Gemini understands where the person works and sends the complete area list (areaRequests).
  // The server never builds or corrects areas from the person's words; the resolver checks every entry (a known
  // region code, a real place in Serbia, a distance of 1–200 km) and asks when a place cannot be found.
  const patch = { ...output.patch };
  // The legacy single location is never written next to the area list.
  delete patch.location;
  const requests = Array.isArray(patch.areaRequests) ? patch.areaRequests : null;
  if (requests && requests.length > WORKER_AREA_LIMIT) {
    delete patch.areaRequests;
    return { ...output, safety: 'CLARIFY', patch,
      assistantMessage: `Profil može da sadrži najviše ${WORKER_AREA_LIMIT} mesta. Možete navesti i celu regiju, na primer celu Vojvodinu. Koja mesta želite da zadržite?` };
  }
  return { ...output, patch };
}
