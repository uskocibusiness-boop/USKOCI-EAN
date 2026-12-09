import { WORKER_AREA_LIMIT, WORKER_REGIONS } from './workerRegions.mjs';
import { workerAreaCityKey } from './workerAreaResolver.mjs';
/**
 * Post-provider admission for the current Worker area list. Gemini proposes
 * the list; the resolver and DB validate it. This guard checks bounds and
 * radius provenance, and keeps territory out of a Gemini-composed bio: a new
 * bio sentence may not name a place of the structured area data or claim a
 * country/region-wide scope. It never reads territory from the person's words.
 */
const cyrillic = Object.fromEntries([
  ['А','A'],['Б','B'],['В','V'],['Г','G'],['Д','D'],['Ђ','Đ'],['Е','E'],['Ж','Ž'],['З','Z'],['И','I'],['Ј','J'],
  ['К','K'],['Л','L'],['Љ','Lj'],['М','M'],['Н','N'],['Њ','Nj'],['О','O'],['П','P'],['Р','R'],['С','S'],['Т','T'],
  ['Ћ','Ć'],['У','U'],['Ф','F'],['Х','H'],['Ц','C'],['Ч','Č'],['Џ','Dž'],['Ш','Š'],
  ['а','a'],['б','b'],['в','v'],['г','g'],['д','d'],['ђ','đ'],['е','e'],['ж','ž'],['з','z'],['и','i'],['ј','j'],
  ['к','k'],['л','l'],['љ','lj'],['м','m'],['н','n'],['њ','nj'],['о','o'],['п','p'],['р','r'],['с','s'],['т','t'],
  ['ћ','ć'],['у','u'],['ф','f'],['х','h'],['ц','c'],['ч','č'],['џ','dž'],['ш','š'],
]);
const normalize = value => String(value ?? '').normalize('NFKC').replace(/[\u0400-\u04ff]/gu, letter => cyrillic[letter] ?? letter)
  .replace(/\s+/gu, ' ').trim();
const broadScope = /(?:^|[^\p{L}])(?:(?:širom\s+)?(?:cela|cele|celoj|celu|ceo|celom|čitava|čitave|čitavoj|čitavu|čitav)|širom|svuda(?:\s+po)?|po\s+(?:celoj|celom)|u\s+(?:celoj|celom)|na\s+(?:području|teritoriji)\s+(?:cele|čitave))?\s*(?:republike?\s+)?(srbija|srbije|srbiji|srbiju|vojvodina|vojvodine|vojvodini|vojvodinu|šumadija|šumadije|šumadiji|balkan|balkana|balkanu|svet|svetu|sveta|država|države|državi|zemlja|zemlje|zemlji|region|regiona|regija|regije|regiji|pokrajina|pokrajine|pokrajini|svuda|bilo gde|gde god)(?=$|[^\p{L}])/iu;
const fold = value => normalize(value).toLocaleLowerCase('sr');
// Place names of the structured area data (this proposal and the owned list), never guessed from text.
const structuredPlaces = (requests, owned) => [
  ...(requests ?? []).map(area => area?.kind === 'REGION' ? WORKER_REGIONS[area.query] : area?.query),
  ...(owned ?? []).flatMap(area => [area?.city, area?.label]),
].filter(name => typeof name === 'string' && name.trim().length >= 2).map(name => fold(name).replace(/ · .*$/u, ''));
const namesPlace = (sentence, places) => {
  const text = ` ${fold(sentence).replace(/[^\p{L}\p{N}]+/gu, ' ')} `;
  // Serbian case endings: the stem of each word of the place name (Novi Sad → "nov… sad…").
  return places.some(place => {
    const words = place.replace(/[^\p{L}\p{N}]+/gu, ' ').trim().split(' ').filter(Boolean);
    if (!words.length) return false;
    const stem = word => word.length > 4 ? word.slice(0, -2) : word.length > 3 ? word.slice(0, -1) : word;
    return new RegExp(` ${words.map(word => stem(word).replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '\\p{L}{0,3}').join(' ')} `, 'u').test(text);
  });
};
const bioAreaClaim = (sentence, places) => broadScope.test(normalize(sentence)) || namesPlace(sentence, places);

/** A failed area check is stated from its structured result. The message stays in the
 * conversation history, so the next turn's context carries it to Gemini. */
export function workerAreaFailureReply(code, place) {
  if (code === 'WORKER_AREA_UNRESOLVED' && typeof place === 'string' && place.trim())
    return `Mesto „${place.trim()}“ nije pronađeno u Srbiji, pa područje rada nije promenjeno. Napišite tačan naziv mesta ili navedite regiju, na primer „cela Vojvodina“.`;
  if (code === 'WORKER_AREA_INVALID' || code === 'WORKER_AREA_UNRESOLVED')
    return 'Područje rada nije promenjeno. Navedite grad, regiju ili udaljenost do 200 km, na primer „Beograd“, „cela Vojvodina“ ili „Novi Sad do 30 km“.';
  return 'Provera područja rada trenutno nije dostupna. Vaša poruka ostaje u razgovoru; prethodno područje i opis ostaju u nacrtu, uz ostale jasne izmene.';
}

/** Pure, post-provider guard. All returned patches still pass the DB validator. */
export function guardWorkerAreaOutput(output, userText, context) {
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
    // A newly composed bio may repeat a rejected area even when its wording
    // evades the bounded area recognizer. Keep only an unchanged owned bio.
    if (typeof patch.bio === 'string' && patch.bio !== context?.candidate?.bio) delete patch.bio;
    return { ...output, safety: 'CLARIFY', patch,
      assistantMessage: `Profil može da sadrži najviše ${WORKER_AREA_LIMIT} mesta. Možete navesti i celu regiju, na primer celu Vojvodinu. Koja mesta želite da zadržite?` };
  }
  // Provenance of a distance: the kilometres were said in this message or are already in the owned area.
  const owned = Array.isArray(context?.candidate?.workAreas) ? context.candidate.workAreas : [];
  const saidNumber = value => new RegExp(`(?:^|[^\\p{N}])${value}(?=$|[^\\p{N}])`, 'u').test(String(userText ?? ''));
  // The old prefix comparison could reuse a radius belonging to a different
  // locality (e.g. Bački Petrovac and Bački Petrovčić are not interchangeable).
  // Use the same exact canonical identity as the resolver, never a guessed stem.
  const ownedRadius = area => {
    const key = workerAreaCityKey(area.query);
    if (!key) return false;
    const matches = owned.filter(own => own?.countryCode === area.countryCode
      && workerAreaCityKey(own.city) === key);
    return matches.length === 1 && matches[0].kind === 'RADIUS' && matches[0].radiusKm === area.radiusKm;
  };
  const unsourcedRadius = requests?.some(area => area?.kind === 'RADIUS' && Number.isInteger(area.radiusKm)
    && !saidNumber(area.radiusKm) && !ownedRadius(area));
  if (unsourcedRadius) {
    delete patch.areaRequests;
    // The entire proposed area list was withheld. A new biography based on it
    // cannot be admitted as an independent fact; other patch fields survive.
    if (typeof patch.bio === 'string' && patch.bio !== context?.candidate?.bio) delete patch.bio;
    return { ...output, safety: 'CLARIFY', patch,
      assistantMessage: 'Do koliko kilometara Vam odgovara da putujete?' };
  }
  // Areas live only in the area list. A bio sentence of Gemini's that claims an area is left out of the bio;
  // unchanged sentences the person already owns stay as they are.
  // A complete verbatim user-authored description is not Gemini inventing
  // territory. Keep it as description only; the resolver/typed area list
  // still exclusively owns work coverage. Rejected area lists above and in
  // the resolver still withhold coupled bio edits.
  if (typeof patch.bio === 'string' && patch.bio.trim() !== String(userText ?? '').trim()) {
    const splitSentences = value => String(value ?? '').trim().split(/(?<=[.!?])\s+/u);
    const authoredSentences = new Set([
      ...splitSentences(context?.candidate?.bio),
      ...splitSentences(userText),
    ]);
    // A complete, verbatim user-authored sentence is descriptive evidence,
    // even when the turn also requests an unrelated service edit. This
    // never grants area authority; rejected structured changes above and
    // downstream still withhold the coupled biography.
    const places = structuredPlaces(requests, owned);
    const sentences = splitSentences(patch.bio);
    let affected = false;
    const admittedSentences = sentences.map(sentence => {
      if (authoredSentences.has(sentence) || !bioAreaClaim(sentence, places)) return sentence;
      affected = true;
      return sentence.split(/[,;]\s*/u).map(part => part.trim().replace(/[.!?]+$/u, ''))
        .filter(part => part && !bioAreaClaim(part, places)).map(part => `${part.charAt(0).toLocaleUpperCase('sr')}${part.slice(1)}.`).join(' ');
    });
    if (affected) {
      const safeBio = admittedSentences.filter(Boolean).join(' ');
      if (safeBio) patch.bio = safeBio; else delete patch.bio;
    }
  }
  return { ...output, patch };
}
