import { createEntries } from '../../src/interview/entries.ts'
import { createDraftController } from '../../src/interview/controller.ts'
import type { Draft, Outcome, PendingTurn, Role } from '../../src/interview/models.ts'

export type IO = Parameters<typeof createDraftController>[4]
export const fail = (code:string,uncertain=false)=>({code,uncertain})
export function fixture() {
  let seq=0
  let blocked=false
  let writeBlocked=false
  const memory = new Map<string,string>()
  const entries = createEntries({
    async getItem(key){if(blocked) throw Error('LOCKED'); return memory.get(key)??null},
    async setItem(key,text){if(blocked || writeBlocked) throw Error('LOCKED'); memory.set(key,text)},
    async removeItem(key){memory.delete(key)},
  })
  const sent:PendingTurn[] = []
  const statuses:string[] = []
  const reads:string[] = []
  const changed:boolean[] = []
  const commits:Parameters<IO['commit']>[0][] = []
  let remote:Draft|undefined
  const io:IO = {
    uuid:()=> 'test-'+(++seq),
    failure:fail,
    session:async()=>({user:{id:'user'},access_token:'fake'}),
    send:async packet=>{sent.push(packet);throw fail('NETWORK',true)},
    status:async requestId=>{statuses.push(requestId); return {id:remote?.id,state:remote?.turns.at(-1)?.state ?? 'UNKNOWN'}},
    get:async id=>{reads.push(id);if(remote?.id!==id) throw fail('UNAVAILABLE');return remote},
    commit:async op=>{commits.push(op); return {id:op.draftId}},
    invalidate:all=>changed.push(all),
  }
  function record(packet:PendingTurn,state:'FAILED'|'DONE'|'SENT'='DONE'):Draft {
    const done = state==='DONE'
    remote = {id:packet.draftId,role:packet.role,version:packet.version+Number(done),market:'RS',
      stage:done?'ASK':'EMPTY',resultId:null,updatedAt:'',mediaIds:[],missing:[],facts:{services:[]},
      points:[],pointHints:[],baseProfileVersion:null,turns:[...(remote?.turns??[]),
        {requestId:packet.requestId,text:packet.text,state,at:'',reply:done?'Da.':null,
          focus:packet.focus,version:packet.version,chatMediaIds:done?packet.chatMediaIds:undefined}]}
    return remote
  }
  function success(packet:PendingTurn):Outcome {
    sent.push(packet)
    return {id:packet.draftId,state:'DONE',draft:record(packet)}
  }
  async function open(role:Role='NEED',id?:string) {
    const book = entries.scope('user',role)
    const page = createDraftController('user',role,id,book,io)
    const idle = new Promise<void>(resolve=>{
      const off = page.subscribe(()=>{ if (page.snapshot().progress==='idle') {off();resolve()} })
    })
    const close = page.mount()
    await idle
    return {...page,close,book}
  }
  return {open,io,record,success,sent,reads,statuses,commits,changed,entries,lock:(value:boolean)=>{blocked=value},
    lockWrites:(value:boolean)=>{writeBlocked=value}}
}
