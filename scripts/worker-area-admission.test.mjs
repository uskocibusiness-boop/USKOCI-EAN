import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { guardWorkerAreaOutput, workerAreaFailureReply } from '../supabase/functions/_shared/workerAreaAdmission.mjs';
import { WORKER_AREA_LIMIT } from '../supabase/functions/_shared/workerRegions.mjs';
import { parseWorkerAreaRequests, resolveWorkerAreaRows } from '../supabase/functions/_shared/workerAreaResolver.mjs';

const area = city => ({ kind: 'CITY', countryCode: 'RS', query: city, radiusKm: null });
// Distinct capitalized place names, more than the area limit.
const many = Array.from({ length: WORKER_AREA_LIMIT + 1 }, (_, i) => `Mesto${String.fromCharCode(65 + (i % 26))}${String.fromCharCode(97 + Math.floor(i / 26))}`);

describe('A failed area check is stated from its structured result (ROOT MASTER 09.12.2026)', () => {
  it('names the place that was not found, whatever Gemini wrote; the text stays in history for the next turn', () => {
    const reply = workerAreaFailureReply('WORKER_AREA_UNRESOLVED', 'Petrovac na Mlavi');
    assert.match(reply, /^Mesto „Petrovac na Mlavi“ nije pronađeno u Srbiji, pa područje rada nije promenjeno\./);
    assert.doesNotMatch(reply, /Zabeležio/);
  });
  it('an invalid list or an unknown place asks for a city, region or distance; an outage stays a technical status', () => {
    for (const [code, place] of [['WORKER_AREA_INVALID', undefined], ['WORKER_AREA_UNRESOLVED', undefined], ['WORKER_AREA_UNRESOLVED', ' ']])
      assert.match(workerAreaFailureReply(code, place), /^Područje rada nije promenjeno\. Navedite grad, regiju ili udaljenost do 200 km/);
    assert.match(workerAreaFailureReply('WORKER_AREA_UNAVAILABLE', 'Beograd'), /trenutno nije dostupna/);
  });
  it('a real ambiguous place asks which municipality, rather than claiming it does not exist', () => {
    const reply = workerAreaFailureReply('WORKER_AREA_AMBIGUOUS', 'Kamenica');
    assert.match(reply, /više mesta sa nazivom „Kamenica“/);
    assert.match(reply, /opštinu ili obližnji grad/);
    assert.doesNotMatch(reply, /nije pronađeno/);
  });
  it('the resolver reports which requested place was not found', async () => {
    const { resolveWorkerAreas } = await import('../supabase/functions/_shared/workerAreaResolver.mjs');
    const requestJson = async () => ({ ok: true, status: 200, data: [] });
    await assert.rejects(resolveWorkerAreas([{ kind: 'CITY', countryCode: 'RS', query: 'Nepostojeće Mesto', radiusKm: null }],
      { token: 'x', requestJson, signal: new AbortController().signal }),
      error => error.message === 'WORKER_AREA_UNRESOLVED' && error.place === 'Nepostojeće Mesto');
  });
  it('does not classify or rewrite descriptive biography by place names', () => {
    const context = { candidate: { bio: '', workAreas: [{ kind: 'CITY', countryCode: 'RS', city: 'Novi Sad', label: 'Novi Sad' }] } };
    const bio = text => guardWorkerAreaOutput({ safety: 'ALLOW', assistantMessage: 'U redu.', patch: { bio: text } }, 'Dodajte krečenje.', context).patch.bio;
    assert.equal(bio('Krečim stanove. Radim u Novom Sadu i okolini.'), 'Krečim stanove. Radim u Novom Sadu i okolini.');
    assert.equal(bio('Novinar sam, sadim cveće.'), 'Novinar sam, sadim cveće.');
    const region = guardWorkerAreaOutput({ safety: 'ALLOW', assistantMessage: 'U redu.', patch: { bio: 'Pokrivam celu Vojvodinu, krečim stanove.',
      areaRequests: [{ kind: 'REGION', countryCode: 'RS', query: 'RS-VO', radiusKm: null }] } }, 'Radim po celoj Vojvodini.', context);
    assert.equal(region.patch.bio, 'Pokrivam celu Vojvodinu, krečim stanove.');
  });
});

describe('Worker area admission respects the area limit without silent loss', () => {
  it('six cities are a normal list now (owner decision 22.11.2026: no five-city limit)', () => {
    const six = ['Novi Sad', 'Beograd', 'Niš', 'Kragujevac', 'Subotica', 'Pančevo'];
    const output = { safety: 'ALLOW', assistantMessage: 'Zabeležio sam gradove.', patch: { skills: ['Selidbe'], areaRequests: six.map(area) } };
    const result = guardWorkerAreaOutput(output, 'Radim u Novom Sadu, Beogradu, Nišu, Kragujevcu, Subotici i Pančevu.',
      { candidate: { skills: ['Selidbe'], workAreas: [] } });
    assert.deepEqual(result, output);
  });

  it('a region is kept as a region and never widened to all of Serbia', () => {
    const output = { safety: 'ALLOW', assistantMessage: 'Zabeležio sam celu Vojvodinu.', patch: { skills: ['Krečenje'],
      areaRequests: [{ kind: 'REGION', countryCode: 'RS', query: 'RS-VO', radiusKm: null }] } };
    const result = guardWorkerAreaOutput(output, 'Radim po celoj Vojvodini', { candidate: { skills: ['Krečenje'], workAreas: [] } });
    assert.deepEqual(result, output);
    const silent = guardWorkerAreaOutput({ safety: 'ALLOW', assistantMessage: 'U redu.', patch: { skills: ['Krečenje'] } },
      'Radim po celoj Vojvodini', { candidate: { skills: ['Krečenje'], workAreas: [] } });
    assert.equal((silent.patch.areaRequests ?? []).some(a => a.kind === 'COUNTRY'), false);
  });

  // Owner, 23.11.2026: the server no longer counts places in the person's words; Gemini sends the complete list.
  it('asks which places to keep when the area list itself is over the limit', () => {
    const output = {
      safety: 'ALLOW',
      assistantMessage: 'Zabeležio sam gradove.',
      patch: { bio: 'Radim selidbe u Novom Sadu i Beogradu.', skills: ['Selidbe'], areaRequests: many.map(area) },
    };
    const result = guardWorkerAreaOutput(output, 'Radim u ' + many.join(', ') + '.', { candidate: { skills: ['Selidbe'], workAreas: [] } });
    assert.equal(result.safety, 'CLARIFY');
    assert.equal(Object.hasOwn(result.patch, 'areaRequests'), false);
    assert.equal(result.patch.bio, output.patch.bio);
    assert.deepEqual(result.patch.skills, ['Selidbe']);
    assert.match(result.assistantMessage, new RegExp(`najviše ${WORKER_AREA_LIMIT} mesta`, 'u'));
  });

  it('does not mistake any number in a message for confirmed radius evidence', () => {
    const output = km => ({ safety: 'ALLOW', assistantMessage: 'Zabeležio sam.', patch: { skills: ['Selidbe'],
      areaRequests: [{ kind: 'RADIUS', countryCode: 'RS', query: 'Novi Sad', radiusKm: km }] } });
    const context = { candidate: { skills: ['Selidbe'], workAreas: [] } };
    const priceOnly = guardWorkerAreaOutput(output(50), 'Cena je 50 dinara.', context);
    assert.deepEqual(priceOnly, output(50));
    assert.deepEqual(parseWorkerAreaRequests(priceOnly.patch.areaRequests), priceOnly.patch.areaRequests);
    assert.throws(() => parseWorkerAreaRequests(output(201).patch.areaRequests), /WORKER_AREA_INVALID/);
    const said = guardWorkerAreaOutput(output(30), 'Novi Sad i 30 km oko njega', context);
    assert.equal(said.patch.areaRequests[0].radiusKm, 30);
  });

  it('structured radius proposal does not block independent profile facts', () => {
    const output = { safety: 'ALLOW', assistantMessage: 'Zabeležio sam područje rada.', patch: {
      displayName: 'Milica', skills: ['Selidbe'], bio: 'Radim selidbe.',
      areaRequests: [{ kind: 'RADIUS', countryCode: 'RS', query: 'Novi Sad', radiusKm: 50 }],
    } };
    const result = guardWorkerAreaOutput(output, 'Radim selidbe u Novom Sadu', {
      candidate: { skills: [], bio: '', workAreas: [] },
    });
    assert.equal(result.safety, 'ALLOW');
    assert.deepEqual(result.patch.areaRequests, output.patch.areaRequests);
    assert.equal(result.patch.bio, output.patch.bio);
    assert.equal(result.patch.displayName, 'Milica');
    assert.deepEqual(result.patch.skills, ['Selidbe']);
    const confirmed = guardWorkerAreaOutput(output, 'Radim selidbe u Novom Sadu, do 50 km', {
      candidate: { skills: [], bio: '', workAreas: [] },
    });
    assert.equal(confirmed.patch.bio, output.patch.bio);
    assert.equal(confirmed.patch.areaRequests[0].radiusKm, 50);
    const owned = guardWorkerAreaOutput({ ...output, patch: { ...output.patch, bio: 'Prevoz i selidbe.' } },
      'Radim selidbe u Novom Sadu', { candidate: { skills: [], bio: 'Prevoz i selidbe.', workAreas: [] } });
    assert.equal(owned.patch.bio, 'Prevoz i selidbe.');
  });

  it('keeps an explicit valid multi-city proposal unchanged', () => {
    const output = { safety: 'ALLOW', assistantMessage: 'Ažurirano.', patch: {
      areaRequests: ['Novi Sad', 'Beograd'].map(area),
    } };
    const result = guardWorkerAreaOutput(output, 'Radim u Novom Sadu i Beogradu',
      { candidate: { skills: ['Selidbe'], workAreas: [] } });
    assert.deepEqual(result, output);
  });
});

describe('Live round 23.11.2026: words that are not places never become cities', () => {
  it('"Radim i SEO optimizaciju" adds no areas', () => {
    const output = { safety: 'ALLOW', assistantMessage: 'Dodao sam SEO optimizaciju.', patch: { skills: ['Izrada sajtova', 'SEO optimizacija'] } };
    const result = guardWorkerAreaOutput(output, 'Radim i SEO optimizaciju', { candidate: { skills: ['Izrada sajtova'], workAreas: [] } });
    assert.equal(Object.hasOwn(result.patch, 'areaRequests'), false);
  });
  it('places come from Gemini\'s list; the server does not build them from words', () => {
    const fromText = guardWorkerAreaOutput({ safety: 'ALLOW', assistantMessage: 'Zabeležio sam.', patch: { skills: ['Krečenje'] } },
      'Sombor i Apatin', { candidate: { skills: ['Krečenje'], workAreas: [] } });
    assert.equal(Object.hasOwn(fromText.patch, 'areaRequests'), false);
    const listed = { safety: 'ALLOW', assistantMessage: 'Zabeležio sam Sombor i Apatin.', patch: { skills: ['Krečenje'], areaRequests: [area('Sombor'), area('Apatin')] } };
    assert.deepEqual(guardWorkerAreaOutput(listed, 'Sombor i Apatin', { candidate: { skills: ['Krečenje'], workAreas: [] } }), listed);
  });
});

// AI-11.6c: no geographical identity inference from distance alone.
describe('Worker geocoder keeps distinct same-name OSM objects unresolved',()=>{
  const request={kind:'CITY',countryCode:'RS',query:'Kamenica',radiusKm:null};
  const row=(id,lat='44.1',lon='20.1',type='node')=>({lat,lon,class:'place',type:'village',osm_type:type,osm_id:id,address:{village:'Kamenica',country_code:'rs'}});
  it('several distinct same-name localities cannot collapse inside the old coordinate rectangle',()=>{
    for(const rows of [[row('1'),row('2','44.4','20.4')],[row('1'),row('2')],[row('1'),row('1','44.1','20.1','way')]])assert.throws(()=>resolveWorkerAreaRows(request,rows),/WORKER_AREA_AMBIGUOUS/);
  });
  it('duplicate consistent source rows may collapse, conflicting coordinates cannot',()=>{
    assert.equal(resolveWorkerAreaRows(request,[row('1'),row('1')]).sourceRef,'osm:node:1');
    assert.throws(()=>resolveWorkerAreaRows(request,[row('1'),row('1','44.4')]),/WORKER_AREA_UNAVAILABLE/);
  });
  it('one valid row still resolves and incompatible countries are ignored',()=>{
    const other={...row('2'),address:{village:'Kamenica',country_code:'ba'}};
    const resolved=resolveWorkerAreaRows(request,[other,row('1')]);
    assert.equal(resolved.sourceRef,'osm:node:1');assert.equal(resolved.city,'Kamenica');
    assert.equal(resolved.latitude,44.1);assert.equal(resolved.longitude,20.1);
  });
  it('a later municipality clarification selects only the provider-backed matching place',()=>{
    const valjevo={...row('1'),address:{village:'Kamenica',city:'Valjevo',municipality:'Valjevo',country_code:'rs'}};
    const kraljevo={...row('2','43.9','20.7'),address:{village:'Kamenica',city:'Kraljevo',municipality:'Kraljevo',country_code:'rs'}};
    const clarified={...request,query:'Kamenica, Valjevo'};
    const resolved=resolveWorkerAreaRows(clarified,[kraljevo,valjevo]);
    assert.equal(resolved.sourceRef,'osm:node:1');
    assert.equal(resolved.city,'Kamenica');
    assert.throws(()=>resolveWorkerAreaRows({...request,query:'Kamenica, nepoznata opština'},[kraljevo,valjevo]),/WORKER_AREA_AMBIGUOUS/);
    assert.throws(()=>resolveWorkerAreaRows({...request,query:'Kamenica, Valjevo, drugo'},[valjevo]),/WORKER_AREA_INVALID/);
  });
});

it('verbatim user biography keeps geographic experience without granting work coverage', () => {
  for(const bio of ['Završio sam fakultet u Srbiji.','Radno iskustvo sam stekao u Vojvodini.','Искуство сам стекао у Србији.']) {
    const output={safety:'ALLOW',assistantMessage:'U redu.',patch:{bio}};
    const context={candidate:{bio:'Prethodni opis',workAreas:[]}};
    const result=guardWorkerAreaOutput(output,bio,context);
    assert.equal(result.patch.bio,bio);
    assert.equal(Object.hasOwn(result.patch,'areaRequests'),false);
    assert.deepEqual(context.candidate.workAreas,[]);
  }
});


it('mixed turn preserves complete user-authored biography sentences without granting territory', () => {
  for (const [sentence,service,edit] of [
    ['Završio sam fakultet u Srbiji.', 'Bavim se grafičkim dizajnom.', 'Dodajte grafički dizajn.'],
    ['Искуство сам стекао у Војводини.', 'Бавим се превођењем.', 'Додајте превођење.'],
  ]) {
    const bio=sentence+' '+service;
    const context={candidate:{bio:'Prethodni opis.',workAreas:[]}};
    const output={safety:'ALLOW',assistantMessage:'U redu.',patch:{bio}};
    const result=guardWorkerAreaOutput(output,sentence+' '+edit,context);
    assert.equal(result.patch.bio,bio);
    assert.equal(Object.hasOwn(result.patch,'areaRequests'),false);
    // Descriptive text does not grant structured territory.
    const mixed=guardWorkerAreaOutput({...output,patch:{bio:bio+' Radim širom Srbije.'}},sentence+' '+edit,context);
    assert.equal(mixed.patch.bio,bio+' Radim širom Srbije.');
  }
});


it('area admission leaves the complete generated biography to the biography flow', () => {
  for (const [unsupported,independent] of [
    ['Radim širom Srbije.', 'Pažljivo obrađujem fotografije, video i zvuk.'],
    ['Радим широм Србије.', 'Пажљиво обрађујем фотографије, видео и звук.'],
  ]) {
    const output={safety:'ALLOW',assistantMessage:'U redu.',patch:{bio:unsupported+' '+independent}};
    const context={candidate:{bio:'Prethodni opis.',workAreas:[]}};
    const out=guardWorkerAreaOutput(output,'Bavim se kreativnim poslovima.',context);
    assert.equal(out.patch.bio,unsupported+' '+independent);
    assert.equal(Object.hasOwn(out.patch,'areaRequests'),false);
    assert.deepEqual(context.candidate.workAreas,[]);
  }
});
