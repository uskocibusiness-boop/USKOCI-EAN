import type { ReactNode } from 'react';
import { workerAreasLabel } from '../../contracts/workerAreas';
import { serviceHandoffText } from '../../contracts/serviceHandoff';
import { workerProviderCapacityLabel } from '../../contracts/workerProviderCapacityReview';
import { StyleSheet, View } from 'react-native';
import type { WorkerAiReview } from '../../data/workerAiClientService';
import { T } from '../Text';
import { Press } from '../Press';
import { Glyph } from '../system/Glyph';
import { FactArt, type FactArtKind, type FactArtRole } from '../system/FactArt';
import { ClockArt } from '../system/ClockArt';
import { layout } from '../system/layout';
import { sys } from '../system/tokens';
import { classificationPreparationMessage } from '../../features/ai/intake/intakeReviewReadiness';
import { V2Action } from '../v2/V2Action';
import { FactChoiceEditor } from '../v2/FactChoiceEditor';
import { cityLabel } from '../profile/cityLabel';
import { ResolvedPinMap } from '../location/ResolvedPinMap';
import { displayedPinPosition } from '../location/ResolvedPinMap.types';
import { WORKER_PART_TITLE, type WorkerAiPart } from './workerProfileFacts';

/** One word for nothing given (2026-09-24): three different empty words read as three different states. */
const EMPTY='Nije navedeno';
const artRole=(kind:FactArtKind):FactArtRole => kind==='pin'||kind==='map'||kind==='remote'?'location'
  :kind==='clock'||kind==='calendar'?'time':kind==='tool'||kind==='vehicle'||kind==='tasks'?'skills'
    :kind==='person'||kind==='users'?'people':'ai';
/** A fact of the review beside its picture, at reading size. */
function Fact({art,children,quiet=false}:{art:FactArtKind;children:string;quiet?:boolean}){
  return <View style={s.fact}>{art==='clock'?<ClockArt size={24}/>:<FactArt kind={art} size={24} cut="art" role={artRole(art)}/>}
    <T selectable variant="body" style={[s.grow,quiet?s.muted:s.ink]}>{children}</T></View>;
}
/** Facts are read together; one correction action returns to their shared conversation. */
function ReviewGroup({part,children}:{part:WorkerAiPart;children:ReactNode}){
  const title=WORKER_PART_TITLE[part];
  return <View testID={`worker-review-${part}`} style={s.group}>
    <View style={s.groupHead}>
      <T accessibilityRole="header" variant="bodyStrong" style={[s.grow,s.ink]}>{title}</T>
    </View>
    <View style={s.groupBody}>{children}</View>
  </View>;
}

/** Owner 2026-10-07: the interview ends by saying what the profile is for — ink with the bell, not grey small print. */
// Notifications are about NEW tasks only (Dopuna 10 t.10); open tasks published earlier are in "Zadaci · Za mene".
export const WORKER_PROFILE_NOTIFICATIONS_NOTE='Zadatke povezujemo sa potvrđenim uslugama, načinom rada i područjem. Termin dogovarate za konkretan zadatak. Obaveštenja birate Vi.';
export const WORKER_PROFILE_PENDING_NOTIFICATIONS_NOTE='Automatska obaveštenja za ove usluge još nisu spremna. Čuvanje profila samo po sebi ne potvrđuje povezivanje sa zadacima.';
export function WorkerAiNotificationsNote({matchingReady=false}:{matchingReady?:boolean}={}){
  return <View style={s.noteBox}><FactArt kind="bell" size={24} cut="art"/>
    <T testID="worker-review-notifications-note" variant="note" style={[s.grow,s.ink]}>{matchingReady?WORKER_PROFILE_NOTIFICATIONS_NOTE:WORKER_PROFILE_PENDING_NOTIFICATIONS_NOTE}</T></View>;
}
/** The server names the missing name "Ime"; it is the name of the ACCOUNT now (owner, 8 Oct 2026), so that is what the person is told to add. */
const missingLabel=(label:string)=>label==='Ime'?'Ime naloga':label;
/**
 * Frozen personal-profile review: services, territory and the proposed description, with one AI correction action.
 * Nothing here is a location editor: the
 * map is the frozen approximate centre, and every correction returns to the same conversation and a fresh review.
 *
 * There is no row for the name: the profile is saved under the name of the account (owner, 8 Oct 2026: one name for everything), which the route puts into
 * the proposal before the review is made. Only when the account has no name at all does the review say so, with `onAddName` leading to the one place
 * it is written ("Lični podaci").
 */
export function WorkerAiReviewDetails({review,onEdit,onServiceAction,editDisabled=false,onAddName}:{review:WorkerAiReview;
  /** Change or remove one service through the same conversation. */ onServiceAction?:(skill:string,kind:'edit'|'remove')=>void;
  /** Returns to the same AI conversation without sending or changing a fact. */
  onEdit?:()=>void;editDisabled?:boolean;
  /** The way to "Lični podaci" when the account has no name; without it the missing name is only said. */ onAddName?:()=>void}){
  const p=review.profile;
  const point=displayedPinPosition(p.location.approximatePosition,true);
  // A country alone is not a profile city. REMOTE-only work can have no city.
  const city=p.location.city.trim();
  const place=city?[cityLabel(city),p.location.operatingCountryCode].filter(Boolean).join(' · '):'';
  const confirmedModes=review.classificationState==='READY'?review.reviewedServiceModes??[]:[];
  const onSite=confirmedModes.some(item=>item.mode==='ON_SITE'),remote=confirmedModes.some(item=>item.mode==='REMOTE');
  const pendingActivation=review.missingRequired.includes('Potvrda usluga za rad na daljinu');
  const missingFacts=review.missingRequired.filter(label=>label!=='Potvrda usluga za rad na daljinu');
  return <View style={s.review}>
    {p.skills.length===0&&review.canAccept?<View style={s.reviewNotice}><FactArt kind="info" size={24} cut="art" role="waiting"/>
      <T accessibilityRole="alert" variant="body" style={[s.grow,s.ink]}>Uklonićete sve usluge iz radnog profila. Nećete dobijati nove preporuke za zadatke. Postojeći Dogovori i ocene ostaju.</T></View>:null}
    {missingFacts.length?<View style={s.reviewNotice}><FactArt kind="info" size={24} cut="art" role="waiting"/>
      <T accessibilityRole="alert" variant="body" style={[s.grow,s.ink]}>Dopunite: {missingFacts.map(missingLabel).join(', ')}.</T></View>:null}
    {pendingActivation?<View style={s.reviewNotice}><FactArt kind="info" size={24} cut="art" role="waiting"/>
      <T accessibilityRole="alert" variant="body" style={[s.grow,s.ink]}>Aktivacija čeka potvrdu usluga za rad na daljinu. Za čuvanje bez aktivacije izaberite „Nacrt“.</T></View>:null}
    {review.missingRequired.includes('Ime')&&onAddName?<V2Action label="Dodajte ime" kind="secondary" compact onPress={onAddName} style={s.addName}/>:null}
    <ReviewGroup part="skills">
      {p.skills.length?<View style={s.services}>{p.skills.map((skill,index)=>{
        // Scope shown here is part of the server-digested review, not a client
        // inference or a second approval form. Unclassified skills show no fake scope.
        const scopes=confirmedModes.filter(item=>item.service===skill).map(item=>item.mode==='ON_SITE'?'Na lokaciji':'Na daljinu');
        const capacity=workerProviderCapacityLabel(review.reviewedProviderCapacities?.find(item=>item.service===skill)?.capacity);
        const handoff=review.classificationState==='READY'
          ?serviceHandoffText(review.classificationCandidates?.find(item=>item.service===skill&&item.mode==='REMOTE')?.handoff):null;
        return <View key={`${index}:${skill}`} testID="worker-review-service" style={s.service}>
          <View style={s.serviceHead}>
            <T selectable variant="body" style={[s.ink,s.grow]}>{skill}</T>
            {onServiceAction?<>
              <Press accessibilityRole="button" accessibilityLabel={`Izmenite uslugu ${skill}`} disabled={editDisabled}
                onPress={()=>{if(!editDisabled)onServiceAction(skill,'edit');}} style={s.serviceIcon}><Glyph name="edit" size={20} tone="muted"/></Press>
              <Press accessibilityRole="button" accessibilityLabel={`Uklonite uslugu ${skill}`} disabled={editDisabled}
                onPress={()=>{if(!editDisabled)onServiceAction(skill,'remove');}} style={s.serviceIcon}><Glyph name="trash" size={20} tone="muted"/></Press>
            </>:null}
          </View>
          {scopes.length||capacity?<T testID="worker-review-mode-capacity" variant="note" tone="muted">{[...scopes,...(capacity?[capacity]:[])].join(' · ')}</T>:null}
          {handoff?<T testID="worker-review-handoff" variant="note" tone="muted">{handoff}</T>:null}
        </View>;
      })}</View>:<T variant="body" tone="muted">{EMPTY}</T>}
      {/* The person reviews offered work above. Catalog proposals/IDs/reasons
          remain in the signed receipt and do not become a second user choice. */}
      {review.classificationState&&review.classificationState!=='READY'
        ?<T testID="worker-classification-pending" variant="note" tone="muted">
          {classificationPreparationMessage(review.classificationState)}
        </T>:null}
    </ReviewGroup>
    <ReviewGroup part="area">
      {/* Legacy area facts cannot authorize an on-site visit without signed ON_SITE modes. */}
      {onSite && !!p.workAreas?.length?<>
        <Fact art="pin">{workerAreasLabel(p.workAreas)}</Fact>
      </>:<>{place||onSite?<Fact art="pin" quiet={!place}>{place
        ?onSite
          ?`${place} · do ${p.location.radiusKm} km`
          :`${place} · grad profila`
        :EMPTY}</Fact>:null}
      {remote?<Fact art="remote">Na daljinu</Fact>:null}
      {onSite&&point?<ResolvedPinMap coarse disabled height={220} position={point}
        scopeKey={`worker-review:${review.accountId}:${review.profileId}:${review.reviewId}:${review.revision}`}
        onChoose={()=>{ /* Frozen review, never a location editor. */ }}/>:null}
      </>}
    </ReviewGroup>
    <ReviewGroup part="identity">
      <T selectable variant="body" style={p.bio?s.ink:s.muted}>{p.bio||EMPTY}</T>
    </ReviewGroup>
    {onEdit?<Press accessibilityRole="button" accessibilityLabel="Izmenite kroz razgovor" accessibilityState={{disabled:editDisabled}}
      disabled={editDisabled} onPress={()=>{if(!editDisabled)onEdit();}} style={s.edit}>
      <FactArt kind="chat" size={20} cut="art" />
      <T variant="tab" style={editDisabled?s.muted:s.editText}>Izmenite kroz razgovor</T>
    </Press>:null}
  </View>;
}
export function WorkerAiActivation({activate,disabled,change}:{activate:boolean;disabled:boolean;change:(v:boolean)=>void}){
  return <View style={s.section}><T variant="bodyStrong" style={s.ink}>Posle čuvanja</T>
    <FactChoiceEditor label="Status profila posle čuvanja" value={activate?'active':'draft'} disabled={disabled}
      options={[{value:'active',label:'Aktivan profil'},{value:'draft',label:'Nacrt'}]} onChange={value=>change(value==='active')}/></View>;
}
const s=StyleSheet.create({
  serviceHead:{flexDirection:'row',alignItems:'center',gap:4},
  serviceIcon:{width:40,height:40,alignItems:'center',justifyContent:'center'},
  ink:{color:sys.color.ink},
  muted:{color:sys.color.muted},
  grow:{flex:1,minWidth:0},
  card:{
    paddingHorizontal:sys.space.base,paddingVertical:sys.space.md,gap:sys.space.sm,minHeight:layout.touch,
    backgroundColor:sys.color.surface,borderRadius:18,borderWidth:1.5,borderColor:sys.color.cardLine,
    shadowColor:sys.color.ink,shadowOffset:{width:0,height:4},shadowOpacity:0.08,shadowRadius:12,elevation:3,
  },
  cardCompact:{paddingVertical:sys.space.sm,borderRadius:14},
  previewHead:{minHeight:48,flexDirection:'row',alignItems:'center',gap:sys.space.md},
  previewSummary:{gap:sys.space.xs},
  skillHeading:{color:sys.color.ink},
  previewFacts:{gap:sys.space.sm,paddingVertical:sys.space.xs},
  previewFact:{flexDirection:'row',alignItems:'flex-start',gap:sys.space.sm},
  reviewAction:{gap:sys.space.xs,paddingTop:sys.space.xs},
  reviewButton:{minHeight:48,flexDirection:'row',alignItems:'center',justifyContent:'center',gap:sys.space.sm,
    backgroundColor:sys.color.green,borderRadius:14,paddingHorizontal:sys.space.base},
  reviewButtonDisabled:{backgroundColor:sys.conversation.iconWell},
  reviewButtonText:{color:sys.color.onGreen,fontWeight:'700',fontSize:15},
  reviewCue:{flexShrink:0,width:26,height:26,borderRadius:sys.radius.pill,backgroundColor:'rgba(255,255,255,0.22)',alignItems:'center',justifyContent:'center'},
  reviewCueDisabled:{backgroundColor:sys.conversation.iconWell},
  review:{gap:layout.section},
  addName:{alignSelf:'flex-start'},
  // Reading groups share a single correction action; sections have no field-level editors.
  group:{gap:sys.space.xs},
  groupHead:{flexDirection:'row',alignItems:'center',gap:sys.space.sm,minHeight:44},
  groupBody:{gap:sys.space.md},
  edit:{minWidth:44,minHeight:48,flexDirection:'row',justifyContent:'center',alignItems:'center',gap:sys.space.sm,paddingHorizontal:sys.space.base,borderRadius:14,backgroundColor:sys.color.surface,borderWidth:1,borderColor:sys.color.cardLine},
  editText:{color:sys.color.green,fontWeight:'600'},
  fact:{flexDirection:'row',alignItems:'flex-start',gap:sys.space.md},
  services:{gap:sys.space.base},
  service:{gap:sys.space.xs,minWidth:0},
  // Supporting context stays in the reading flow; the route owns the main save action.
  noteBox:{flexDirection:'row',alignItems:'flex-start',gap:sys.space.md},
  reviewNotice:{padding:sys.space.base,borderRadius:sys.radius.control,backgroundColor:sys.color.warnSoft,flexDirection:'row',alignItems:'flex-start',gap:sys.space.md,marginBottom:sys.space.sm},
  section:{gap:sys.space.base,paddingVertical:sys.space.base},
  scheduleGroup:{gap:sys.space.md},
  row:{gap:sys.space.xs,minWidth:0},
});
