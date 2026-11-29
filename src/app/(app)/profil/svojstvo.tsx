import { useCallback, useRef, useState } from 'react';
import { router, useFocusEffect } from 'expo-router';
import { sesijaSada, useSesija } from '../../../store/sesija';
import { noviUuidZahtevId } from '../../../lib/idempotencija';
import { serviceCapacityClientService, providerCapacityPreviewBuilt, type ProviderCapacity, type ServiceCapacityReceipt } from '../../../data/providerCapacityClientService';
import { SettingsAction, SettingsGroup, SettingsIntro, SettingsPanel, SettingsRow, SettingsScreen, SettingsText } from '../../../ui/settings/SettingsPresentation';

const label = (value: ServiceCapacityReceipt['capacity']) => value === 'PRIVATE' ? 'Privatno' : value === 'BUSINESS' ? 'Poslovno' : 'Nije izabrano';
export default function Svojstvo() {
  const { user, accountRevision } = useSesija();
  return <OwnedCapacity key={`${user?.id ?? ''}:${accountRevision}`} />;
}
function OwnedCapacity() {
  const { user, accountRevision } = useSesija();
  const accountId = user?.id;
  const focus = useRef<AbortController | null>(null), inFlight = useRef(false);
  const [services,setServices] = useState<ServiceCapacityReceipt[]|null>(null);
  const [selected,setSelected] = useState<string|null>(null);
  const [choice,setChoice] = useState<ProviderCapacity|null>(null);
  const [busy,setBusy] = useState(false), [message,setMessage] = useState<string|null>(null);
  const owner = (token: AbortController) => focus.current===token && !token.signal.aborted
    && sesijaSada().user?.id===accountId && sesijaSada().accountRevision===accountRevision;
  const read = useCallback(async (token: AbortController) => {
    if (!accountId || inFlight.current || token.signal.aborted) return;
    inFlight.current=true;setBusy(true);setMessage(null);setServices(null);setSelected(null);setChoice(null);
    try {
      const result=await serviceCapacityClientService.read({accountId,accountRevision},token.signal);
      if (focus.current!==token || token.signal.aborted || sesijaSada().user?.id!==accountId || sesijaSada().accountRevision!==accountRevision) return;
      if (result.ok) setServices(result.podatak); else setMessage(result.poruka);
    } finally { if(focus.current===token){inFlight.current=false;setBusy(false);} }
  },[accountId,accountRevision]);
  useFocusEffect(useCallback(()=>{
    const token=new AbortController();focus.current=token;inFlight.current=false;
    setServices(null);setSelected(null);setChoice(null);setBusy(false);setMessage(null);
    if(providerCapacityPreviewBuilt()) void read(token);
    return()=>{token.abort();if(focus.current===token){focus.current=null;inFlight.current=false;}};
  },[read]));
  const current=services?.find(s=>s.categoryId===selected)??null;
  const save=async()=>{
    const token=focus.current;
    if(!token||!owner(token)||!accountId||!current||!choice||inFlight.current||choice===current.capacity) return;
    inFlight.current=true;setBusy(true);setMessage(null);
    try {
      const result=await serviceCapacityClientService.declare({accountId,accountRevision},current,choice,noviUuidZahtevId(),token.signal);
      if(!owner(token))return;
      if(result.ok){setServices(rows=>rows?.map(row=>row.categoryId===result.podatak.categoryId?result.podatak:row)??null);setSelected(null);setChoice(null);setMessage('Izjava je sačuvana.');}
      else {setServices(null);setSelected(null);setChoice(null);setMessage(result.poruka+' Učitajte trenutno stanje pre nove izjave.');}
    } finally {if(owner(token)){inFlight.current=false;setBusy(false);}}
  };
  const back=()=>{if(inFlight.current)return;if(selected){setSelected(null);setChoice(null);return;}if(router.canGoBack())router.back();else router.replace('/profil/podesavanja');};
  if(!providerCapacityPreviewBuilt())return <SettingsScreen title="Svojstvo pružaoca usluge" onBack={back}><SettingsIntro>Ova funkcija trenutno nije dostupna.</SettingsIntro></SettingsScreen>;
  return <SettingsScreen title="Svojstvo pružaoca usluge" onBack={back} disabled={busy}
    footer={current&&choice&&choice!==current.capacity?<SettingsAction label="Sačuvajte izjavu" loading={busy} disabled={busy} onPress={()=>void save()}/>:undefined}>
    <SettingsIntro>Izaberite svojstvo za svaku uslugu jednom. Kasnije ga možete promeniti. Izjava nije potvrda registracije ili stručnosti.</SettingsIntro>
    {current?<SettingsGroup title={current.label}>
      <SettingsText variant="bodyStrong">Trenutno: {label(current.capacity)}</SettingsText>
      <SettingsPanel>
        <SettingsText variant="bodyStrong">Privatno</SettingsText>
        <SettingsText>Ovu uslugu pružate izvan svoje poslovne ili profesionalne delatnosti.</SettingsText>
        <SettingsAction kind={choice==='PRIVATE'?'secondary':'quiet'} label={choice==='PRIVATE'?'Izabrano: privatno':'Izaberite privatno'} disabled={busy} onPress={()=>setChoice('PRIVATE')}/>
      </SettingsPanel>
      <SettingsPanel>
        <SettingsText variant="bodyStrong">Poslovno</SettingsText>
        <SettingsText>Ovu uslugu pružate u okviru poslovne ili profesionalne delatnosti.</SettingsText>
        <SettingsAction kind={choice==='BUSINESS'?'secondary':'quiet'} label={choice==='BUSINESS'?'Izabrano: poslovno':'Izaberite poslovno'} disabled={busy} onPress={()=>setChoice('BUSINESS')}/>
      </SettingsPanel>
    </SettingsGroup>:services?<SettingsGroup title="Vaše potvrđene usluge">
      {services.length===0?<SettingsText>Usluge će biti prikazane kada budu sačuvane i potvrđene u radnom profilu.</SettingsText>:services.map((service,index)=><SettingsRow key={service.categoryId} label={service.label} value={label(service.capacity)} valuePlacement="below" last={index===services.length-1} disabled={busy} onPress={()=>{setSelected(service.categoryId);setChoice(service.capacity==='UNKNOWN'?null:service.capacity);setMessage(null);}}/>)}
    </SettingsGroup>:busy?<SettingsText>Učitavamo…</SettingsText>:<SettingsAction kind="secondary" label="Učitajte trenutno stanje" onPress={()=>{const token=focus.current;if(token)void read(token);}}/>}
    {message?<SettingsText accessibilityLiveRegion="polite">{message}</SettingsText>:null}
    <SettingsText variant="note" tone="muted">DEV provera: prikaz naručiocu i obavezna izjava pre ugovaranja još nisu aktivirani.</SettingsText>
  </SettingsScreen>;
}
