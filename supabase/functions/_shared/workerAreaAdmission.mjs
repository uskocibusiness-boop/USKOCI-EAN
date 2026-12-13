/** A failed area check is stated from its structured result. The message stays in the
 * conversation history, so the next turn's context carries it to Gemini. */
export function workerAreaFailureReply(code, place) {
  if (code === 'WORKER_AREA_BOUNDARY_UNRESOLVED') return typeof place === 'string' && place.trim()
    ? `Granice mesta „${place.trim()}“ nisu pouzdano dostupne, pa područje rada nije promenjeno. Možete navesti opštinu ili udaljenost do koje radite oko tog mesta.`
    : 'Granice mesta nisu pouzdano dostupne, pa područje rada nije promenjeno. Možete navesti opštinu ili udaljenost do koje radite oko tog mesta.';
  if (code === 'WORKER_AREA_AMBIGUOUS') return typeof place === 'string' && place.trim()
    ? `Postoji više mesta sa nazivom „${place.trim()}“. Područje rada nije promenjeno. Koju opštinu ili obližnji grad mislite?`
    : 'Postoji više mesta sa istim nazivom. Područje rada nije promenjeno. Navedite opštinu ili obližnji grad.';
  if (code === 'WORKER_AREA_UNRESOLVED' && typeof place === 'string' && place.trim())
    return `Mesto „${place.trim()}“ nije pronađeno u Srbiji, pa područje rada nije promenjeno. Napišite tačan naziv mesta ili navedite regiju, na primer „cela Vojvodina“.`;
  if (code === 'WORKER_AREA_INVALID')
    return 'Područje rada nije promenjeno. Predlog područja nije mogao da se proveri; pokušajte ponovo.';
  if (code === 'WORKER_AREA_UNRESOLVED')
    return 'Područje rada nije promenjeno. Navedite tačan naziv mesta ili željenu regiju.';
  return 'Provera područja rada trenutno nije dostupna. Područje rada nije promenjeno; pokušajte ponovo kasnije.';
}
