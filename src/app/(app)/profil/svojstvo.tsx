import { useCallback, useRef, useState } from 'react';
import { router, useFocusEffect } from 'expo-router';
import { sesijaSada, useSesija } from '../../../store/sesija';
import { noviUuidZahtevId } from '../../../lib/idempotencija';
import { providerCapacityClientService, providerCapacityPreviewBuilt, type ProviderCapacity, type ProviderCapacityReceipt } from '../../../data/providerCapacityClientService';
import { SettingsAction, SettingsGroup, SettingsIntro, SettingsPanel, SettingsScreen, SettingsText } from '../../../ui/settings/SettingsPresentation';

const label = (value: ProviderCapacityReceipt['capacity']) => value === 'PRIVATE' ? 'Privatno' : value === 'BUSINESS' ? 'Poslovno' : 'Nije izabrano';
export default function Svojstvo() {
  const { user, accountRevision } = useSesija();
  return <OwnedCapacity key={`${user?.id ?? ''}:${accountRevision}`} />;
}
function OwnedCapacity() {
  const { user, accountRevision } = useSesija();
  const accountId = user?.id;
  const focus = useRef<AbortController | null>(null), inFlight = useRef(false);
  const [current,setCurrent] = useState<ProviderCapacityReceipt|null>(null);
  const [choice,setChoice] = useState<ProviderCapacity|null>(null);
  const [busy,setBusy] = useState(false), [message,setMessage] = useState<string|null>(null);
  const owner = (token: AbortController) => focus.current===token && !token.signal.aborted
    && sesijaSada().user?.id===accountId && sesijaSada().accountRevision===accountRevision;
  const read = useCallback(async (token: AbortController) => {
    if (!accountId || inFlight.current || token.signal.aborted) return;
    inFlight.current=true;setBusy(true);setMessage(null);setCurrent(null);setChoice(null);
    try {
      const result=await providerCapacityClientService.read({accountId,accountRevision},token.signal);
      if (focus.current!==token || token.signal.aborted || sesijaSada().user?.id!==accountId || sesijaSada().accountRevision!==accountRevision) return;
      if (result.ok) setCurrent(result.podatak); else setMessage(result.poruka);
    } finally { if(focus.current===token){inFlight.current=false;setBusy(false);} }
  },[accountId,accountRevision]);
  useFocusEffect(useCallback(()=>{
    const token=new AbortController();focus.current=token;inFlight.current=false;
    setCurrent(null);setChoice(null);setBusy(false);setMessage(null);
    if(providerCapacityPreviewBuilt()) void read(token);
    return()=>{token.abort();if(focus.current===token){focus.current=null;inFlight.current=false;}};
  },[read]));
  const save=async()=>{
    const token=focus.current;
    if(!token||!owner(token)||!accountId||!current||!choice||inFlight.current||choice===current.capacity) return;
    inFlight.current=true;setBusy(true);setMessage(null);
    try {
      const result=await providerCapacityClientService.declare({accountId,accountRevision},choice,current.revision,noviUuidZahtevId(),token.signal);
      if(!owner(token))return;
      if(result.ok){setCurrent(result.podatak);setChoice(null);setMessage('Izjava je sačuvana.');}
      else {setCurrent(null);setChoice(null);setMessage(result.poruka+' Učitajte trenutno stanje pre nove izjave.');}
    } finally {if(owner(token)){inFlight.current=false;setBusy(false);}}
  };
  const back=()=>{if(router.canGoBack())router.back();else router.replace('/profil/podesavanja');};
  if(!providerCapacityPreviewBuilt())return <SettingsScreen title="Svojstvo pružaoca usluge" onBack={back}><SettingsIntro>Ova funkcija trenutno nije dostupna.</SettingsIntro></SettingsScreen>;
  return <SettingsScreen title="Svojstvo pružaoca usluge" onBack={back} disabled={busy}
    footer={current&&choice&&choice!==current.capacity?<SettingsAction label="Sačuvajte izjavu" loading={busy} disabled={busy} onPress={()=>void save()}/>:undefined}>
    <SettingsIntro>Izaberite u kom svojstvu pružate usluge. Izjava nije potvrda registracije ili stručnosti. Možete je promeniti kasnije.</SettingsIntro>
    <SettingsGroup title="Trenutno svojstvo">
      <SettingsPanel><SettingsText variant="bodyStrong">{current?label(current.capacity):busy?'Učitavamo…':'Nije dostupno'}</SettingsText></SettingsPanel>
    </SettingsGroup>
    {current?<SettingsGroup title="Izaberite svojstvo">
      <SettingsPanel>
        <SettingsText variant="bodyStrong">Privatno</SettingsText>
        <SettingsText>Usluge pružate izvan svoje poslovne ili profesionalne delatnosti.</SettingsText>
        <SettingsAction kind={choice==='PRIVATE'?'secondary':'quiet'} label={choice==='PRIVATE'?'Izabrano: privatno':'Izaberite privatno'} disabled={busy} onPress={()=>setChoice('PRIVATE')}/>
      </SettingsPanel>
      <SettingsPanel>
        <SettingsText variant="bodyStrong">Poslovno</SettingsText>
        <SettingsText>Usluge pružate u okviru poslovne ili profesionalne delatnosti. Obavezni poslovni podaci biće potrebni pre ugovaranja.</SettingsText>
        <SettingsAction kind={choice==='BUSINESS'?'secondary':'quiet'} label={choice==='BUSINESS'?'Izabrano: poslovno':'Izaberite poslovno'} disabled={busy} onPress={()=>setChoice('BUSINESS')}/>
      </SettingsPanel>
      <SettingsText variant="note" tone="muted">Testna verzija: izjava za sada ne menja aktivaciju profila, prijave ni Dogovore.</SettingsText>
    </SettingsGroup>:!busy?<SettingsAction kind="secondary" label="Učitajte trenutno stanje" onPress={()=>{const token=focus.current;if(token)void read(token);}}/>:null}
    {message?<SettingsText accessibilityLiveRegion="polite">{message}</SettingsText>:null}
  </SettingsScreen>;
}
