import type { ReceiptAccount } from '../../data/serverReceipt';
import { groupMediaService, type GroupMediaRef, type GroupMediaUpload, type GroupMediaKind } from '../../data/groupMediaService';
import { groupMediaJournal } from '../../data/groupMediaJournal';
import type { AudioArbiter, AudioLease, VoiceRecorderPort, VoiceFilePort } from '../../features/voiceMessages/ports';
export type GroupMediaPending={ref:GroupMediaRef;upload:GroupMediaUpload|null};
export type GroupMediaState={phase:'idle'|'requesting'|'recording'|'uploading'|'sending'|'recovering';items:GroupMediaPending[];error:string|null;elapsedMs:number;level:number|null;loaded:boolean};
export const emptyGroupMediaState:GroupMediaState={phase:'idle',items:[],error:null,elapsedMs:0,level:null,loaded:false};
type Options={account:ReceiptAccount;groupId:string;current():boolean;writable():boolean;newId():string;sent():void|Promise<void>;
 now?:()=>number;timers?:{setInterval(fn:()=>void,ms:number):ReturnType<typeof setInterval>;clearInterval(id:ReturnType<typeof setInterval>):void};service?:typeof groupMediaService;journal?:typeof groupMediaJournal;recorder:VoiceRecorderPort;files:VoiceFilePort;arbiter:AudioArbiter};
/** Attachment identities share the existing group command key and immutable sequencer. Text drafts are never read or consumed. */
export class GroupMediaController{
 private state={...emptyGroupMediaState};private listeners=new Set<()=>void>();private disposed=false;private busy=false;private abort:AbortController|null=null;
 private lease:AudioLease|null=null;private hold:{released:boolean;cancelled:boolean;review:boolean;start:Promise<void>}|null=null;private tick:ReturnType<typeof setInterval>|null=null;
 private interrupt:()=>void;private levels:()=>void;
 constructor(private options:Options){this.interrupt=options.recorder.onInterrupted(()=>{void this.cancelRecording().catch(()=>undefined);});this.levels=options.recorder.onLevel?.(level=>this.update({level}))??(()=>{});}
 private get now(){return this.options.now??Date.now;}private get timers():NonNullable<Options['timers']>{return this.options.timers??{setInterval,clearInterval};}
 private get service(){return this.options.service??groupMediaService;}private get journal(){return this.options.journal??groupMediaJournal;}
 private current=()=>!this.disposed&&this.options.current();snapshot=()=>this.state;
 subscribe=(fn:()=>void)=>{this.listeners.add(fn);return()=>{this.listeners.delete(fn);};};
 private update(patch:Partial<GroupMediaState>){if(!this.current())return;this.state={...this.state,...patch};for(const fn of this.listeners)fn();}
 private async work(phase:GroupMediaState['phase'],work:(signal:AbortSignal)=>Promise<void>){
  if(this.busy||this.hold||!this.current())return;this.busy=true;const abort=new AbortController();this.abort=abort;this.update({phase,error:null});
  try{await work(abort.signal);}catch{this.update({error:'Potvrda priloga još nije dostupna. Proverite isto slanje.'});}
  finally{this.busy=false;if(this.abort===abort)this.abort=null;this.update({phase:'idle'});}
 }
 private ref(u:GroupMediaUpload):GroupMediaRef{return{groupId:this.options.groupId,clientRequestId:u.clientRequestId,kind:u.kind!};}
 private async accept(ref:GroupMediaRef,u:GroupMediaUpload){
  if(!this.current())return;
  if(u.attachedMessageId!==null||u.state==='CANCELLED'||u.state==='FAILED'){
   await this.journal.clear(this.options.account.accountId,ref,this.current);if(!this.current())return;
   this.update({items:this.state.items.filter(x=>x.ref.clientRequestId!==ref.clientRequestId),...(u.state==='FAILED'?{error:'Prilog nije obrađen. Izaberite fotografiju ili snimite ponovo.'}:{})});
   if(u.attachedMessageId!==null)await this.options.sent();return;
  }
  const item={ref,upload:u};this.update({items:[...this.state.items.filter(x=>x.ref.clientRequestId!==ref.clientRequestId),item]});
 }
 refresh=()=>this.work('recovering',async signal=>{
  this.update({loaded:false});
  const refs=await this.journal.load(this.options.account.accountId,this.options.groupId);if(!this.current())return;
  this.update({items:refs.map(ref=>({ref,upload:null}))});
  // LIST remains the authority for uploads discovered on another device. The
  // local journal holds only commands started here, whose bytes may never have
  // reached SQL; copying LIST rows into it can fill its six-command limit and
  // prevent recovery of those older uncertain commands.
  // READ performs the Edge Storage readback for an uncertain dispatch and
  // expires a stale PROCESSING lease.
  const all=await this.service.list(this.options.groupId,this.options.account,signal);
  if(!this.current())return;
  const needsRead=new Map<string,GroupMediaRef>(refs.map(ref=>[ref.clientRequestId,ref]));
  if(all.ok){for(const u of all.podatak){const ref=this.ref(u);
   if(u.state==='READY')needsRead.delete(ref.clientRequestId);else needsRead.set(ref.clientRequestId,ref);
   await this.accept(ref,u);if(!this.current())return;}}
  else this.update({error:all.poruka});
  const unsettled=[...needsRead.values()];
  const recovered=await Promise.allSettled(unsettled.map(ref=>this.service.read(ref,this.options.account,signal)));
  if(!this.current())return;
  for(let index=0;index<unsettled.length;index++){
   const r=recovered[index],ref=unsettled[index];
   if(r.status==='fulfilled'){
    if(r.value.ok)await this.accept(ref,r.value.podatak);else this.update({error:r.value.poruka});
   }else this.update({error:'Potvrda priloga još nije dostupna. Proverite isto slanje.'});
   if(!this.current())return;
  }
  this.update({loaded:all.ok});
 });
 upload=async(kind:GroupMediaKind,bytes:ArrayBuffer,contentType:string,autoSend=false)=>{try{await this.work('uploading',async signal=>{
   if(!this.options.writable()||!this.state.loaded||this.state.items.length>=6)return;
   const ref:GroupMediaRef={groupId:this.options.groupId,kind,clientRequestId:this.options.newId()};
   // Capture before any upload; a killed process can recover or cancel that exact first attempt.
   await this.journal.save(this.options.account.accountId,ref,this.current);if(!this.current()||!this.options.writable())return;
   this.update({items:[...this.state.items,{ref,upload:null}]});
   const r=await this.service.upload(ref,bytes,contentType,this.options.account,signal);if(!this.current())return;
   if(!r.ok){this.update({error:r.poruka});return;}await this.accept(ref,r.podatak);
   if(autoSend&&r.podatak.state==='READY'&&r.podatak.assetId&&r.podatak.attachedMessageId===null&&this.current()&&this.options.writable())await this.sendOne(ref,r.podatak.assetId);
 });}finally{new Uint8Array(bytes).fill(0);}};
 private async sendOne(ref:GroupMediaRef,assetId:string){
  if(!this.current()||!this.options.writable())return;const r=await this.service.send(ref,assetId,this.options.account);if(!this.current())return;
  if(!r.ok){this.update({error:r.poruka});return;}await this.journal.clear(this.options.account.accountId,ref,this.current);if(!this.current())return;
  this.update({items:this.state.items.filter(x=>x.ref.clientRequestId!==ref.clientRequestId)});await this.options.sent();
 }
 send=(item:GroupMediaPending)=>this.work('sending',async()=>{if(item.upload?.state==='READY'&&item.upload.assetId)await this.sendOne(item.ref,item.upload.assetId);});
 cancel=(item:GroupMediaPending)=>this.work('recovering',async signal=>{const r=await this.service.cancel(item.ref,this.options.account,signal);if(r.ok)await this.accept(item.ref,r.podatak);else this.update({error:r.poruka});});
 begin(review:boolean):Promise<void>{
  if(!this.current()||!this.options.writable()||!this.state.loaded||this.busy||this.hold||this.state.phase!=='idle'||this.state.items.length>=6)return Promise.resolve();
  if(this.lease)return this.cancelRecording().then(()=>this.begin(review),()=>undefined);
  const hold={released:false,cancelled:false,review,start:Promise.resolve()};this.hold=hold;this.update({phase:'requesting',error:null,elapsedMs:0});
  hold.start=(async()=>{
   const allowed=await this.options.recorder.requestPermission();
   if(!this.current()||this.hold!==hold||hold.cancelled||hold.released)return;
   if(allowed!=='granted'){this.hold=null;this.update({phase:'idle',error:allowed==='later'?null:'Dozvolite mikrofon u podešavanjima da snimite glasovnu poruku.'});return;}
   const lease=await this.options.arbiter.claim('recording',()=>this.cancelRecording());
   if(!this.current()||this.hold!==hold||hold.cancelled||hold.released||!lease.isCurrent()){lease();return;}
   this.lease=lease;await this.options.recorder.start();
   if(!this.current()||this.hold!==hold||hold.cancelled){await this.cancelRecording();return;}
   const started=this.now();this.update({phase:'recording'});this.tick=this.timers.setInterval(()=>{const elapsedMs=Math.min(300000,Math.max(0,this.now()-started));this.update({elapsedMs});if(elapsedMs>=300000)void this.release(true).catch(()=>this.update({error:'Snimak nije pripremljen. Snimite ponovo.'}));},100);
  })().catch(async()=>{if(this.hold===hold){await this.cancelRecording();this.update({error:'Snimanje nije počelo. Pokušajte ponovo.'});}});
  return hold.start;
 }
 release=async(forceReview=false)=>{
  const hold=this.hold;if(!hold||hold.released)return;hold.released=true;await hold.start;
  if(!this.current()||this.hold!==hold||hold.cancelled||this.state.phase!=='recording'){if(this.hold===hold)await this.cancelRecording();return;}
  if(this.tick){this.timers.clearInterval(this.tick);this.tick=null;}this.update({phase:'uploading'});
  const lease=this.lease;let uri:string|null=null;
  // Keep the capture token until finalization is over: cancellation or a new
  // audio owner must retire a delayed stop/read before it can send that file.
  const ownsCapture=()=>this.current()&&this.hold===hold&&!hold.cancelled&&this.options.writable();
  try{
   const file=await this.options.recorder.stop();uri=file.uri;lease?.();if(this.lease===lease)this.lease=null;
   if(!ownsCapture())return;const bytes=await this.options.files.read(file.uri);
   if(!ownsCapture()){new Uint8Array(bytes).fill(0);return;}
   this.hold=null;await this.upload('VOICE',bytes,'audio/mp4',!hold.review&&!forceReview);
  }catch{
   if(this.hold===hold){try{await this.cancelRecording();}catch{/* retained arbiter lease retries native teardown */}
    this.update({phase:'idle',error:'Snimak nije pripremljen. Snimite ponovo.'});}
  }finally{
   if(this.hold===hold){this.hold=null;this.update({phase:'idle'});}
   if(uri){try{await this.options.files.remove(uri);}catch{/* owner erasure removes a remaining cache copy */}}
  }
 };
 cancelRecording=async()=>{
  const hold=this.hold;if(hold)hold.cancelled=true;this.hold=null;if(this.tick){this.timers.clearInterval(this.tick);this.tick=null;}
  const lease=this.lease;
  try{await this.options.recorder.cancel();lease?.();if(this.lease===lease)this.lease=null;}
  catch(error){this.update({error:'Mikrofon još nije oslobođen. Pokušajte ponovo.'});throw error;}
  finally{if(!this.busy)this.update({phase:'idle',elapsedMs:0,level:null});}
 };
 async dispose(){this.disposed=true;this.abort?.abort();this.interrupt();this.levels();this.listeners.clear();await this.cancelRecording();this.state={...emptyGroupMediaState};}
}
