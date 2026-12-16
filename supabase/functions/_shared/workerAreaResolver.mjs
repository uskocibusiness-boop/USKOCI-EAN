/** Server-only area resolution. Provider IDs identify a frozen OSM snapshot;
 * no client coordinates or LLM coordinates become work territory. */
import { WORKER_AREA_LIMIT, WORKER_REGIONS } from './workerRegions.mjs';
export const workerAreaRequestSchema={type:'ARRAY',maxItems:WORKER_AREA_LIMIT,description:'Complete desired ON_SITE area list, only when changed. COUNTRY RS, REGION code, CITY, or RADIUS with explicit km. Never a home/GPS point. Omit for unchanged/online-only scope.',items:{type:'OBJECT',properties:{kind:{type:'STRING',enum:['COUNTRY','REGION','CITY','RADIUS']},countryCode:{type:'STRING',enum:['RS']},query:{type:'STRING',description:'Nominative locality name; if the person clarified an ambiguous place, use "locality, municipality/nearby city". No private address. Region code for REGION. Empty for COUNTRY.'},radiusKm:{type:'INTEGER',nullable:true}},required:['kind','countryCode','query','radiusKm']}};
const keys=(v,k)=>v&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).length===k.length&&k.every(x=>Object.hasOwn(v,x));
const cyr='абвгдђежзијклмнопрстћуфхцчш',latin='abvgddezzijklmnoprstcufhccs';
const cityKey=s=>String(s??'').normalize('NFKC').trim().toLocaleLowerCase('sr').replace(/љ/g,'lj').replace(/њ/g,'nj').replace(/џ/g,'dz')
 .replace(/[абвгдђежзијклмнопрстћуфхцчш]/g,ch=>latin[cyr.indexOf(ch)]).replace(/đ/g,'d').normalize('NFD').replace(/\p{M}/gu,'')
 .replace(/^(?:gradska opstina|opstina|grad)\s+/u,'').replace(/^belgrade$/u,'beograd').replace(/\s+/gu,' ');
// The admission and resolver must compare the same canonical locality identity.
export { cityKey as workerAreaCityKey };
export function parseWorkerAreaRequests(raw){
 if(!Array.isArray(raw)||raw.length<1||raw.length>WORKER_AREA_LIMIT)throw Error('WORKER_AREA_INVALID');
 return raw.map(a=>{
  if(!keys(a,['kind','countryCode','query','radiusKm'])||a.countryCode!=='RS'||!['COUNTRY','REGION','CITY','RADIUS'].includes(a.kind)
   ||typeof a.query!=='string'||a.query.length>160||/[\u0000-\u001f\u007f]/u.test(a.query))throw Error('WORKER_AREA_INVALID');
  if(a.kind==='REGION'){
   if(!Object.hasOwn(WORKER_REGIONS,a.query.trim())||a.radiusKm!==null)throw Error('WORKER_AREA_INVALID');
   return {...a,query:a.query.trim()};
  }
  if(a.kind==='COUNTRY'?(raw.length!==1||a.query!==''||a.radiusKm!==null)
    :(a.query.trim().length<2||/[0-9]/u.test(a.query)||(a.kind==='CITY'?a.radiusKm!==null:!Number.isInteger(a.radiusKm)||a.radiusKm<1||a.radiusKm>200)))throw Error('WORKER_AREA_INVALID');
  return {...a,query:a.query.trim()};
 });
}
export function resolveWorkerAreaRows(request,raw){
 // A malformed provider reply is an unavailable lookup, not evidence that the
 // worker gave an unclear city. Only a valid result set may ask for clarification.
 if(!Array.isArray(raw)||raw.length>5)throw Error('WORKER_AREA_UNAVAILABLE');
 const [locality,qualifier,...extra]=request.query.split(',').map(part=>part.trim());
 if(!locality||extra.length||qualifier==='')throw Error('WORKER_AREA_INVALID');
 const candidates=[];
 let localityFound=false;
 for(const row of raw){
  if(!row||typeof row!=='object'||!row.address||row.address.country_code?.toLowerCase()!=='rs')continue;
  // Only a locality object qualifies; a street address carrying a city does not.
  if(!['city','town','village','municipality','administrative'].includes(row.type)||!['place','boundary'].includes(row.class))continue;
  // A municipal seat comes as town "Bačka Palanka" with city "Opština Bačka Palanka": take the name that is the asked locality.
  const city=[row.address[row.type],row.address.city,row.address.town,row.address.village,row.address.municipality]
   .find(name=>typeof name==='string'&&cityKey(name)===cityKey(locality));
  if(typeof city!=='string'||city.length<2||city.length>160||/[\u0000-\u001f\u007f]/u.test(city))continue;
  if(!['node','way','relation'].includes(row.osm_type)||!String(row.osm_id??'').match(/^[1-9][0-9]{0,19}$/))continue;
  const lat=Number(row.lat),lng=Number(row.lon);
  if(typeof row.lat!=='string'||typeof row.lon!=='string'||!Number.isFinite(lat)||!Number.isFinite(lng)||Math.abs(lat)>90||Math.abs(lng)>180)continue;
  // Equal names can describe different towns. Proximity alone is not proof of identity.
  if(cityKey(city)!==cityKey(locality))continue;
  localityFound=true;
  // The provider's administrative identity, not a similar name or nearby
  // coordinates, selects one of several same-name places.
  if(qualifier&&!['municipality','city','town','county','state_district','state'].some(key=>
    typeof row.address[key]==='string'&&cityKey(row.address[key])===cityKey(qualifier)))continue;
  const cleanCity=city.replace(/^(?:Gradska opština|Opština|Grad)\s+/iu,'').trim();
  const finalCity=cleanCity.length>=2?cleanCity:city;
  candidates.push({kind:request.kind,countryCode:'RS',city:finalCity,
   label:request.kind==='CITY'?finalCity:`${finalCity} · do ${request.radiusKm} km`,
   sourceRef:`osm:${row.osm_type}:${row.osm_id}`,latitude:Math.round(lat*100)/100,longitude:Math.round(lng*100)/100,radiusKm:request.radiusKm,
   isPlace:row.class==='place',isRelation:row.osm_type==='relation'});
 }
 if(candidates.length===0)throw Error(qualifier&&localityFound?'WORKER_AREA_AMBIGUOUS':'WORKER_AREA_UNRESOLVED');
 const first=candidates[0];
 // Multiple rows may represent the same provider object; never collapse
 // different OSM identities using a broad coordinate rectangle.
 if(candidates.some(c=>c.sourceRef!==first.sourceRef))throw Error('WORKER_AREA_AMBIGUOUS');
 // A single provider identity with conflicting coordinates is an unreliable
 // provider response, not evidence of two different places.
 if(candidates.some(c=>c.latitude!==first.latitude||c.longitude!==first.longitude))throw Error('WORKER_AREA_UNAVAILABLE');
 const {isPlace,isRelation,...res}=first;
 return res;
}
// A free LocationIQ key allows two lookups/second. A single worker turn can
// contain up to five CITY/RADIUS areas: never burst them with Promise.all.
// This is per-turn pacing, not a distributed cross-worker rate limiter; one
// bounded 429 retry handles a concurrent request from another isolate/client.
const LOOKUP_GAP_MS=600;
// WI-31: one turn's lookups share a total deadline (it was up to ~45 s: 5 x 7 s + pacing + a 429 retry). Past it the
// turn fails as WORKER_AREA_UNAVAILABLE, the same honest reply as a geocoder outage; the prior area and bio stay.
export const WORKER_AREA_LOOKUP_DEADLINE_MS=12000;
const MIN_LOOKUP_MS=500;
function waitLookupGap(ms,signal){
 if(signal?.aborted)return Promise.reject(Error('WORKER_AI_CANCELLED'));
 if(ms<=0)return Promise.resolve();
 return new Promise((resolve,reject)=>{
  let timer;
  const aborted=()=>{clearTimeout(timer);signal?.removeEventListener('abort',aborted);reject(Error('WORKER_AI_CANCELLED'));};
  timer=setTimeout(()=>{signal?.removeEventListener('abort',aborted);resolve();},ms);
  signal?.addEventListener('abort',aborted,{once:true});
  if(signal?.aborted)aborted();
 });
}
export async function resolveWorkerAreas(raw,{token,requestJson,signal,deadlineMs=WORKER_AREA_LOOKUP_DEADLINE_MS,
 ownedAreas=/** @type {ReadonlyArray<import('../../../src/contracts/workerAreas.ts').WorkerArea>} */([])}){
 const requests=parseWorkerAreaRequests(raw);
 const areas=[];
 let lastProviderStart=0,rateRetryUsed=false;
 const deadline=Date.now()+deadlineMs;
 const remainingFor=wait=>{
  const left=deadline-Date.now()-Math.max(0,wait);
  if(left<MIN_LOOKUP_MS){console.warn('WORKER_AREA_LOOKUP','DEADLINE');throw Error('WORKER_AREA_UNAVAILABLE');}
  return left;
 };
 for(const a of requests){
  if(signal?.aborted)throw Error('WORKER_AI_CANCELLED');
  if(a.kind==='COUNTRY'){
   areas.push({kind:'COUNTRY',countryCode:'RS',label:'Cela Srbija',city:null,sourceRef:null,latitude:null,longitude:null,radiusKm:null});
   continue;
  }
  // A region is matched by the database from district boundaries: no lookup.
  if(a.kind==='REGION'){
   areas.push({kind:'REGION',countryCode:'RS',label:WORKER_REGIONS[a.query],city:null,sourceRef:'region:'+a.query,latitude:null,longitude:null,radiusKm:null});
   continue;
  }
  // Reuse an already-owned signed OSM identity. No new provider query,
  // invented geocoding result, widened radius or new consent.
  const sameCity=ownedAreas.filter(area=>area.countryCode===a.countryCode&&cityKey(area.city)===cityKey(a.query));
  if(sameCity.length===1&&sameCity[0].kind===a.kind&&sameCity[0].radiusKm===a.radiusKm){
   areas.push({...sameCity[0]});continue;
  }
  if(!token){console.warn('WORKER_AREA_LOOKUP','TOKEN_MISSING');throw Error('WORKER_AREA_UNAVAILABLE');}
  const url=new URL('https://eu1.locationiq.com/v1/search');
  // A persisted sourceRef must be an OSM object supported by exact Lookup.
  // LocationIQ's source=v1n selects that upstream, excluding alternate sources.
  for(const [key,value] of Object.entries({key:token,q:a.query,source:'v1n',format:'json',countrycodes:'rs',addressdetails:'1',limit:'5','accept-language':'sr-Latn'}))url.searchParams.set(key,value);
  for(;;){
   const gap=Math.max(0,lastProviderStart+LOOKUP_GAP_MS-Date.now());
   remainingFor(gap);
   await waitLookupGap(gap,signal);
   if(signal?.aborted)throw Error('WORKER_AI_CANCELLED');
   const timeoutMs=Math.min(7000,remainingFor(0));
   lastProviderStart=Date.now();
   let response;
   try{response=await requestJson(url.toString(),{method:'GET'},131072,timeoutMs,signal);}
   catch(error){
    if(signal?.aborted)throw error;
    console.warn('WORKER_AREA_LOOKUP','TRANSPORT');
    throw Error('WORKER_AREA_UNAVAILABLE');
   }
   if(response?.ok){
    // The unresolved place travels with the error: the reply names it and it stays in the conversation history,
    // so the next turn's context tells Gemini exactly which place was not found (no text guessing afterwards).
    try{areas.push(resolveWorkerAreaRows(a,response.data));}
    catch(error){if(error instanceof Error&&['WORKER_AREA_UNRESOLVED','WORKER_AREA_AMBIGUOUS'].includes(error.message))error.place=a.query;throw error;}
    break;
   }
   if(response?.status===429&&!rateRetryUsed){
    rateRetryUsed=true;
    console.warn('WORKER_AREA_LOOKUP','RATE_LIMIT_RETRY');
    remainingFor(1100);
    await waitLookupGap(1100,signal);
    continue;
   }
   // Do not print URLs (they include the key), locality text, IPs or provider bodies.
   console.warn('WORKER_AREA_LOOKUP',response?.status===429?'RATE_LIMIT':'UPSTREAM');
   throw Error('WORKER_AREA_UNAVAILABLE');
  }
 }
 // All-or-nothing: the caller's signed draft cannot gain half a territory.
 if(new Set(areas.map(a=>a.sourceRef??a.countryCode)).size!==areas.length)throw Error('WORKER_AREA_INVALID');
 return areas;
}
