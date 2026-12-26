import test from 'node:test'
import assert from 'node:assert/strict'
import {fixture,fail,type IO} from './session-fixture.mts'
import {receiptRead} from '../../src/interview/receipt.ts'
import { inlinePointTurn, mapQuestionAt, visibleAfterMap } from '../../src/interview/point-flow.ts'
import type { Draft, PendingTurn, Role } from '../../src/interview/models.ts'

const previous:PendingTurn = {draftId:'draft',requestId:'earlier',role:'WORKER',text:'Krečenje',version:0}
const taskId='180f693a-b075-4024-8715-b48947bb1e19'

for (const role of ['NEED','WORKER'] as const) {
  test(role+' refuses an obsolete send snapshot and retains the newest input for one send',async()=>{
    for (const earlier of ['Jedan','Jedan dan']) {
      const app=fixture(),page=await app.open(role)
      app.io.send=async packet=>app.success(packet)
      page.write(earlier)
      const shown=page.snapshot()
      page.write('Jedan sat')
      assert.equal(page.send(earlier,undefined,false,false,shown),undefined)
      assert.equal(page.snapshot().text,'Jedan sat')
      if (role==='NEED') {
        const beforePhoto=page.snapshot()
        assert.ok(page.addChatPhotos(['photo']))
        assert.equal(page.send('Jedan sat',undefined,false,false,beforePhoto),undefined)
        assert.deepEqual(page.snapshot().chatMediaIds,['photo'])
      }
      assert.equal(app.sent.length,0)
      await page.send('Jedan sat',undefined,false,false,page.snapshot())
      assert.equal(app.sent.length,1)
      assert.equal(app.sent[0].text,'Jedan sat')
      assert.deepEqual(app.sent[0].chatMediaIds,role==='NEED'?['photo']:undefined)
    }
  })
  test(role+' shows an in-memory preview for one foreground send, then only the confirmed reply',async()=>{
    const app=fixture(), page=await app.open(role)
    let later!:(text:string)=>void
    let release!:()=>void
    const waiting=new Promise<void>(resolve=>{release=resolve})
    let shown!:()=>void
    const preview=new Promise<void>(resolve=>{shown=resolve})
    app.io.send=async(packet,_token,show)=>{
      later=show
      show('Pitanje')
      shown()
      await waiting
      return app.success(packet)
    }
    const request=page.send('Moja dopuna')
    await preview
    assert.equal(page.snapshot().preview,'Pitanje')
    assert.equal(page.snapshot().draft,undefined)
    const journal=await page.book.load()
    assert.ok(journal?.operation)
    assert.equal(JSON.stringify(journal).includes('Pitanje'),false)
    assert.equal(page.send('Dvaput'),undefined)
    const settle=page.book.settle
    const snapshots:(string|null)[]=[]
    page.book.settle=async(...args)=>{
      later('Pitanje stiglo nakon potvrde')
      snapshots.push(page.snapshot().preview)
      return settle(...args)
    }
    release()
    await request
    later('Zakasnelo pitanje')
    assert.deepEqual(snapshots,[null])
    assert.equal(page.snapshot().preview,null)
    assert.equal(page.snapshot().draft?.turns[0].reply,'Da.')
    assert.equal(app.sent.length,1)
    assert.equal(app.statuses.length,0)
    page.close()
  })

  test(role+' clears a partial answer on blur or unmount and drops subsequent prefixes for this visit',async()=>{
    for(const leave of ['blur','unmount'] as const) {
      const app=fixture(), page=await app.open(role)
      const seen:(string|null)[]=[]
      app.io.send=async(packet,_token,show)=>{
        show('Prvo')
        seen.push(page.snapshot().preview)
        if(leave==='blur')page.hidePreview()
        else page.close()
        seen.push(page.snapshot().preview)
        show('Prvo pitanje')
        seen.push(page.snapshot().preview)
        return app.success(packet)
      }
      await page.send('Primer')
      assert.deepEqual(seen,['Prvo',null,null])
      assert.equal(page.snapshot().preview,null)
      assert.equal(app.sent.length,1)
      if(leave==='blur')page.close()
    }
  })
}

test('an interrupted stream clears before status lookup and cannot update an explicit replay with the same id',async()=>{
  const app=fixture(), page=await app.open()
  let stale!:(text:string)=>void
  const requests:PendingTurn[]=[],during:(string|null)[]=[]
  app.io.status=async id=>{
    app.statuses.push(id)
    during.push(page.snapshot().preview)
    stale('Kasni deo')
    during.push(page.snapshot().preview)
    return {state:'UNKNOWN'}
  }
  app.io.send=async(packet,_token,show)=>{
    requests.push(packet)
    if(requests.length===1) {
      stale=show
      show('Prvi deo')
      throw fail('NETWORK',true)
    }
    show('Novi deo')
    stale('Prvi deo i zakasneli nastavak')
    during.push(page.snapshot().preview)
    return {id:packet.draftId,state:'FAILED',draft:app.record(packet,'FAILED'),code:'MODEL_TIMEOUT'}
  }
  await page.send('Sadržaj')
  assert.equal(page.snapshot().preview,null)
  assert.equal(page.snapshot().unreceived,true)
  assert.equal(requests.length,1)
  await page.retry()
  assert.deepEqual(requests,[requests[0],requests[0]])
  assert.deepEqual(app.statuses,[requests[0].requestId])
  assert.deepEqual(during,[null,null,'Novi deo'])
  assert.equal(page.snapshot().preview,null)
  assert.equal(page.snapshot().text,'Sadržaj')
  page.close()
})

test('only a task receipt with an explicit pending flag sends a hint, never blocking a successful publication',async()=>{
  for (const flag of [undefined,false,'true',true,'profile'] as const) {
    const app=fixture()
    const role=flag==='profile'?'WORKER':'NEED'
    const draft=app.record({...previous,role})
    draft.stage='READY'
    const page=await app.open(role,draft.id)
    const calls:string[]=[]
    app.io.session=async()=>{calls.push('session');return {user:{id:'user'},access_token:'local'}}
    app.io.commit=async op=>{
      app.commits.push(op)
      return {id:taskId,dispatchPending:(flag==='profile' || flag) as boolean}
    }
    let done!:()=>void
    const wait=new Promise<void>(resolve=>{done=resolve})
    app.io.dispatch=async(id,token,signal)=>{
      calls.push(id,token,String(signal.aborted))
      await wait
      throw Error('offline')
    }
    const op=role==='WORKER'?'work.accept':'tasks.publish'
    const published=page.mutate(op)
    assert.equal(page.mutate(op),undefined)
    await published
    assert.equal(page.snapshot().published,taskId)
    if (op==='tasks.publish') assert.equal(page.mutate(op),undefined)
    assert.equal(page.snapshot().pending,undefined)
    assert.equal(page.snapshot().progress,'idle')
    assert.deepEqual(calls,flag===true?['session',taskId,'local','false']:[])
    done()
    await Promise.resolve()
    assert.equal(page.snapshot().issue,undefined)
    assert.deepEqual([app.commits.length,app.reads,app.sent],[1,[draft.id],[]])
    page.close()
  }
})
for (const role of ['NEED','WORKER'] as const) {
  test(role+' refreshes home once after confirmation even if journal cleanup fails',async t=>{
    const app=fixture()
    const draft=app.record({...previous,role})
    draft.stage='READY'
    const page=await app.open(role,draft.id)
    t.after(page.close)
    app.io.commit=async op=>{ app.commits.push(op); return {id:taskId} }
    page.book.settle=async()=>{ throw Error('storage unavailable') }
    await page.mutate(role==='WORKER'?'work.accept':'tasks.publish')
    assert.equal(page.snapshot().published,taskId)
    assert.equal(app.commits.length,1)
    assert.deepEqual(app.changed,[true])
  })
}

test('an ambiguous publication is checked on retry or re-entry and only a confirmed task prompts dispatch',async()=>{
  for (const mode of ['retry','reopen','profile'] as const) {
    const app=fixture()
    const role=mode==='profile'?'WORKER':'NEED'
    const draft=app.record({...previous,role})
    draft.stage='READY'
    const page=await app.open(role,draft.id)
    const calls:string[]=[]
    app.io.dispatch=async id=>{calls.push(id)}
    let offline=mode==='retry'
    app.io.commit=async op=>{
      app.commits.push(op)
      app.io.get=async id=>{
        app.reads.push(id)
        if (offline) throw fail('NETWORK',true)
        return {...draft,version:draft.version+1,stage:'PUBLISHED',resultId:taskId}
      }
      throw fail('NETWORK',true)
    }
    await page.mutate(role==='WORKER'?'work.accept':'tasks.publish')
    assert.deepEqual(calls,[])
    if (mode==='retry') {
      assert.equal(page.snapshot().unreceived,false)
      await page.retry()
      assert.ok(page.snapshot().pending)
      assert.equal(page.snapshot().unreceived,false)
      assert.deepEqual(calls,[])
      offline=false
      await page.retry()
    } else page.close()
    const result=mode==='retry'?page:await app.open(role,draft.id)
    assert.equal(result.snapshot().published,taskId)
    assert.equal(result.snapshot().pending,undefined)
    assert.equal(result.snapshot().issue,undefined)
    result.close()
    const regular=await app.open(role,draft.id)
    assert.equal(regular.snapshot().published,taskId)
    assert.deepEqual(calls,role==='NEED'?[taskId]:[])
    assert.deepEqual([app.commits.length,app.reads.length,app.sent],[1,mode==='retry'?4:3,[]])
    regular.close()
  }
})
test('a draft still ready after an interruption allows manual replay of the exact receipt only',async()=>{
  const app=fixture()
  const draft=app.record({...previous,role:'NEED'})
  draft.stage='READY'
  const page=await app.open('NEED',draft.id)
  const calls:string[]=[]
  app.io.dispatch=async id=>{calls.push(id)}
  app.io.commit=async op=>{
    app.commits.push(op)
    if (app.commits.length===1) throw fail('NETWORK',true)
    return {id:taskId,dispatchPending:true}
  }
  await page.mutate('tasks.publish')
  await page.retry()
  assert.equal(page.snapshot().unreceived,true)
  assert.deepEqual([app.commits.length,app.reads.length,calls],[1,2,[]])
  await page.retry()
  assert.deepEqual(app.commits,[app.commits[0],app.commits[0]])
  assert.deepEqual(calls,[taskId])
  page.close()
})
test('two screens confirming the same interrupted publication consume one hint',async()=>{
  const app=fixture()
  const draft=app.record({...previous,role:'NEED'})
  const book=app.entries.scope('user','NEED')
  await book.begin({kind:'change',draftId:draft.id,op:'tasks.publish',requestId:'post',
    body:{draftId:draft.id,version:draft.version}})
  const calls:string[]=[]
  app.io.dispatch=async id=>{calls.push(id)}
  draft.stage='PUBLISHED'
  draft.resultId=taskId
  const pages=await Promise.all([app.open('NEED',draft.id),app.open('NEED',draft.id)])
  assert.deepEqual([calls,app.commits,app.reads],[[taskId],[],[draft.id,draft.id]])
  for (const page of pages) page.close()
})
test('the optional dispatch times out without changing the receipt or publishing again',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const app=fixture()
  const draft=app.record({...previous,role:'NEED'})
  const page=await app.open('NEED',draft.id)
  app.io.commit=async op=>{app.commits.push(op);return {id:taskId,dispatchPending:true}}
  const signals:AbortSignal[]=[]
  app.io.dispatch=async(_,__,signal)=>{
    signals.push(signal)
    await new Promise<void>(resolve=>signal.addEventListener('abort',()=>resolve(),{once:true}))
  }
  await page.mutate('tasks.publish')
  assert.equal(signals[0]?.aborted,false)
  assert.equal(page.snapshot().published,taskId)
  t.mock.timers.tick(9_000)
  await Promise.resolve()
  assert.equal(signals[0]?.aborted,true)
  assert.deepEqual([signals.length,app.commits.length,page.snapshot().published,page.snapshot().issue],[1,1,taskId,undefined])
  page.close()
})
test('a revoked account, disabled sender or changed session cannot dispatch a pending task',async()=>{
  for (const mode of ['missing','logout','other','invalid'] as const) {
    const app=fixture()
    const draft=app.record({...previous,role:'NEED'})
    const page=await app.open('NEED',draft.id)
    const calls:string[]=[]
    if (mode!=='missing') app.io.dispatch=async id=>{calls.push(id)}
    app.io.commit=async()=>({id:mode==='invalid'?'malformed':taskId,dispatchPending:true})
    let resume!:()=>void
    const wait=new Promise<void>(resolve=>{resume=resolve})
    app.io.session=async()=>{
      calls.push('session')
      await wait
      return {user:{id:mode==='other'?'other':'user'},access_token:'local'}
    }
    await page.mutate('tasks.publish')
    if (mode==='logout') await app.entries.forgetAccount('user')
    resume()
    await wait
    await Promise.resolve()
    assert.deepEqual(calls,mode==='other' || mode==='logout'?['session']:[])
    page.close()
  }
})

test('a new text survives immediate back navigation per role, without sending or loading the server',async()=>{
  const app = fixture()
  const page = await app.open()
  page.write('Sačuvano ')
  page.write(previous=>previous+'локално')
  page.close()
  const work = await app.open('WORKER')
  assert.equal(work.snapshot().text,'')
  work.write('Moler')
  work.close()
  const need = await app.open()
  assert.equal(need.snapshot().text,'Sačuvano локално')
  assert.equal((await app.open('WORKER')).snapshot().text,'Moler')
  need.write('')
  await need.flush()
  assert.equal((await app.open()).snapshot().text,'')
  assert.deepEqual([app.sent,app.reads,app.statuses],[[],[],[]])
})
test('a locked vault on first entry blocks submission until explicit reload and never sends an empty draft ID',async()=>{
  const app=fixture()
  app.lock(true)
  const page=await app.open()
  assert.equal(page.snapshot().loadFailed,true)
  assert.equal(page.send('Sadržaj'),undefined)
  app.lock(false)
  await page.retry()
  assert.equal(page.snapshot().loadFailed,false)
  app.io.send = async p=>app.success(p)
  await page.send('Sadržaj')
  assert.ok(app.sent[0]?.draftId)
  assert.equal(app.sent.length,1)
})
test('a failed photo turn keeps all selections and only an unusable object calls for replacement',async()=>{
  for (const text of ['', 'Uz fotografije']) for (const code of ['INVALID_MEDIA','INTERRUPTED','MODEL_TIMEOUT']) {
    const app=fixture(),page=await app.open()
    const ids=['p1','p2','p3','p4','p5','p6']
    page.write(text)
    assert.ok(page.addChatPhotos(ids))
    let calls=0
    app.io.send=async packet=>{
      calls++
      return {id:packet.draftId,state:'FAILED',draft:app.record(packet,'FAILED'),code}
    }
    await page.send(text)
    const state=page.snapshot()
    assert.equal(calls,1)
    assert.deepEqual(app.statuses,[])
    assert.deepEqual(state.issue,fail(code==='INTERRUPTED'?'INTERVIEW_INTERRUPTED':code))
    assert.equal(state.text,text)
    assert.deepEqual(state.chatMediaIds,ids)
    if(code==='INVALID_MEDIA') {
      assert.ok(page.removeChatPhoto('p2'))
      assert.ok(page.addChatPhotos(['replacement']))
    }
    app.io.send=async packet=>app.success(packet)
    await page.send(text)
    assert.equal(app.sent.length,1)
    assert.deepEqual(app.sent[0]?.chatMediaIds,code==='INVALID_MEDIA' ?
      ['p1','p3','p4','p5','p6','replacement'] : ids)
    assert.equal(page.snapshot().draft?.turns.at(-1)?.state,'DONE')
    page.close()
  }
})

test('a photo-only message survives immediate back, explicit removal and a second screen without restoring old IDs',async()=>{
  const app=fixture()
  const page=await app.open()
  assert.equal(page.addChatPhotos(['p1','p2','p2']),true)
  assert.equal(page.addChatPhotos(['p2']),false)
  assert.equal(page.addChatPhotos(['p3','p4','p5','p6','p7']),false)
  page.close()
  const work=await app.open('WORKER')
  assert.equal(work.snapshot().chatMediaIds,undefined)
  assert.equal(work.addChatPhotos(['p1']),false)
  work.close()
  const first=await app.open()
  assert.deepEqual(first.snapshot().chatMediaIds,['p1','p2'])
  const second=await app.open()
  assert.equal(second.removeChatPhoto('p1'),true)
  assert.equal(second.removeChatPhoto('p1'),false)
  second.close()
  await first.refocus()
  assert.deepEqual(first.snapshot().chatMediaIds,['p2'])
  assert.equal(first.removeChatPhoto('p2'),true)
  first.close()
  const empty=await app.open()
  assert.equal(empty.snapshot().chatMediaIds,undefined)
  assert.equal(empty.send(''),undefined)
  assert.equal(await empty.book.load(),undefined)
  assert.deepEqual([app.sent,app.reads,app.statuses,app.commits],[[],[],[],[]])
})
test('an unsent selection and caption are restored together, sent only on request and consumed once',async()=>{
  const app=fixture()
  const page=await app.open()
  page.write('Opis')
  page.addChatPhotos(['p1'])
  page.addChatPhotos(['p1','p2'])
  page.close()
  const resumed=await app.open()
  assert.equal(resumed.snapshot().text,'Opis')
  assert.deepEqual(resumed.snapshot().chatMediaIds,['p1','p2'])
  assert.equal(app.sent.length,0)
  app.io.send=async packet=>app.success(packet)
  const request=resumed.send(resumed.snapshot().text)
  assert.equal(resumed.removeChatPhoto('p2'),false)
  assert.equal(resumed.send('Opis'),undefined)
  await request
  assert.equal(app.sent.length,1)
  assert.deepEqual(app.sent[0].chatMediaIds,['p1','p2'])
  assert.equal(resumed.snapshot().chatMediaIds,undefined)
  assert.deepEqual(resumed.snapshot().draft?.mediaIds,[])
  assert.equal(await resumed.book.load(),undefined)
  await resumed.refocus()
  assert.equal(resumed.snapshot().chatMediaIds,undefined)
  assert.equal(app.sent.length,1)
})
test('an interrupted durable write does not send, lose the editor or leave a pending request',async()=>{
  const app=fixture()
  const page=await app.open()
  app.lock(true)
  page.write('Još je ovde')
  page.addChatPhotos(['one'])
  await page.send('Još je ovde')
  assert.equal(page.snapshot().text,'Još je ovde')
  assert.deepEqual(page.snapshot().chatMediaIds,['one'])
  assert.equal(page.snapshot().pending,undefined)
  assert.equal(app.sent.length,0)
  app.lock(false)
  page.close()
  assert.equal((await app.open()).snapshot().text,'Još je ovde')
})
async function interruptedEditWrite() {
  const app=fixture()
  const draft=app.record({...previous,role:'NEED'})
  const page=await app.open('NEED',draft.id)
  page.write('Prethodna')
  await page.flush()
  page.write('Nova')
  page.addChatPhotos(['slika'])
  app.lockWrites(true)
  await page.flush()
  assert.deepEqual(page.snapshot().issue,fail('INTERVIEW_STORAGE'))
  return {app,page,draft}
}
test('a failed editor write survives refocus and retries only local storage at the same revision',async()=>{
  const {app,page}=await interruptedEditWrite()
  await page.refocus()
  assert.equal(page.snapshot().text,'Nova')
  assert.deepEqual(page.snapshot().chatMediaIds,['slika'])
  assert.deepEqual(page.snapshot().issue,fail('INTERVIEW_STORAGE'))
  assert.equal((await page.book.load())?.input?.text,'Prethodna')
  app.lockWrites(false)
  await page.refocus()
  assert.equal(page.snapshot().issue,undefined)
  assert.deepEqual((await page.book.load())?.input,{text:'Nova',chatMediaIds:['slika'],version:1,fromServer:true})
  assert.equal(app.sent.length,0)
  assert.equal(app.commits.length,0)
  page.close()
})
test('a failed write never leaks across sign-out, deletion, publication or revision changes',async()=>{
  for (const event of ['logout','forget','removed','published','changed']) {
    const {app,page,draft}=await interruptedEditWrite()
    app.lockWrites(false)
    if (event==='logout') await app.entries.forgetAccount('user')
    if (event==='forget') await page.book.forget(draft.id)
    if (event==='removed') app.io.get=async()=>{throw fail('UNAVAILABLE')}
    if (event==='published') {draft.stage='PUBLISHED';draft.resultId='job'}
    if (event==='changed') app.record({...previous,role:'NEED',version:1,requestId:'other'})
    await page.refocus()
    assert.equal(page.snapshot().text,'',event)
    assert.equal(page.snapshot().chatMediaIds,undefined,event)
    page.close()
    if (event!=='forget') assert.notEqual((await app.entries.scope('user','NEED').load())?.input?.text,'Nova',event)
    assert.equal(await app.entries.scope('another','NEED').load(),undefined)
    assert.equal(app.sent.length,0)
  }
})
test('a delayed write failure racing refocus cannot revive a removed photo or an old caption',async()=>{
  const app=fixture()
  const page=await app.open()
  page.addChatPhotos(['old'])
  page.write('Prethodna')
  await page.flush()
  page.removeChatPhoto('old')
  page.write('Nova')
  app.lockWrites(true)
  await Promise.all([page.flush(),page.refocus()])
  assert.equal(page.snapshot().text,'Nova')
  assert.equal(page.snapshot().chatMediaIds,undefined)
  app.lockWrites(false)
  await page.refocus()
  assert.deepEqual((await page.book.load())?.input,{text:'Nova',version:0,fromServer:false})
  assert.equal(app.reads.length+app.sent.length,0)
  page.close()
})
test('a remote turn waits for local draft recovery before becoming watch-only',async()=>{
  const {app,page}=await interruptedEditWrite()
  app.record({...previous,role:'NEED',requestId:'other',version:1},'SENT')
  await page.refocus()
  assert.equal(page.snapshot().loadFailed,true)
  assert.equal(page.snapshot().pending,undefined)
  assert.equal(page.snapshot().text,'Nova')
  app.lockWrites(false)
  await page.retry()
  const watch=page.snapshot().pending
  assert.ok(watch?.kind==='interview' && watch.watchOnly)
  assert.deepEqual((await page.book.load())?.input?.chatMediaIds,['slika'])
  assert.equal(app.sent.length,0)
  page.close()
})
test('rapid taps and focus overlap still issue one paid turn, one status and one fresh history after a lost response',async()=>{
  const app=fixture()
  app.io.send=async p=>{app.success(p);throw fail('NETWORK',true)}
  const page = await app.open()
  page.write('Jedna poruka')
  const first = page.send('Jedna poruka')
  assert.equal(page.snapshot().text,'')
  assert.equal(page.send('Jedna poruka'),undefined)
  await Promise.all([first,page.retry(),page.refocus(),page.checkAgain()])
  assert.equal(app.sent.length,1)
  assert.deepEqual(app.statuses,[app.sent[0]!.requestId])
  assert.deepEqual(app.reads,[app.sent[0]!.draftId])
  assert.deepEqual(app.changed,[false])
  assert.equal(page.snapshot().draft?.turns.length,1)
  assert.equal(page.snapshot().pending,undefined)
  assert.equal(page.snapshot().issue,undefined)
  assert.equal(await page.book.load(),undefined)
})
function connection(online:boolean) {
  const listeners=new Set<(connected:boolean)=>void>()
  return {
    isOnline:()=>online,
    subscribe(listener:(next:boolean)=>void){listeners.add(listener);return ()=>{listeners.delete(listener)}},
    change(next:boolean){online=next;for (const fn of listeners) fn(next)},
    count:()=>listeners.size,
  }
}
const finishCheck=()=>new Promise<void>(done=>setImmediate(done))
for (const role of ['NEED','WORKER'] as const) {
  test(role+' resumes a lost receipt on reconnect and never replays voice text or photos',async t=>{
    t.mock.timers.enable({apis:['setTimeout']})
    const app=fixture()
    const page=await app.open(role)
    const status=app.io.status
    const net=connection(false)
    const requests:string[]=[]
    app.io.status=async id=>{requests.push(id);throw fail('NETWORK',true)}
    if (role==='NEED') page.addChatPhotos(['a','b'])
    await page.send('Ipak u sredu, sa istim uslovima.',undefined,true)
    const sent=app.sent[0]!
    assert.equal(page.snapshot().recovery,'network')
    assert.equal(page.snapshot().unreceived,false)
    assert.equal((await page.book.load())?.operation?.kind,'interview')
    const stop=page.watchReceipt(page.snapshot(),net,()=>true)!
    t.mock.timers.tick(80_000)
    assert.deepEqual(requests,[sent.requestId])
    app.record(sent)
    app.io.status=status
    net.change(true)
    net.change(false)
    net.change(true)
    await finishCheck()
    stop()
    assert.equal(net.count(),0)
    assert.equal(page.snapshot().draft?.turns.at(-1)?.requestId,sent.requestId)
    assert.equal(page.snapshot().pending,undefined)
    assert.equal(page.snapshot().issue,undefined)
    assert.equal(page.snapshot().recovery,undefined)
    assert.deepEqual(app.statuses,[sent.requestId])
    assert.equal(app.sent.length,1)
    assert.equal(await page.book.load(),undefined)
    page.close()
  })
}

test('receipt failures retry only reads with backoff, then wait for an actual reconnection',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const app=fixture()
  const page=await app.open()
  const net=connection(true)
  const status=app.io.status
  let reads=0
  app.io.status=async()=>{reads++;throw fail('NETWORK',true)}
  await page.send('Da li može fotografija?')
  for (const delay of [1400,2800,5600]) {
    const previous=reads
    const stop=page.watchReceipt(page.snapshot(),net,()=>true)!
    t.mock.timers.tick(delay-1)
    assert.equal(reads,previous)
    t.mock.timers.tick(1)
    await finishCheck()
    stop()
    assert.equal(reads,previous+1)
  }
  assert.equal(page.snapshot().recovery,'reconnect')
  const stop=page.watchReceipt(page.snapshot(),net,()=>true)!
  t.mock.timers.tick(300_000)
  assert.equal(reads,4)
  app.io.status=status
  net.change(false)
  net.change(true)
  await finishCheck()
  stop()
  assert.equal(page.snapshot().unreceived,true)
  assert.equal(page.watchReceipt(page.snapshot(),net,()=>true),undefined)
  assert.equal(app.sent.length,1)
  assert.deepEqual(app.statuses,[app.sent[0]!.requestId])
  page.close()
})

test('a perpetually pending receipt stops polling and keeps the same message for a later read',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const app=fixture()
  const page=await app.open()
  const net=connection(true)
  app.io.send=async p=>{app.sent.push(p);return {id:p.draftId,state:'STARTED'}}
  app.io.status=async id=>{
    app.statuses.push(id)
    return {id:app.sent[0]!.draftId,state:'SENT'}
  }
  await page.send('Trebaju mi časovi jezika.')
  let elapsed=0
  for(let i=0;i<14;i++){
    const shown=page.snapshot()
    const stop=page.watchReceipt(shown,net,()=>true)!
    assert.ok(stop)
    elapsed+=Math.ceil(shown.delayMs)
    t.mock.timers.tick(Math.ceil(shown.delayMs))
    await finishCheck()
    stop()
  }
  assert.ok(elapsed>90_000 && elapsed<130_000)
  assert.equal((page.snapshot().issue as {code:string}).code,'INTERVIEW_UNKNOWN')
  assert.equal(page.watchReceipt(page.snapshot(),net,()=>true),undefined)
  assert.equal(net.count(),0)
  assert.equal(app.sent.length,1)
  assert.deepEqual(app.statuses,Array(14).fill(app.sent[0]!.requestId))
  const op=(await page.book.load())?.operation
  assert.equal(op?.kind,'interview')
  assert.equal(op.packet.requestId,app.sent[0]!.requestId)
  page.close()
})

test('a stale, hidden or closed receipt timer cannot check another turn or a paused screen',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const app=fixture()
  const page=await app.open()
  const net=connection(true)
  app.io.send=async p=>{app.sent.push(p);return {id:p.draftId,state:'SENT'}}
  await page.send('U utorak ujutro.')
  const shown=page.snapshot()
  const hide=page.watchReceipt(shown,net,()=>false)!
  t.mock.timers.tick(20_000)
  assert.equal(app.statuses.length,0)
  hide()
  const stale=page.watchReceipt(shown,net,()=>true)!
  app.record(app.sent[0]!)
  await page.checkAgain()
  await page.send('Može i u petak.')
  t.mock.timers.tick(20_000)
  await finishCheck()
  assert.deepEqual(app.statuses,[app.sent[0]!.requestId])
  stale()
  const close=page.watchReceipt(page.snapshot(),net,()=>true)!
  page.close()
  t.mock.timers.tick(20_000)
  close()
  assert.equal(app.statuses.length,1)
  assert.equal(net.count(),0)
})

test('a stalled response body cannot keep the receipt read open or finish it twice',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  let signal!:AbortSignal
  let release!:(value:string)=>void
  const pending=receiptRead(s=>{signal=s;return new Promise<string>(resolve=>{release=resolve})},()=>Error('NETWORK'))
  t.mock.timers.tick(12_000)
  await assert.rejects(pending,/NETWORK/)
  assert.ok(signal.aborted)
  release('late receipt')
  assert.equal(await receiptRead(async()=>123,()=>Error('NETWORK')),123)
})

test('a failed check only permits checking again, then confirmed UNKNOWN allows explicit identical replay',async()=>{
  const app=fixture()
  const page = await app.open()
  const status=app.io.status
  app.io.status=async()=>{throw fail('NETWORK',true)}
  page.addChatPhotos(['private'])
  await page.send('Poruka',undefined,true)
  assert.equal(page.uncertain(),true)
  assert.equal(page.snapshot().unreceived,false)
  app.io.status=status
  await page.retry()
  assert.equal(page.snapshot().unreceived,true)
  await page.checkAgain()
  assert.equal(app.sent.length,1)
  assert.equal(app.statuses.length,2)
  app.io.send=async p=>app.success(p)
  await page.retry(page.snapshot(),true)
  assert.equal(app.sent.length,2)
  assert.deepEqual(app.sent[0],app.sent[1])
  assert.equal(page.snapshot().draft?.turns.length,1)
  assert.equal(await page.book.load(),undefined)
})
test('a reopened UNKNOWN turn can be resent manually with the original ID but never with obsolete or new location access',async()=>{
  for (const originalConsent of [true,false]) {
    const app=fixture()
    const page=await app.open()
    page.addChatPhotos(['photo'])
    await page.send('Probni tekst',undefined,originalConsent)
    assert.equal(page.snapshot().unreceived,true)
    page.close()
    const original=app.sent[0]!
    assert.equal(original.locationAllowed,originalConsent || undefined)
    const replay=await app.open('NEED',original.draftId)
    await replay.checkAgain()
    assert.equal(app.sent.length,1)
    app.io.send=async p=>app.success(p)
    await replay.retry(replay.snapshot(),!originalConsent)
    const {locationAllowed:_,inlineLookup:__,mapAck:___,...manual}=original
    assert.equal(app.sent.length,2)
    assert.deepEqual(app.sent[1],JSON.parse(JSON.stringify(manual))) // the vault preserves the wire form
    assert.equal(replay.snapshot().pending,undefined)
    assert.equal(await replay.book.load(original.draftId),undefined)
    replay.close()
  }
})

test('a narrowed replay can recover the first map receipt without reauthorizing search',async()=>{
  const app=fixture(), first=await app.open()
  first.addChatPhotos(['photo'])
  await first.send('Probni trg, Novi Sad',undefined,true)
  const original=app.sent[0]!
  first.close()
  const next=await app.open('NEED',original.draftId)
  await next.checkAgain()
  app.io.send=async packet=>{
    assert.equal(packet.requestId,original.requestId)
    assert.deepEqual(packet.chatMediaIds,['photo'])
    assert.ok(!packet.locationAllowed && !packet.inlineLookup && !packet.mapAck)
    const draft=app.record(original)
    draft.facts={locations:['Novi Sad'],services:[{id:'paint',label:'Rad',modes:['ON_SITE']}],
      mapRequest:{turnId:original.requestId,queries:[original.text],suggestions:[{latitude:45.25,longitude:19.84,
        placeId:'gn:3194360',city:'Novi Sad',area:null,resolutionId:'proof'}]}}
    Object.assign(draft.turns[0]!,{mapAck:true,reply:'',placesChanged:true})
    return {id:draft.id,state:'DONE',draft}
  }
  const reads=app.statuses.length
  await next.retry(next.snapshot(),false)
  assert.equal(app.statuses.length,reads)
  assert.equal(next.snapshot().pending,undefined)
  assert.equal(next.snapshot().issue,undefined)
  assert.equal(inlinePointTurn(next.snapshot().draft),original.requestId)
  next.close()
})
test('a new interview leaves an unresolved receipt intact without repeating the previous request',async()=>{
  const app=fixture()
  const page=await app.open()
  await page.send('Prvi')
  await page.startNew()
  assert.equal(page.snapshot().pending,undefined)
  assert.equal(page.snapshot().text,'')
  assert.equal(await page.book.load(),undefined)
  const first = app.sent[0]!
  assert.equal((await page.book.load(first.draftId))?.operation?.kind,'interview')
  app.io.send=async p=>app.success(p)
  await page.send('Drugi')
  assert.equal(app.sent.length,2)
  assert.notEqual(app.sent[1]?.draftId,first.draftId)
  assert.notEqual(app.sent[1]?.requestId,first.requestId)
})

test('FAILED returns editable text and the exact private attachments until manually removed, including across back navigation',async()=>{
  const app=fixture()
  const page=await app.open()
  app.io.send=async packet=>{
    app.sent.push(packet)
    app.record(packet,'FAILED')
    return {id:packet.draftId,state:'FAILED',code:'CONTENT_REVIEW'}
  }
  page.addChatPhotos(['p1','p2'])
  await page.send('Opis')
  assert.equal(page.snapshot().text,'Opis')
  assert.deepEqual(page.snapshot().issue,fail('CONTENT_REVIEW'))
  assert.deepEqual(page.snapshot().chatMediaIds,['p1','p2'])
  assert.equal(page.removeChatPhoto('p2'),true)
  page.close()
  const again=await app.open()
  assert.equal(again.snapshot().text,'Opis')
  assert.deepEqual(again.snapshot().chatMediaIds,['p1'])
  assert.equal(again.snapshot().draft?.turns[0]?.state,'FAILED')
  assert.equal(app.sent.length,1)
  assert.deepEqual(app.changed,[false])
  app.io.send=async packet=>app.success(packet)
  await again.send('Nova poruka')
  assert.deepEqual(app.sent[1]?.chatMediaIds,['p1'])
  assert.equal(again.snapshot().draft?.turns.length,2)
  assert.equal(await again.book.load(),undefined)
})
test('worker edits preserve their target at the same revision and drop stale indexes without losing the text',async()=>{
  const app=fixture()
  const draft=app.record(previous)
  const page=await app.open('WORKER',draft.id)
  const focus={field:'capacity',serviceIndex:0} as const
  page.correct(focus)
  page.write('Radim samostalno')
  page.close()
  const back=await app.open('WORKER',draft.id)
  assert.deepEqual(back.snapshot().focus,focus)
  back.close()
  app.record({...previous,requestId:'newer',version:1})
  const later=await app.open('WORKER',draft.id)
  assert.equal(later.snapshot().focus,undefined)
  assert.equal(later.snapshot().text,'Radim samostalno')
  assert.equal(app.sent.length,0)
})
test('reopening verified history recovers a completed turn without polling or resending',async()=>{
  const app=fixture()
  const draft=app.record(previous)
  const packet={...previous,requestId:'lost',version:1,text:'Ponuda'}
  const book=app.entries.scope('user','WORKER')
  await book.begin({kind:'interview',packet})
  app.record(packet)
  const page=await app.open('WORKER',draft.id)
  assert.equal(page.snapshot().draft?.turns.length,2)
  assert.equal(page.snapshot().pending,undefined)
  assert.deepEqual([app.reads,app.statuses,app.sent],[[draft.id],[],[]])
  assert.equal(await book.load(draft.id),undefined)
})
function pendingMap() {
  const app=fixture()
  const draft=app.record({...previous,role:'NEED'})
  draft.facts.locations=['Novi Sad','Novi Sad']
  const pin={latitude:45.26,longitude:19.82,placeId:'gn:3194360',confirmed:true as const}
  const points=[pin,{...pin,longitude:19.85,note:'Drugi ulaz'}]
  const updated={...draft,version:draft.version+1,points}
  return {app,draft,points,updated}
}

function mapContinuation() {
  const {app,draft,points,updated}=pendingMap()
  const turnId=draft.turns[0]!.requestId
  const reply='Kada bi vam odgovaralo da počne prevoz?'
  const sessionId='d1db34ad-fd40-453f-bb51-5f9d75fe1a29'
  const token='a.'+btoa(JSON.stringify({sub:'user',session_id:sessionId,exp:Math.ceil(Date.now()/1000)+600}))+'.z'
  app.io.session=async()=>({user:{id:'user'},access_token:token})
  draft.facts.mapNext={turnId,topic:'time'}
  const answered:Draft={...updated,facts:{...updated.facts,mapNext:undefined,afterMap:{turnId,topic:'time',reply}}}
  let persisted=updated
  let reads=0
  const calls:unknown[]=[]
  const api:NonNullable<IO['confirmedMap']>={sessionId,canSend:()=>true,
    ask:async(body,token)=>{calls.push({body,token});persisted=answered;return {state:'CURRENT'}}}
  app.io.confirmedMap=api
  const commit=async(op:Parameters<IO['commit']>[0])=>{
    app.commits.push(op)
    app.io.get=async()=>{reads++;return persisted}
    return {id:draft.id}
  }
  app.io.commit=commit
  return {app,draft,points,updated,reply,answered,api,token,turnId,commit,calls,reads:()=>reads}
}

test('only a confirmed route can request the next question and the same receipt survives either lost response',async()=>{
  for(const lost of ['none','points','question']) {
    const {app,draft,points,answered,api,reply,token,commit,calls,reads}=mapContinuation()
    let page=await app.open('NEED',draft.id)
    page.write('Ovo još ne šaljem')
    page.addChatPhotos(['private-photo'])
    const ask=api.ask
    let phase:unknown
    api.ask=async(...args)=>{
      const entry=await page.book.load(draft.id)
      phase=[entry?.operation,entry?.input?.version]
      const result=await ask(...args)
      if(lost==='question') throw fail('NETWORK',true)
      return result
    }
    if(lost==='points')app.io.commit=async op=>{await commit(op);throw fail('NETWORK',true)}
    await page.mutate('drafts.points',{points})
    if(lost==='points') {
      assert.deepEqual(calls,[])
      page.close()
      page=await app.open('NEED',draft.id)
    }
    const state=page.snapshot()
    assert.deepEqual(phase,[undefined,2])
    assert.deepEqual(calls,[{body:{operation:'confirmedMap',requestId:app.commits[0]!.requestId,draftId:draft.id,version:2},token}])
    assert.deepEqual([reads(),app.commits.length,app.sent.length,app.statuses.length],[2,1,0,0])
    assert.deepEqual([state.askingMap,state.pending,state.issue,state.loadFailed],[undefined,undefined,undefined,false])
    assert.deepEqual([state.text,state.chatMediaIds],['Ovo još ne šaljem',['private-photo']])
    assert.equal(state.draft,answered)
    assert.equal(state.draft!.turns.length,1)
    assert.equal(mapQuestionAt(answered,answered.turns[0]!,visibleAfterMap(answered,false)),reply)
    const history={...answered,facts:{...answered.facts,afterMap:undefined},
      turns:[{...answered.turns[0]!,afterMapReply:reply}]}
    assert.equal(mapQuestionAt(history,history.turns[0]!,visibleAfterMap(history,false)),reply)
    assert.equal((await page.book.load(draft.id))?.operation,undefined)
    page.close()
    const again=await app.open('NEED',draft.id)
    assert.equal(again.snapshot().draft?.facts.afterMap?.reply,reply)
    assert.equal(calls.length,1)
    again.close()
  }
})

for (const duration of [10_000,11_900]) test('a confirmed question can finish in the model window at '+duration+' ms',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const {app,draft,points,api,reply,calls,reads}=mapContinuation()
  const ask=api.ask
  api.ask=async(...args)=>{
    await new Promise<void>(done=>setTimeout(done,duration))
    assert.equal(args[2].aborted,false)
    return ask(...args)
  }
  const page=await app.open('NEED',draft.id)
  page.write('Još nešto za kasnije')
  const save=page.mutate('drafts.points',{points})
  assert.equal(page.mutate('drafts.points',{points}),undefined)
  await finishCheck()
  t.mock.timers.tick(8_000)
  await finishCheck()
  assert.equal(page.snapshot().mapNoReply,undefined)
  t.mock.timers.tick(duration-8_000)
  await save
  assert.equal(page.snapshot().draft?.facts.afterMap?.reply,reply)
  assert.equal(page.snapshot().mapNoReply,undefined)
  assert.equal(page.snapshot().text,'Još nešto za kasnije')
  assert.deepEqual([app.commits.length,calls.length,reads(),app.sent.length],[1,1,2,0])
  page.close()
})

test('a quick return while the same map receipt is pending reads the late question without replaying it',async t=>{
  t.mock.timers.enable({apis:['setTimeout','Date'],now:Date.now()})
  const {app,draft,points,updated,answered,api,reply,reads}=mapContinuation()
  const first=await app.open('NEED',draft.id)
  first.write('Neposlata dopuna')
  first.addChatPhotos(['local'])
  const receipts:string[]=[]
  api.ask=async body=>{
    receipts.push(body.requestId)
    if (receipts.length===1) throw fail('NETWORK',true)
    return {state:'SKIP'} // An existing PENDING grant on a compatible server.
  }
  await first.mutate('drafts.points',{points})
  first.close()
  const back=await app.open('NEED',draft.id)
  const network=connection(true)
  assert.equal(back.snapshot().draft,updated)
  assert.equal(back.snapshot().mapNoReply,undefined)
  // A focus read can still return the same undecided revision.
  await back.refocus()
  let stop=back.watchReceipt(back.snapshot(),network,()=>true)
  assert.ok(stop)
  const pendingReads=reads()
  t.mock.timers.tick(3_000)
  await finishCheck()
  stop()
  assert.equal(reads(),pendingReads+1)
  assert.equal(back.snapshot().mapNoReply,undefined)
  app.io.get=async()=>answered
  back.write('Izmenjena dopuna')
  stop=back.watchReceipt(back.snapshot(),network,()=>true)
  assert.ok(stop)
  t.mock.timers.tick(14_000)
  await finishCheck()
  stop()
  assert.equal(back.snapshot().draft?.facts.afterMap?.reply,reply)
  assert.equal(back.snapshot().mapNoReply,undefined)
  assert.deepEqual([back.snapshot().text,back.snapshot().chatMediaIds],['Izmenjena dopuna',['local']])
  assert.equal(back.watchReceipt(back.snapshot(),network,()=>true),undefined)
  assert.deepEqual(receipts,[app.commits[0]!.requestId,app.commits[0]!.requestId])
  assert.deepEqual([app.commits.length,app.sent.length,network.count()],[1,0,0])
  back.close()
})

test('when a second view opens during the original map call only a visible receipt reader may observe it',async t=>{
  t.mock.timers.enable({apis:['setTimeout','Date'],now:Date.now()})
  const {app,draft,points,api,reply,reads,calls}=mapContinuation()
  const first=await app.open('NEED',draft.id)
  const ask=api.ask
  let attempts=0
  api.ask=async(...args)=>{
    if (++attempts>1) return {state:'SKIP'}
    await new Promise<void>(done=>setTimeout(done,10_000))
    return ask(...args)
  }
  const save=first.mutate('drafts.points',{points})
  await finishCheck()
  t.mock.timers.tick(8_020)
  first.close()
  const back=await app.open('NEED',draft.id)
  const network=connection(true)
  const before=reads()
  const hidden=back.watchReceipt(back.snapshot(),network,()=>false)
  assert.ok(hidden)
  t.mock.timers.tick(3_000)
  await save
  hidden()
  assert.equal(reads(),before)
  const visible=back.watchReceipt(back.snapshot(),network,()=>true)
  assert.ok(visible)
  t.mock.timers.tick(3_000)
  await finishCheck()
  visible()
  assert.equal(back.snapshot().draft?.facts.afterMap?.reply,reply)
  assert.deepEqual([app.commits.length,calls.length,attempts,reads()-before,app.sent.length],[1,1,1,1,0])
  back.close()
})

test('typing and network changes cannot multiply a slow map receipt read or spend its final check early',async t=>{
  t.mock.timers.enable({apis:['setTimeout','Date'],now:Date.now()})
  const {app,draft,points,updated,answered,api,reply}=mapContinuation()
  const page=await app.open('NEED',draft.id)
  api.ask=async()=>{throw fail('NETWORK',true)}
  await page.mutate('drafts.points',{points})
  const network=connection(true)
  let checks=0
  let finish!:()=>void
  const gate=new Promise<void>(resolve=>{finish=resolve})
  app.io.get=async()=>{
    checks++
    await gate
    return updated
  }
  let stop=page.watchReceipt(page.snapshot(),network,()=>true)!
  t.mock.timers.tick(3_000)
  await finishCheck()
  assert.equal(checks,1)
  for (const text of ['D','Da','Da li']) {
    stop()
    page.write(text)
    stop=page.watchReceipt(page.snapshot(),network,()=>true)!
    t.mock.timers.tick(1)
    await finishCheck()
  }
  finish()
  await finishCheck()
  stop()
  assert.equal(checks,1)
  stop=page.watchReceipt(page.snapshot(),network,()=>true)!
  network.change(false)
  network.change(true)
  await finishCheck()
  assert.equal(checks,1)
  app.io.get=async()=>{checks++;return answered}
  t.mock.timers.tick(12_000)
  await finishCheck()
  stop()
  assert.equal(page.snapshot().draft?.facts.afterMap?.reply,reply)
  assert.deepEqual([checks,page.snapshot().text,app.commits.length,app.sent.length,network.count()],[2,'Da li',1,0,0])
  page.close()
})

test('the read after an uncertain map receipt stops at a terminal result or a changed revision and preserves the editor',async t=>{
  t.mock.timers.enable({apis:['setTimeout','Date'],now:Date.now()})
  for (const outcome of ['timeout','failed','turn','version','pins','account','removed','done']) {
    const {app,draft,points,api,updated,answered,turnId,reply}=mapContinuation()
    const page=await app.open('NEED',draft.id)
    let requests=0,checks=0
    api.ask=async()=>{requests++;throw fail('NETWORK',true)}
    await page.mutate('drafts.points',{points})
    const network=connection(false)
    const stop=page.watchReceipt(page.snapshot(),network,()=>true)
    assert.ok(stop,outcome)
    app.io.get=async()=>{
      checks++
      if (outcome==='timeout') throw fail('NETWORK',true)
      if (outcome==='failed') return {...updated,turns:[{...updated.turns[0]!,mapFollowupFailed:true}]}
      if (outcome==='turn') return {...answered,turns:[...updated.turns,{...updated.turns[0]!,requestId:'new'}]}
      if (outcome==='version') return {...answered,version:answered.version+1}
      if (outcome==='pins') return {...answered,points:[...points].reverse()}
      if (outcome==='account') return {...answered,id:'other-draft'}
      return {...answered,stage:'READY'}
    }
    t.mock.timers.tick(16_000)
    assert.equal(checks,0)
    page.write('Samo moj unos')
    if (outcome==='removed') page.close()
    network.change(true)
    await finishCheck()
    stop()
    const end=page.snapshot()
    assert.equal(end.draft?.facts.afterMap?.reply,outcome==='done'?reply:undefined,outcome)
    assert.equal(end.text,'Samo moj unos')
    assert.deepEqual(end.draft?.points,points)
    assert.equal(end.mapNoReply,['timeout','failed','removed'].includes(outcome)?turnId:undefined,outcome)
    assert.deepEqual([checks,requests,app.commits.length,app.sent.length],[outcome==='removed'?0:1,1,1,0])
    if (outcome!=='removed') {
      assert.equal(page.watchReceipt(end,network,()=>true),undefined)
      page.close()
    }
  }
})

test('a saved pin remains usable if a confirmed-map question is skipped, absent or interrupted',async()=>{
  for(const mode of ['skip','disconnect','read','stale','blocked','revoked','login','ready','old','partial','other','active']) {
    const {app,draft,updated,points,api,turnId,reads}=mapContinuation()
    let calls=0,allowed=true
    api.canSend=()=>allowed
    if(mode==='blocked')allowed=false
    if(mode==='revoked') {
      const session=app.io.session
      app.io.session=async()=>{allowed=false;return session()}
    }
    if(mode==='login')api.sessionId='6da09397-c916-4a81-8b8f-b642d0c5eef1'
    if(mode==='ready')updated.stage='READY'
    if(mode==='old')updated.facts.afterMap={turnId,topic:'time',reply:'Kada?'}
    if(mode==='partial')updated.points=points.slice(0,1)
    if(mode==='other')updated.points=[points[1]!,points[0]!]
    if(mode==='active')updated.turns=[...draft.turns,{requestId:'later',state:'SENT',at:'',text:'Drugo',reply:null}]
    api.ask=async()=>{
      calls++
      if(mode==='disconnect')throw fail('NETWORK',true)
      if(mode==='read')app.io.get=async()=>{throw fail('NETWORK',true)}
      if(mode==='stale')app.io.get=async()=>({...updated,version:3})
      return {state:mode==='skip'?'SKIP':'CURRENT'}
    }
    const page=await app.open('NEED',draft.id)
    await page.mutate('drafts.points',{points})
    const state=page.snapshot()
    assert.equal(state.draft,updated,mode)
    assert.deepEqual([state.progress,state.pending,state.issue,state.loadFailed,state.askingMap],['idle',undefined,undefined,false,undefined],mode)
    assert.equal(state.mapNoReply,['disconnect','read'].includes(mode)?turnId:undefined,mode)
    assert.equal(calls,Number(['skip','disconnect','read','stale'].includes(mode)),mode)
    assert.equal(reads(),mode==='disconnect'?2:1,mode)
    assert.deepEqual([app.sent.length,app.commits.length],[0,1])
    assert.equal((await page.book.load(draft.id))?.operation,undefined)
    page.close()
  }
})

test('a lost follow-up read shows the saved pin without repeating the question or hiding its late arrival',async()=>{
  const {app,draft,api,points,calls,reply,turnId}=mapContinuation()
  const page=await app.open('NEED',draft.id)
  const ask=api.ask
  api.ask=async(...args)=>{
    const receipt=await ask(...args)
    const get=app.io.get
    app.io.get=async()=>{app.io.get=get;throw fail('NETWORK',true)}
    return receipt
  }
  page.write('Još nešto za kasnije')
  await page.mutate('drafts.points',{points})
  const status=page.snapshot()
  assert.equal(status.mapNoReply,turnId)
  assert.equal(status.text,'Još nešto za kasnije')
  assert.deepEqual(status.draft?.points,points)
  assert.equal((await page.book.load(draft.id))?.question,undefined)
  assert.deepEqual([calls.length,app.commits.length,app.sent.length],[1,1,0])
  page.close()
  const again=await app.open('NEED',draft.id)
  assert.equal(again.snapshot().mapNoReply,undefined)
  assert.equal(again.snapshot().draft?.facts.afterMap?.reply,reply)
  assert.deepEqual([calls.length,app.commits.length,app.sent.length],[1,1,0])
  again.close()
})

test('a terminal map failure survives re-entry and cancels an unresolved receipt without retrying',async()=>{
  for (const found of ['receipt','read','reopen']) {
    const {app,draft,updated,api,points,turnId}=mapContinuation()
    const failed:Draft={...updated,turns:[{...updated.turns[0]!,mapFollowupFailed:true}]}
    let requests=0
    api.ask=async()=>{
      requests++
      if (found==='receipt') return {state:'SKIP',reason:'FAILED'}
      if (found==='read') app.io.get=async()=>failed
      throw fail('NETWORK',true)
    }
    const page=await app.open('NEED',draft.id)
    page.write('Još jedna dopuna')
    await page.mutate('drafts.points',{points})
    assert.equal(page.snapshot().mapNoReply,turnId)
    assert.equal(!!(await page.book.load(draft.id))?.question,found==='reopen')
    page.close()
    app.io.get=async()=>failed
    const back=await app.open('NEED',draft.id)
    assert.equal(back.snapshot().mapNoReply,turnId)
    assert.equal(back.snapshot().draft,failed)
    assert.equal(back.snapshot().text,'Još jedna dopuna')
    assert.equal((await back.book.load(draft.id))?.question,undefined)
    assert.deepEqual([requests,app.commits.length,app.sent.length],[1,1,0])
    back.close()
  }
})

test('a stale map failure cannot replace a later answer or imply a failed attempt on another route',async()=>{
  const {app,draft,updated,turnId,answered,reply}=mapContinuation()
  const last={...updated.turns[0]!,mapFollowupFailed:true as const}
  const failed:Draft={...updated,turns:[last]}
  for (const other of [
    updated, {...failed,points:[]}, {...failed,stage:'READY' as const},
    {...failed,facts:{...failed.facts,mapNext:{turnId:'another',topic:'time' as const}}},
    {...failed,turns:[last,{...last,requestId:'newer'}]},
    {...failed,turns:[{...last,afterMapReply:reply}]}
  ]) {
    app.io.get=async()=>other
    const old=await app.open('NEED',draft.id)
    assert.equal(old.snapshot().mapNoReply,undefined)
    old.close()
  }
  app.io.get=async()=>failed
  const page=await app.open('NEED',draft.id)
  assert.equal(page.snapshot().mapNoReply,turnId)
  app.io.get=async()=>answered
  await page.refocus()
  assert.equal(page.snapshot().mapNoReply,undefined)
  assert.equal(page.snapshot().draft?.facts.afterMap?.reply,reply)
  assert.deepEqual([app.commits.length,app.sent.length],[0,0])
  page.close()
})

test('a failed map follow-up keeps the route and composition, without replay or a synthetic turn',async()=>{
  const {app,draft,updated,api,points,turnId,reads}=mapContinuation()
  let requests=0
  api.ask=async()=>{requests++;return {state:'SKIP',reason:'FAILED'}}
  const page=await app.open('NEED',draft.id)
  page.write('Još jedan detalj')
  const save=page.mutate('drafts.points',{points})
  assert.equal(page.mutate('drafts.points',{points}),undefined)
  await save
  const state=page.snapshot()
  assert.equal(state.mapNoReply,turnId)
  assert.deepEqual([state.text,state.draft,state.issue,state.progress,state.pending],
    ['Još jedan detalj',updated,undefined,'idle',undefined])
  assert.equal(state.draft!.turns.length,1)
  assert.equal((await page.book.load(draft.id))?.question,undefined)
  assert.deepEqual([requests,reads(),app.commits.length,app.sent.length],[1,1,1,0])
  app.io.send=async packet=>{
    const result=app.success(packet)
    result.draft!.facts={...updated.facts,mapNext:undefined}
    result.draft!.points=points
    return result
  }
  await page.send(state.text)
  assert.deepEqual(app.sent.map(m=>[m.text,m.version,m.draftId]),[[state.text,updated.version,draft.id]])
  assert.deepEqual(page.snapshot().draft?.points,points)
  assert.equal(page.snapshot().mapNoReply,undefined)
  page.close()
  const back=await app.open('NEED',draft.id)
  assert.deepEqual([requests,app.commits.length,app.sent.length],[1,1,1])
  back.close()
})

test('closing just after pin settlement preserves only the confirmed question receipt',async()=>{
  const {app,draft,points,calls,reply}=mapContinuation()
  const first=await app.open('NEED',draft.id)
  const settle=first.book.settle
  first.book.settle=async(...args)=>{
    const ok=await settle(...args)
    first.close()
    return ok
  }
  await first.mutate('drafts.points',{points})
  assert.deepEqual(calls,[])
  const parked=await first.book.load(draft.id)
  assert.equal(parked?.question?.requestId,app.commits[0]!.requestId)
  assert.equal(parked?.operation,undefined)
  const back=await app.open('NEED',draft.id)
  assert.equal(back.snapshot().draft?.facts.afterMap?.reply,reply)
  assert.deepEqual([calls.length,app.commits.length,app.sent.length],[1,1,0])
  assert.equal(await back.book.load(draft.id),undefined)
  back.close()
})

test('one lost question before delivery resumes on re-entry with the same receipt, never another pin or editor send',async()=>{
  const {app,draft,api,points,reply,calls}=mapContinuation()
  const first=await app.open('NEED',draft.id)
  const ask=api.ask
  let attempt:unknown
  api.ask=async body=>{attempt=body;throw fail('NETWORK',true)}
  const save=first.mutate('drafts.points',{points})
  assert.equal(first.mutate('drafts.points',{points}),undefined)
  await save
  const entry=await first.book.load(draft.id)
  assert.ok(entry?.question)
  assert.equal(entry.operation,undefined)
  assert.equal(await first.book.load(),undefined)
  assert.doesNotMatch(JSON.stringify(entry),/latitude|longitude|note|access_token|points/)
  first.write('Još ne šaljem')
  first.addChatPhotos(['private-file'])
  await first.flush()
  first.close()
  api.ask=ask
  const [a,b]=await Promise.all([app.open('NEED',draft.id),app.open('NEED',draft.id)])
  assert.equal(calls.length,1)
  assert.deepEqual((calls[0] as {body:unknown}).body,attempt)
  assert.ok([a,b].some(c=>c.snapshot().draft?.facts.afterMap?.reply===reply))
  for (const view of [a,b]) {
    assert.equal(view.snapshot().text,'Još ne šaljem')
    assert.deepEqual(view.snapshot().chatMediaIds,['private-file'])
    assert.equal((await view.book.load(draft.id))?.question,undefined)
    view.close()
  }
  const back=await app.open('NEED',draft.id)
  assert.equal(back.snapshot().draft?.facts.afterMap?.reply,reply)
  assert.deepEqual([calls.length,app.commits.length,app.sent.length],[1,1,0])
  back.close()
})

test('a map receipt is single-use across interruption, revision changes, revocation, races and session renewal',async()=>{
  for (const mode of ['lost','revoked','session','owner','turn','revision','inflight','forgotten','rejected','skip','expiry']) {
    const {app,draft,updated,api,points}=mapContinuation()
    const page=await app.open('NEED',draft.id)
    let tries=0
    api.ask=async()=>{
      tries++
      if (mode==='skip') return {state:'SKIP'}
      if (mode==='rejected') throw fail('UNAVAILABLE',false)
      throw fail('NETWORK',true)
    }
    const now=Date.now
    await page.mutate('drafts.points',{points})
    page.close()
    const session=app.io.session
    const allowed=api.canSend
    if (mode==='revoked') api.canSend=()=>false
    if (mode==='session') app.io.session=async()=>({user:{id:'user'},access_token:'fake'})
    if (mode==='owner') app.io.session=async()=>({user:{id:'another'},access_token:'fake'})
    if (mode==='turn') updated.facts.mapNext={turnId:'changed',topic:'time'}
    if (mode==='revision') updated.version++
    if (mode==='inflight') updated.turns=[...updated.turns,{requestId:'later',state:'SENT',at:'',text:'Novo',reply:null}]
    if (mode==='forgotten') await app.entries.forgetAccount('user')
    try {
      if (mode==='expiry') Date.now=()=>now()+6*60_000
      const resumed=await app.open('NEED',draft.id)
      assert.equal(resumed.snapshot().issue,undefined,mode)
      assert.equal((await resumed.book.load(draft.id))?.question,undefined,mode)
      resumed.close()
    } finally { Date.now=now }
    app.io.session=session
    api.canSend=allowed
    const again=await app.open('NEED',draft.id)
    assert.deepEqual([tries,app.commits.length,app.sent.length],[mode==='lost'?2:1,1,0],mode)
    again.close()
  }
})

test('a pending topic anchors the map but cannot itself render an assistant sentence',()=>{
  const {draft,turnId}=mapContinuation()
  draft.facts.services=[{id:'transport',modes:['ON_SITE']} as Draft['facts']['services'][number]]
  draft.turns.push({...draft.turns[0]!,requestId:'later'})
  assert.equal(inlinePointTurn(draft),turnId)
  assert.equal(visibleAfterMap(draft,false),undefined)
  assert.equal(mapQuestionAt(draft,draft.turns[0]!,undefined),undefined)
})

test('confirming a map never submits an unsent message, even when only its photo or a lost map receipt exists',async()=>{
  for(const lost of [false,true]) for(const fields of [
    {text:'Nova poruka',chatMediaIds:undefined},
    {text:'',chatMediaIds:['private-photo']},
    {text:'Novi opis',chatMediaIds:['private-photo','second']},
  ]) {
    const {app,draft,points,updated}=pendingMap()
    const page=await app.open('NEED',draft.id)
    page.write('Prethodni opis')
    page.addChatPhotos(['removed'])
    await page.flush()
    page.removeChatPhoto('removed')
    page.write(fields.text)
    if(fields.chatMediaIds) page.addChatPhotos(fields.chatMediaIds)
    app.io.commit=async op=>{
      app.commits.push(op)
      app.io.get=async()=>updated
      if(lost) throw fail('NETWORK',true)
      return {id:draft.id}
    }
    await page.mutate('drafts.points',{points})
    assert.deepEqual(app.commits.map(op=>[op.op,op.body]),[['drafts.points',{id:draft.id,version:1,points}]])
    assert.equal(page.snapshot().text,fields.text)
    assert.deepEqual(page.snapshot().chatMediaIds,fields.chatMediaIds)
    page.close()
    const opened=await app.open('NEED',draft.id)
    assert.equal(opened.snapshot().pending,undefined)
    assert.equal(opened.snapshot().draft?.version,2)
    assert.equal(opened.snapshot().text,fields.text)
    assert.deepEqual(opened.snapshot().chatMediaIds,fields.chatMediaIds)
    assert.equal((await opened.book.load(draft.id))?.input?.version,2)
    assert.deepEqual([app.sent.length,app.statuses.length,app.commits.length],[0,0,1])
    opened.close()
  }
})

test('a failed map journal write blocks the map RPC and leaves the newest input recoverable on refocus',async()=>{
  const {app,draft,points,updated}=pendingMap()
  const page=await app.open('NEED',draft.id)
  page.write('Staro')
  await page.flush()
  page.write('Novo')
  page.addChatPhotos(['pending'])
  app.lockWrites(true)
  await page.mutate('drafts.points',{points})
  assert.deepEqual(page.snapshot().issue,fail('INTERVIEW_POINT_STORAGE'))
  assert.equal(page.snapshot().pending,undefined)
  assert.equal(page.snapshot().text,'Novo')
  assert.deepEqual(page.snapshot().chatMediaIds,['pending'])
  app.lockWrites(false)
  await page.refocus()
  assert.deepEqual((await page.book.load(draft.id))?.input,
    {text:'Novo',chatMediaIds:['pending'],version:1,fromServer:true})
  assert.equal(app.commits.length+app.sent.length,0)
  app.io.get=async()=>updated
  await page.mutate('drafts.points',{points})
  assert.equal(app.commits.length,1)
  assert.equal(app.sent.length,0)
  assert.equal(page.snapshot().text,'Novo')
  assert.deepEqual(page.snapshot().chatMediaIds,['pending'])
  page.close()
})

test('a stale map cannot overwrite an editor changed or cleared by a second open screen at the same revision',async()=>{
  for(const other of ['replace','clear']) {
    const {app,draft,points}=pendingMap()
    const original=await app.open('NEED',draft.id)
    original.write('Prethodna poruka')
    original.addChatPhotos(['removed'])
    await original.flush()
    const current=await app.open('NEED',draft.id)
    current.removeChatPhoto('removed')
    current.write(other==='clear'?'':'Sa druge strane')
    if(other==='replace')current.addChatPhotos(['new-photo'])
    await current.flush()
    original.write('Zaostala izmena')
    await original.mutate('drafts.points',{points})
    assert.equal(app.commits.length+app.sent.length,0)
    assert.deepEqual(original.snapshot().issue,fail('STALE'))
    assert.equal(original.snapshot().loadFailed,true)
    assert.equal(original.snapshot().text,'Zaostala izmena')
    assert.equal(original.snapshot().chatMediaIds,undefined)
    assert.equal(original.send(original.snapshot().text),undefined)
    await original.retry()
    assert.equal(original.snapshot().text,current.snapshot().text)
    assert.deepEqual(original.snapshot().chatMediaIds,current.snapshot().chatMediaIds)
    assert.equal(original.snapshot().pending,undefined)
    original.close()
    current.close()
  }
})

test('an unrelated server edit retains the caption but cannot rebind a private photo or field on a map retry',async()=>{
  for(const lost of [false,true]) {
    const {app,draft,points,updated}=pendingMap()
    const page=await app.open('NEED',draft.id)
    page.write('Nezavršena izmena')
    page.correct({field:'title'})
    page.addChatPhotos(['private'])
    app.io.get=async()=>lost?{...updated,points:[]}:updated
    app.io.commit=async()=>{throw lost ? fail('NETWORK',true) : fail('STALE')}
    await page.mutate('drafts.points',{points})
    if(lost) {
      await page.checkAgain()
      assert.equal(page.snapshot().unreceived,true)
      app.io.commit=async()=>{throw fail('STALE')}
      await page.retry()
    }
    assert.equal(page.snapshot().text,'Nezavršena izmena')
    assert.equal(page.snapshot().chatMediaIds,undefined)
    assert.equal(page.snapshot().focus,undefined)
    const stored=(await page.book.load(draft.id))?.input
    assert.equal(stored?.text,'Nezavršena izmena')
    if(stored?.version===updated.version) {
      assert.equal(stored.chatMediaIds,undefined)
      assert.equal(stored.focus,undefined)
    }
    page.close()
    const reopened=await app.open('NEED',draft.id)
    assert.equal(reopened.snapshot().text,'Nezavršena izmena')
    assert.equal(reopened.snapshot().chatMediaIds,undefined)
    assert.deepEqual(reopened.snapshot().heldPhotos?.ids,['private'])
    assert.equal(reopened.snapshot().focus,undefined)
    assert.equal(app.sent.length,0)
    reopened.close()
  }
})

test('a saved route with a lost receipt unlocks its question on reopen without resending or trusting another edit',async()=>{
  for (const change of ['none','version','order','coordinate','place','note','proof','partial','hint']) {
    const app=fixture()
    const draft=app.record({...previous,role:'NEED'})
    const ask={turnId:previous.requestId,reply:'Kada Vam odgovara prevoz?'}
    draft.facts={services:[{id:'test',label:'Prevoz',modes:['ON_SITE']}],
      locations:['Novi Sad','Novi Sad'],afterMap:ask}
    const pin={latitude:45.26,longitude:19.82,placeId:'gn:3194360',confirmed:true as const}
    const submitted=[pin,{...pin,longitude:19.85,note:'Dvorište',resolutionId:'verified'}]
    const book=app.entries.scope('user','NEED')
    const op={kind:'change',draftId:draft.id,requestId:'route',op:'drafts.points',
      body:{id:draft.id,version:draft.version,points:submitted}} as const
    await book.begin(op)
    draft.version+=change==='version'?2:1
    draft.points=structuredClone(submitted)
    if (change==='order') draft.points.reverse()
    if (change==='coordinate') draft.points[1]={...draft.points[1]!,longitude:19.86}
    if (change==='place') draft.points[1]!.placeId='gn:792680'
    if (change==='note') draft.points[1]!.note='Drugi ulaz'
    if (change==='proof') draft.points[1]!.resolutionId='different'
    if (change==='partial') draft.points.pop()
    if (change==='hint') { draft.pointHints=draft.points; draft.points=[] }
    const page=await app.open('NEED',draft.id)
    const {pending,unreceived,draft:restored}=page.snapshot()
    assert.equal(unreceived,change!=='none',change)
    assert.deepEqual(pending,change==='none'?undefined:op,change)
    assert.deepEqual(visibleAfterMap(restored,false,pending),change==='none'?ask:undefined,change)
    assert.deepEqual([app.reads,app.sent,app.commits],[[draft.id],[],[]])
    page.close()
  }
})
test('a photo receipt requires both ordered lists on the exact next private draft, even after removing all photos',async()=>{
  for (const change of ['same','add','empty','version','order','selected-order','hidden','partial','missing','chat','invalid','stage','market']) {
    const app=fixture()
    const draft=app.record({...previous,role:'NEED'})
    const mediaIds=change==='empty'?[]:['first','second','third']
    const publicMediaIds=change==='empty'||change==='add'?[]:change==='invalid'?['other']:['first','third']
    const book=app.entries.scope('user','NEED')
    const op={kind:'change',draftId:draft.id,op:'drafts.photos',requestId:'gallery',
      body:{id:draft.id,version:draft.version,mediaIds,publicMediaIds}} as const
    await book.begin(op)
    draft.stage=change==='stage'?'ASK':'READY'
    draft.version+=change==='version'?2:1
    draft.mediaIds=[...mediaIds]
    draft.publicMediaIds=[...publicMediaIds]
    if (change==='order') draft.mediaIds.reverse()
    if (change==='selected-order') draft.publicMediaIds.reverse()
    if (change==='hidden') draft.publicMediaIds=[]
    if (change==='partial') draft.mediaIds.pop()
    if (change==='missing') delete draft.publicMediaIds
    if (change==='chat') {draft.mediaIds=[];draft.turns[0]!.chatMediaIds=mediaIds}
    if (change==='market') draft.market='BA'
    const page=await app.open('NEED',draft.id)
    const accepted=['same','add','empty'].includes(change)
    assert.equal(page.snapshot().unreceived,!accepted,change)
    assert.deepEqual(page.snapshot().pending,accepted?undefined:op,change)
    assert.deepEqual((await book.load(draft.id))?.operation,accepted?undefined:op,change)
    assert.deepEqual([app.reads,app.sent,app.commits],[[draft.id],[],[]])
    page.close()
  }
})
test('checking an interrupted gallery update reads before replaying and does not perform a second write',async()=>{
  const app=fixture()
  const draft=app.record({...previous,role:'NEED'})
  draft.stage='READY'
  const page=await app.open('NEED',draft.id)
  app.io.commit=async op=>{
    app.commits.push(op)
    // New object, just like the response to the subsequent drafts.get.
    const updated={...draft,version:draft.version+1,mediaIds:['one'],publicMediaIds:[]}
    app.io.get=async id=>{app.reads.push(id);return updated}
    throw fail('NETWORK',true)
  }
  await page.mutate('drafts.photos',{mediaIds:['one'],publicMediaIds:[]})
  assert.ok(page.snapshot().issue)
  assert.equal(page.snapshot().unreceived,false)
  assert.equal(app.reads.length,1)
  await page.retry()
  assert.equal(page.snapshot().pending,undefined)
  assert.equal(page.snapshot().issue,undefined)
  assert.deepEqual([app.reads,app.commits.length,app.sent],[[draft.id,draft.id],1,[]])
  page.close()
})
test('a watch-only turn from another device never becomes eligible for resubmission',async()=>{
  const app=fixture()
  const draft=app.record(previous,'SENT')
  const page=await app.open('WORKER',draft.id)
  assert.equal(page.snapshot().pending?.kind,'interview')
  app.io.status=async()=>({state:'UNKNOWN'})
  await page.checkAgain()
  assert.equal(page.snapshot().unreceived,false)
  await page.retry()
  assert.equal(app.sent.length,0)
})
for (const role of ['NEED','WORKER'] as const) {
  test(role+' a watched failure stays linked to the failed turn on return without replaying it',async()=>{
    const app=fixture(),packet={...previous,role}
    const draft=app.record(packet,'SENT')
    const page=await app.open(role,draft.id)
    draft.turns.pop()
    app.record(packet,'FAILED')
    await page.checkAgain()
    assert.equal(page.snapshot().text,packet.text)
    assert.equal(page.snapshot().restoredRequestId,packet.requestId)
    page.close()
    const again=await app.open(role,draft.id)
    assert.equal(again.snapshot().restoredRequestId,packet.requestId)
    assert.equal(again.snapshot().pending,undefined)
    assert.equal(app.sent.length,0)
    again.close()
  })
  test(role+' a verified retry answered on another device clears only the unchanged failed editor',async t=>{
    t.mock.timers.enable({apis:['Date'],now:Date.now()})
    for (const scenario of ['answered','retyped','unconfirmed','other','photo']) {
      if (role==='WORKER' && (scenario==='unconfirmed' || scenario==='photo')) continue
      const app=fixture(),draft=app.record({...previous,role})
      const page=await app.open(role,draft.id)
      app.io.send=async p=>{
        app.sent.push(p)
        return {id:p.draftId,state:'FAILED',draft:app.record(p,'FAILED'),code:'MODEL_TIMEOUT'}
      }
      if(scenario==='photo') page.addChatPhotos(['local'])
      await page.send('Može i popodne.')
      const first=app.sent[0]!
      if(scenario==='retyped') { page.write('');page.write(first.text) }
      page.close()
      t.mock.timers.tick(1_896_000)
      const remote=app.record({...first,requestId:'remote',text:scenario==='other'?'Druga izmena.':first.text})
      if(role==='NEED' && scenario!=='unconfirmed') remote.turns.at(-1)!.repeatOf=first.requestId
      const resumed=await app.open(role,draft.id)
      assert.equal(resumed.snapshot().text,scenario==='answered'?'':first.text,scenario)
      assert.equal(resumed.snapshot().focus,undefined)
      assert.equal((await resumed.book.load(draft.id))?.input?.text,scenario==='answered'?undefined:first.text,scenario)
      assert.equal(app.sent.length,1)
      assert.equal(app.statuses.length,0)
      resumed.close()
    }
  })
}
test('a published draft does not count as a confirmed delete, reusing the original mutation requires user action',async()=>{
  const app=fixture()
  const draft=app.record(previous)
  draft.stage='PUBLISHED'
  draft.resultId='published'
  const book=app.entries.scope('user','WORKER')
  const op={kind:'change',draftId:draft.id,requestId:'receipt',body:{id:draft.id,version:draft.version},op:'drafts.remove'} as const
  await book.begin(op)
  const page = await app.open('WORKER',draft.id)
  assert.deepEqual(page.snapshot().pending,op)
  assert.equal(page.snapshot().unreceived,true)
  assert.equal(app.commits.length,0)
  await page.retry()
  assert.deepEqual(app.commits,[op])
  assert.equal(page.snapshot().removed,true)
  assert.equal(book.valid(draft.id),false)
})
test('the same failed state preserves safe specific explanations and never exposes arbitrary provider errors',async()=>{
  for (const code of ['MESSAGE_SIZE','MODEL_BUDGET','CONTENT_REVIEW','INVALID_MODEL_RESPONSE','INVALID_COVERAGE',
    'INVALID_REPLY','PRIVATE_REPLY','INCOMPLETE_FIELDS','CONFLICTING_STATUS','INCOMPLETE_RESPONSE',
    'MODEL_UNAVAILABLE','MODEL_TIMEOUT','untrusted details']) {
    const app=fixture()
    const page=await app.open()
    app.io.send=async p=>({id:p.draftId,state:'FAILED',draft:app.record(p,'FAILED'),code})
    await page.send('Proba')
    assert.deepEqual(page.snapshot().issue,fail(code==='untrusted details'?'INTERVIEW_INTERRUPTED':code))
    assert.equal(page.snapshot().text,'Proba')
    assert.equal(page.snapshot().pending,undefined)
  }
})
for (const [role,text] of [['NEED','Može i popodne.'],['NEED',''],['WORKER','Može i popodne.']] as const) {
  test(role+(text?'':' photo only')+' links a restored editor to one failed receipt across visits, not to the caption',async()=>{
    const app=fixture()
    const page=await app.open(role)
    const photos=role==='NEED' ? ['prva','druga'] : undefined
    if (photos) page.addChatPhotos(photos)
    app.io.send=async p=>{
      app.sent.push(p)
      return {id:p.draftId,state:'FAILED',draft:app.record(p,'FAILED'),code:'MODEL_TIMEOUT'}
    }
    await page.send(text)
    const {requestId,draftId}=app.sent[0]!
    assert.equal(page.snapshot().restoredRequestId,requestId)
    page.close()
    const resumed=await app.open(role,draftId)
    assert.equal(resumed.snapshot().restoredRequestId,requestId)
    assert.equal(resumed.snapshot().sentId,undefined,'restoration is not a fresh send')
    assert.equal(resumed.snapshot().text,text)
    assert.deepEqual(resumed.snapshot().chatMediaIds,photos)
    assert.equal(resumed.snapshot().draft?.turns.length,1)
    assert.equal(app.sent.length,1)
    assert.deepEqual(app.statuses,[])
    if (photos) resumed.removeChatPhoto(photos[0]!)
    else { resumed.write(''); resumed.write(text) }
    assert.equal(resumed.snapshot().restoredRequestId,undefined)
    resumed.close()
    const edited=await app.open(role,draftId)
    assert.equal(edited.snapshot().text,text)
    assert.equal(edited.snapshot().restoredRequestId,undefined)
    assert.deepEqual(edited.snapshot().chatMediaIds,photos?.slice(1))
    app.io.send=async p=>app.success(p)
    await edited.send(text)
    assert.equal(app.sent.length,2)
    assert.notEqual(app.sent[1]?.requestId,requestId)
    assert.ok(!('restoredRequestId' in app.sent[1]!))
    assert.deepEqual(edited.snapshot().draft?.turns.map(t=>t.state),['FAILED','DONE'])
    edited.close()
  })
}
for (const role of ['NEED','WORKER'] as const) {
  test(role+' a status-only failed retry shows the restored message once and reopens the latest receipt',async()=>{
    const app=fixture(),page=await app.open(role)
    const text='Časovi engleskog.'
    app.io.send=async p=>{
      app.sent.push(p)
      const draft=app.record(p,'FAILED')
      if (app.sent.length>1) throw fail('NETWORK',true)
      return {id:p.draftId,state:'FAILED',code:'INVALID_MODEL_RESPONSE',draft}
    }
    const get=app.io.get
    app.io.get=async()=>{throw fail('NETWORK',true)}
    await page.send(text)
    await page.send(page.snapshot().text)
    const [first,second]=app.sent
    assert.notEqual(first!.requestId,second!.requestId)
    assert.deepEqual(app.statuses,[second!.requestId])
    assert.equal(page.snapshot().text,text)
    assert.equal(page.snapshot().draft?.turns.at(-1)?.requestId,first!.requestId)
    assert.equal(page.snapshot().restoredRequestId,first!.requestId)
    assert.equal((await page.book.load())?.input?.restoredRequestId,second!.requestId)
    assert.ok(!('restoredRequestId' in second!))
    page.close()
    app.io.get=get
    const again=await app.open(role)
    assert.equal(again.snapshot().draft?.turns.at(-1)?.requestId,second!.requestId)
    assert.equal(again.snapshot().restoredRequestId,second!.requestId)
    assert.equal(app.sent.length,2)
    again.close()
  })
}

test('the task retry link survives in the pending journal but never leaves the device',async()=>{
  const app=fixture()
  const earlier={...previous,role:'NEED' as const}
  const d=app.record(earlier,'FAILED')
  const page=await app.open(earlier.role,d.id)
  assert.equal(page.write(earlier.text,earlier.requestId),true)
  let onWire:PendingTurn|undefined
  app.io.send=async packet=>{
    onWire=packet
    throw fail('NETWORK',true)
  }
  await page.send(earlier.text)
  const entry=await page.book.load()
  assert.ok(entry?.operation?.kind==='interview')
  assert.equal(entry.operation.restoredRequestId,earlier.requestId)
  assert.ok(onWire && !('restoredRequestId' in onWire))
  page.close()
})
test('recovering text from history remembers the exact source but cannot replace a newer edit',async()=>{
  const app=fixture()
  const focus={field:'capacity' as const,serviceIndex:0}
  const draft=app.record({...previous,focus},'FAILED')
  const page=await app.open(previous.role,draft.id)
  assert.equal(page.write(previous.text,'different'),false)
  assert.equal(page.write(previous.text,previous.requestId),true)
  assert.deepEqual(page.snapshot().focus,focus)
  page.close()
  const resumed=await app.open(previous.role,draft.id)
  assert.equal(resumed.snapshot().restoredRequestId,previous.requestId)
  assert.deepEqual(resumed.snapshot().focus,focus)
  assert.equal(resumed.write('Novi unos'),true)
  assert.equal(resumed.write(previous.text,previous.requestId),false)
  assert.equal(resumed.snapshot().text,'Novi unos')
  assert.equal(resumed.snapshot().restoredRequestId,undefined)
  assert.deepEqual(app.sent,[])
  resumed.close()
})
test('a confirmed model timeout leaves input editable and never triggers a second send',async()=>{
  const app=fixture()
  const page=await app.open()
  app.io.send=async p=>{
    app.sent.push(p)
    app.record(p,'FAILED')
    return {id:p.draftId,state:'FAILED',code:'MODEL_TIMEOUT'}
  }
  page.addChatPhotos(['slika'])
  await page.send('Pitanje')
  assert.deepEqual(page.snapshot().issue,fail('MODEL_TIMEOUT'))
  assert.equal(page.snapshot().pending,undefined)
  assert.equal(page.snapshot().unreceived,false)
  assert.equal(page.snapshot().text,'Pitanje')
  assert.deepEqual(page.snapshot().chatMediaIds,['slika'])
  await page.checkAgain()
  await page.refocus()
  assert.equal(app.sent.length,1)
  assert.deepEqual(app.statuses,[])
  assert.deepEqual(page.snapshot().chatMediaIds,['slika'])
  app.io.send=async p=>app.success(p)
  await page.send(page.snapshot().text)
  assert.equal(app.sent.length,2)
  assert.notEqual(app.sent[0]?.requestId,app.sent[1]?.requestId)
  assert.deepEqual(app.sent[1]?.chatMediaIds,['slika'])
  page.close()
})
test('a confirmed FAILED stays editable after the following history fetch goes offline',async()=>{
  const app=fixture()
  const page=await app.open()
  const get=app.io.get
  app.io.get=async()=>{throw fail('NETWORK',true)}
  app.io.send=async packet=>{
    app.sent.push(packet)
    app.record(packet,'FAILED')
    return {id:packet.draftId,state:'FAILED',code:'MESSAGE_SIZE'}
  }
  page.addChatPhotos(['slika'])
  await page.send('Sačuvajte me')
  assert.equal(page.snapshot().text,'Sačuvajte me')
  assert.deepEqual(page.snapshot().issue,fail('MESSAGE_SIZE'))
  assert.deepEqual(page.snapshot().chatMediaIds,['slika'])
  assert.equal(page.snapshot().pending,undefined)
  assert.deepEqual(app.statuses,[])
  app.io.get=get
  page.close()
  const again=await app.open()
  assert.equal(again.snapshot().text,'Sačuvajte me')
  assert.equal(again.snapshot().draft?.turns[0]?.state,'FAILED')
  assert.equal(app.sent.length,1)
})
async function failedResume(role:Role) {
  const app=fixture()
  app.record({...previous,role})
  const packet:PendingTurn={draftId:'draft',requestId:'later',version:1,role,
    ...(role==='NEED' ? {text:'',chatMediaIds:['slika'],locationAllowed:true,inlineLookup:true} :
      {text:'Radim samostalno',focus:{field:'capacity',serviceIndex:0}})}
  app.record(packet,'FAILED')
  await app.entries.scope('user',role).begin({kind:'interview',packet})
  const get=app.io.get
  app.io.get=async()=>{throw fail('NETWORK',true)}
  const page=await app.open(role,packet.draftId)
  return {app,packet,page,online:()=>{app.io.get=get}}
}
for (const role of ['NEED','WORKER'] as const) {
  test(role+' FAILED on return keeps the original revision and input until history is readable',async()=>{
    const {app,page,packet,online}=await failedResume(role)
    assert.equal(page.snapshot().pending,undefined)
    assert.equal(page.snapshot().loadFailed,true)
    assert.equal(page.snapshot().text,'')
    assert.equal(page.snapshot().chatMediaIds,undefined)
    assert.equal(page.write('Ne menjajte'),false)
    await page.send('Ne šaljite')
    await page.retry()
    const entry=await page.book.load()
    assert.equal(entry?.operation,undefined)
    assert.deepEqual(entry?.input,{version:1,fromServer:true,text:packet.text,restoredRequestId:packet.requestId,
      ...(role==='NEED'?{chatMediaIds:packet.chatMediaIds}:{focus:packet.focus})})
    online()
    if (role==='WORKER') page.close()
    else await page.retry()
    const resumed=role==='WORKER' ? await app.open(role) : page
    const input=resumed.snapshot()
    assert.equal(input.loadFailed,false)
    assert.equal(input.restoredRequestId,packet.requestId)
    assert.equal(input.text,packet.text)
    assert.deepEqual(input.focus,packet.focus)
    assert.deepEqual(input.chatMediaIds,packet.chatMediaIds)
    assert.deepEqual(app.statuses,[packet.requestId])
    assert.equal(app.sent.length,0)
    app.io.send=async packet=>app.success(packet)
    await resumed.send(input.text,input.focus)
    assert.equal(app.sent.length,1)
    assert.equal(app.sent[0]?.version,1)
    assert.notEqual(app.sent[0]?.requestId,packet.requestId)
    assert.equal(app.sent[0]?.locationAllowed,undefined)
    assert.deepEqual(app.sent[0]?.chatMediaIds,packet.chatMediaIds)
    assert.deepEqual(app.sent[0]?.focus,packet.focus)
    assert.equal(await resumed.book.load(),undefined)
    resumed.close()
  })
}
test('a newer revision after an offline FAILED never gets a stale correction or photo',async()=>{
  for (const role of ['NEED','WORKER'] as const) {
    const {app,page,packet,online}=await failedResume(role)
    app.record({...previous,role,version:1,requestId:'other'})
    online()
    await page.retry()
    assert.equal(page.snapshot().draft?.version,2)
    assert.equal(page.snapshot().text,packet.text)
    assert.equal(page.snapshot().restoredRequestId,undefined)
    assert.equal(page.snapshot().focus,undefined)
    assert.equal(page.snapshot().chatMediaIds,undefined)
    assert.equal(app.sent.length,0)
    page.close()
  }
})
test('a lagging history cannot unlock a FAILED turn at revision zero',async()=>{
  const {app,page,online}=await failedResume('NEED')
  online()
  const get=app.io.get
  app.io.get=async id=>({...await get(id),version:0,turns:[]})
  await page.retry()
  assert.equal(page.snapshot().loadFailed,true)
  assert.equal(page.send('Ne šaljite'),undefined)
  assert.equal(app.sent.length,0)
  app.io.get=get
  await page.retry()
  assert.deepEqual(page.snapshot().chatMediaIds,['slika'])
  page.close()
})
async function heldEditor(text='',ids=['first','second']) {
  const app=fixture()
  const initial={...previous,role:'NEED' as const}
  const draft=app.record(initial)
  const page=await app.open('NEED',draft.id)
  if (text) page.write(text)
  page.correct({field:'title'})
  assert.ok(page.addChatPhotos(ids))
  await page.flush()
  const other={...initial,version:draft.version,requestId:'other'}
  return {app,draft,page,other}
}
test('a newer revision holds unsent private photos through a restart until a local choice and a separate send',async()=>{
  for(const text of ['','Opis']) for(const keep of [true,false]) {
    const {app,page,other,draft}=await heldEditor(text)
    const changed=app.record(other)
    await page.refocus()
    const first=page.snapshot()
    assert.deepEqual(first.heldPhotos?.ids,['first','second'])
    assert.equal(first.text,text)
    assert.equal(first.focus,undefined)
    assert.equal(first.chatMediaIds,undefined)
    assert.equal(page.send('Novi tekst'),undefined)
    assert.equal(page.addChatPhotos(['unrelated']),false)
    assert.equal(page.write('Ne prepisati'),false)
    assert.equal(page.mutate('tasks.publish'),undefined)
    page.close()
    const next=await app.open('NEED',draft.id)
    const review=next.snapshot()
    assert.deepEqual(review.heldPhotos?.ids,['first','second'])
    const reads=app.reads.length
    await next.resolvePhotos(review,keep)
    await next.resolvePhotos(review,!keep)
    assert.equal(next.snapshot().heldPhotos,undefined)
    assert.equal(app.reads.length,reads)
    next.close()
    const ready=await app.open('NEED',draft.id)
    const ids=keep?['first','second']:undefined
    assert.equal(ready.snapshot().text,text)
    assert.deepEqual(ready.snapshot().chatMediaIds,ids)
    assert.equal(ready.snapshot().heldPhotos,undefined)
    assert.equal(app.sent.length+app.commits.length,0)
    app.io.send=async packet=>app.success(packet)
    await ready.send(text)
    assert.equal(app.sent.length,keep || text ? 1 : 0)
    assert.deepEqual(app.sent[0]?.chatMediaIds,ids)
    if(app.sent.length) {
      assert.equal(app.sent[0].version,changed.version)
      assert.equal(app.sent[0].draftId,draft.id)
      assert.equal(app.sent[0].focus,undefined)
    }
    ready.close()
  }
})
test('a stale tap cannot recover photos after removal, a revision change, a write failure or sign-out',async()=>{
  const {app,page,other,draft}=await heldEditor('Izmena')
  app.record(other)
  await page.refocus()
  const earlier=page.snapshot()
  app.record({...other,version:other.version+1,requestId:'latest'})
  await page.refocus()
  await page.resolvePhotos(earlier,true)
  assert.equal(page.snapshot().chatMediaIds,undefined)
  const current=page.snapshot()
  app.lockWrites(true)
  await page.resolvePhotos(current,true)
  assert.deepEqual(page.snapshot().issue,fail('INTERVIEW_STORAGE'))
  assert.equal(page.snapshot().chatMediaIds,undefined)
  assert.deepEqual(page.snapshot().heldPhotos?.ids,['first','second'])
  app.lockWrites(false)
  const second=await app.open('NEED',draft.id)
  await second.resolvePhotos(second.snapshot(),false)
  second.write('Noviji unos')
  await second.flush()
  await page.resolvePhotos(current,true)
  assert.equal(page.snapshot().chatMediaIds,undefined)
  assert.equal(page.snapshot().text,'Noviji unos')
  assert.equal(page.snapshot().heldPhotos,undefined)
  second.close()
  page.close()
  const signed=await heldEditor()
  signed.app.record(signed.other)
  await signed.page.refocus()
  const old=signed.page.snapshot()
  await signed.app.entries.forgetAccount('user')
  await signed.page.resolvePhotos(old,true)
  assert.equal(signed.page.snapshot().chatMediaIds,undefined)
  assert.equal(signed.app.sent.length+app.sent.length,0)
  signed.page.close()
})
test('a watched receipt only offers still-unsent photos from this exact local draft',async()=>{
  const {app,page,draft,other}=await heldEditor('',['private','sent','public'])
  page.close()
  const live=app.record(other,'SENT')
  const watching=await app.open('NEED',draft.id)
  live.turns.pop()
  const done=app.record({...other,chatMediaIds:['sent']})
  done.mediaIds=['public']
  await watching.checkAgain()
  assert.equal(watching.snapshot().pending,undefined)
  assert.deepEqual(watching.snapshot().heldPhotos?.ids,['private'])
  assert.equal(watching.snapshot().chatMediaIds,undefined)
  const otherDraft=app.record({...other,draftId:'different',requestId:'different',version:0})
  const otherPage=await app.open('NEED',otherDraft.id)
  await otherPage.resolvePhotos(watching.snapshot(),true)
  assert.equal(otherPage.snapshot().chatMediaIds,undefined)
  assert.equal(otherPage.snapshot().heldPhotos,undefined)
  assert.equal(app.sent.length,0)
  watching.close()
  otherPage.close()
})
test('another device completing a turn never erases the local editor or retargets its field',async()=>{
  const app=fixture()
  const draft=app.record(previous)
  const page=await app.open('WORKER',draft.id)
  page.correct({field:'capacity',serviceIndex:0})
  page.write('Moja promena')
  page.close()
  const other={...previous,version:1,requestId:'other'}
  const live=app.record(other,'SENT')
  const watching=await app.open('WORKER',draft.id)
  live.turns.pop()
  app.record(other,'DONE')
  await watching.checkAgain()
  assert.equal(watching.snapshot().text,'Moja promena')
  assert.equal(watching.snapshot().focus,undefined)
  assert.equal(watching.snapshot().pending,undefined)
  assert.equal(app.sent.length,0)
})
test('a prior draft deleted on another device cannot block every new interview',async()=>{
  const app=fixture()
  await app.entries.scope('user','NEED').compose('deleted',{text:'privatno',version:2,fromServer:true})
  const page=await app.open()
  assert.equal(page.snapshot().loadFailed,true)
  page.close()
  const again=await app.open()
  assert.equal(again.snapshot().loadFailed,false)
  assert.equal(again.snapshot().text,'')
  assert.deepEqual(app.reads,['deleted'])
})
test('a button rendered as check cannot change into a billable replay between render and tap',async()=>{
  const app=fixture()
  const page=await app.open()
  const normal=app.io.status
  app.io.status=async()=>{throw fail('NETWORK',true)}
  await page.send('Pitajte')
  const shown=page.snapshot()
  app.io.status=normal
  await page.checkAgain()
  assert.equal(page.snapshot().unreceived,true)
  await page.retry(shown)
  assert.equal(app.sent.length,1)
  assert.equal(app.statuses.length,2)
})
test('two screens cannot dispatch the same manual retry while its first send is in flight',async()=>{
  const app=fixture()
  const first=await app.open()
  let allow!:()=>void
  const gate=new Promise<void>(resolve=>{allow=resolve})
  let started!:()=>void
  const ready=new Promise<void>(resolve=>{started=resolve})
  app.io.send=async packet=>{
    app.sent.push(packet)
    started()
    await gate
    return {id:packet.draftId,state:'DONE',draft:app.record(packet)}
  }
  const submission=first.send('Jedan zahtev')
  await ready
  const second=await app.open('NEED',app.sent[0]!.draftId)
  assert.equal(second.snapshot().unreceived,true)
  await second.retry()
  assert.equal(app.sent.length,1)
  assert.equal(second.snapshot().unreceived,false)
  allow()
  await submission
  assert.equal(first.snapshot().draft?.turns.length,1)
  await second.refocus()
  assert.equal(second.snapshot().pending,undefined)
  assert.equal(second.snapshot().draft?.turns.length,1)
  assert.equal(app.sent.length,1)
})

// The previous screen can finish after a fresh mount has already read the
// same receipt. Neither controller may submit the other screen's input.
async function overlappingTurn(outcome:'DONE'|'FAILED', initial:'SENT'|'UNKNOWN') {
  const app=fixture()
  const first=await app.open()
  let pending!:PendingTurn, announce!:()=>void, release!:()=>void
  const started=new Promise<void>(resolve=>{announce=resolve})
  const waiting=new Promise<void>(resolve=>{release=resolve})
  app.io.send=async packet=>{
    pending=packet
    app.sent.push(packet)
    announce()
    await waiting
    return {id:packet.draftId,state:outcome,draft:app.record(packet,outcome)}
  }
  first.addChatPhotos(['private'])
  const sending=first.send('Opis')
  await started
  first.close()
  const normal=app.io.status
  if (initial==='SENT') app.io.status=async id=>{
    app.statuses.push(id)
    return {state:'SENT',id:pending.draftId}
  }
  const current=await app.open()
  assert.equal(current.snapshot().unreceived,initial==='UNKNOWN')
  app.io.status=normal
  release()
  await sending
  return {app,current,pending}
}

test('a late owner receipt is reconciled on the resumed screen without a false lock or a second send',async()=>{
  for (const outcome of ['DONE','FAILED'] as const) for (const initial of ['SENT','UNKNOWN'] as const) {
    const {app,current,pending}=await overlappingTurn(outcome,initial)
    if (initial==='SENT') await current.checkAgain()
    else await current.retry()
    const state=current.snapshot()
    assert.equal(state.draft?.turns.at(-1)?.requestId,pending.requestId)
    assert.equal(state.draft?.turns.at(-1)?.state,outcome)
    assert.equal(state.pending,undefined)
    assert.equal(state.loadFailed,false)
    assert.equal(state.unreceived,false)
    assert.equal(state.text,outcome==='DONE'?'':'Opis')
    assert.deepEqual(state.chatMediaIds,outcome==='DONE'?undefined:['private'])
    assert.equal(app.sent.length,1)
    assert.deepEqual(app.reads,[pending.draftId])
    assert.equal(current.write('Sledeća'),true)
    current.close()
  }
})

test('a retry after another screen settled cannot overwrite a newer editor or outgoing turn',async()=>{
  for (const outgoing of [true,false]){
    const {app,current,pending}=await overlappingTurn('DONE','UNKNOWN')
    const input={text:'Nova',version:1,fromServer:true,chatMediaIds:['other']}
    const op={kind:'interview' as const,packet:{draftId:pending.draftId,role:pending.role,
      version:1,requestId:'next',text:'Nova',chatMediaIds:['other']}}
    if (outgoing) await current.book.begin(op)
    else await current.book.compose(pending.draftId,input)
    await current.retry()
    const stored=await current.book.load(pending.draftId)
    if (outgoing) {
      assert.deepEqual(stored?.operation,op)
      assert.deepEqual(current.snapshot().pending,op)
      assert.equal(current.write('Prethodna'),false)
    } else {
      assert.deepEqual(stored?.input,input)
      assert.deepEqual(current.snapshot().chatMediaIds,input.chatMediaIds)
      assert.equal(current.snapshot().text,input.text)
    }
    assert.equal(app.sent.length,1)
    current.close()
  }
})

test('a failed resume read keeps the original draft ID and cannot expose the result after logout or deletion',async()=>{
  for (const loss of ['network','logout','forget','otherRole','otherDraft']){
    const {app,current,pending}=await overlappingTurn('DONE','UNKNOWN')
    const read=app.io.get
    app.io.get=async id=>{
      const draft=await read(id)
      if (loss==='logout') await app.entries.forgetAccount('user')
      if (loss==='forget') await current.book.forget(id)
      if (loss==='network') throw fail('NETWORK',true)
      if (loss==='otherRole') return {...draft,role:'WORKER'}
      if (loss==='otherDraft') return {...draft,id:'another'}
      return draft
    }
    await current.retry()
    assert.equal(current.snapshot().loadFailed,true,loss)
    assert.equal(current.snapshot().draft,undefined)
    assert.equal(current.snapshot().pending,undefined)
    assert.equal(current.snapshot().text,'')
    assert.equal(current.snapshot().chatMediaIds,undefined)
    assert.equal(current.send('Upit'),undefined)
    assert.equal(await app.entries.scope('someone-else','NEED').load(),undefined)
    if (loss==='network') {
      app.io.get=read
      await current.retry()
      assert.equal(current.snapshot().draft?.id,pending.draftId)
      assert.deepEqual(app.reads,[pending.draftId,pending.draftId])
      assert.equal(current.snapshot().loadFailed,false)
    }
    assert.equal(app.sent.length,1)
    current.close()
  }
})

test('revocation between the verified response and journal settlement clears the superseded screen',async()=>{
  for (const loss of ['logout','forget']) {
    const {app,current,pending}=await overlappingTurn('DONE','SENT')
    const settle=current.book.settle
    current.book.settle=async (...args)=>{
      if (loss==='logout') await app.entries.forgetAccount('user')
      else await current.book.forget(pending.draftId)
      return settle(...args)
    }
    await current.checkAgain()
    const state=current.snapshot()
    assert.equal(state.loadFailed,true)
    assert.equal(state.draft,undefined)
    assert.equal(state.pending,undefined)
    assert.equal(state.text,'')
    assert.equal(state.chatMediaIds,undefined)
    assert.equal(current.send('Sledeća'),undefined)
    assert.equal(app.sent.length,1)
    current.close()
  }
})

test('a stale gallery when resuming refreshes the profile without discarding the open draft',async()=>{
  const app=fixture()
  const draft=app.record(previous)
  draft.stage='READY'
  draft.baseProfileVersion=2
  const page=await app.open('WORKER',draft.id)
  app.io.commit=async op=>{ app.commits.push(op); throw fail('STALE') }
  await page.mutate('work.accept',{profileVersion:2,confirmCapacity:true,previousIds:[]})
  assert.equal(page.snapshot().pending,undefined)
  assert.deepEqual(page.snapshot().issue,fail('STALE'))
  assert.equal(page.snapshot().draft?.id,draft.id)
  assert.ok(!page.snapshot().draft?.profileChanged)
  assert.deepEqual(app.changed,[true])
  assert.equal(app.commits.length,1)
  page.close()
})

test('a changed worker profile preserves the draft but cannot be reactivated from an older conversation',async()=>{
  for (const mode of ['rejected','after-read','no-receipt','history'] as const) {
    const app=fixture()
    const draft=app.record(previous)
    draft.stage='READY'
    draft.baseProfileVersion=2
    let changed=mode==='history'
    app.io.get=async id=>{
      app.reads.push(id)
      return {...draft,...(changed && {profileChanged:true})}
    }
    const page=await app.open('WORKER',draft.id)
    if (!changed) {
      page.write('Važna izmena')
      app.io.commit=async op=>{
        app.commits.push(op)
        changed=true
        if (mode==='no-receipt') throw fail('NETWORK',true)
        throw fail(mode==='rejected'?'PROFILE_CHANGED':'STALE')
      }
      await page.mutate('work.accept',{profileVersion:2,confirmCapacity:true})
      if (mode==='no-receipt') {
        assert.equal(page.snapshot().pending?.kind,'change')
        await page.retry()
      }
      assert.equal(page.snapshot().text,'Važna izmena')
      assert.deepEqual(page.snapshot().issue,fail('PROFILE_CHANGED'))
    }
    assert.equal(page.snapshot().pending,undefined)
    assert.equal(page.snapshot().draft?.profileChanged,true)
    assert.deepEqual(app.changed,[true])
    page.dismiss()
    assert.equal(page.send('Nova poruka'),undefined)
    assert.equal(page.mutate('work.accept'),undefined)
    assert.equal(page.mutate('drafts.points'),undefined)
    assert.equal(app.commits.length,mode==='history'?0:1)
    assert.equal(app.sent.length,0)
    await page.refocus()
    assert.equal(page.snapshot().draft?.profileChanged,true)
    assert.deepEqual(app.changed,[true])
    app.io.commit=async op=>{app.commits.push(op);return {id:op.draftId}}
    await page.mutate('drafts.remove')
    assert.equal(page.snapshot().removed,true)
    page.close()
  }
})

test('a previous work conversation can still check an unresolved receipt without sending the edit again',async()=>{
  const app=fixture()
  const draft=app.record(previous)
  let changed=false
  app.io.get=async()=>({...draft,...(changed && {profileChanged:true})})
  app.io.status=async id=>{app.statuses.push(id);return {state:'UNKNOWN'}}
  const page=await app.open('WORKER',draft.id)
  await page.send('Radim i prevode')
  assert.equal(page.snapshot().unreceived,true)
  changed=true
  await page.refocus()
  const shown=page.snapshot()
  assert.equal(shown.draft?.profileChanged,true)
  assert.equal(shown.pending?.kind,'interview')
  assert.equal(shown.unreceived,false)
  assert.equal(shown.issue && (shown.issue as {code:string}).code,'INTERVIEW_UNKNOWN')
  await page.retry()
  await page.retry({...page.snapshot(),unreceived:true})
  assert.equal(app.sent.length,1)
  assert.equal(app.statuses.length,4)
  assert.ok(app.statuses.every(id=>id===app.sent[0].requestId))
  assert.equal((await page.book.load(draft.id))?.operation?.kind,'interview')
  page.close()
})

test('a refused edit survives a lost refresh without becoming an unanswered message', async()=>{
  for (const choice of ['changed','unavailable','fresh','process-exit'] as const) {
    const app=fixture()
    const draft=app.record(previous)
    const page=await app.open('WORKER',draft.id)
    const text='Radim i vikendom'
    const focus={field:'capacity',serviceIndex:0} as const
    app.io.send=async packet=>{app.sent.push(packet);throw fail('STALE')}
    let interrupted=true
    let duringRead:Awaited<ReturnType<typeof page.book.load>>
    app.io.get=async id=>{
      app.reads.push(id)
      duringRead=await page.book.load(id)
      if (choice==='unavailable') throw fail('UNAVAILABLE')
      if (choice==='process-exit' && interrupted) page.close()
      if (interrupted) throw fail('NETWORK',true)
      return choice==='fresh' ? {...draft,version:draft.version+1} : {...draft,profileChanged:true}
    }
    await page.send(text,focus)
    assert.equal(duringRead?.operation,undefined)
    assert.equal(duringRead?.input?.text,text)
    assert.equal(duringRead?.input?.version,draft.version)
    interrupted=false
    if (choice==='process-exit') {
      const reopened=await app.open('WORKER',draft.id)
      assert.equal(reopened.snapshot().text,text)
      assert.equal(reopened.snapshot().pending,undefined)
      assert.equal(reopened.snapshot().draft?.profileChanged,true)
      assert.equal(reopened.send(text),undefined)
      reopened.close()
    } else {
      assert.equal(page.snapshot().loadFailed,true)
      assert.equal(page.snapshot().pending,undefined)
      assert.equal(page.send(text),undefined)
      if (choice==='unavailable') {
        assert.equal(page.snapshot().draft,undefined)
        assert.equal(page.snapshot().text,'')
      } else {
        await page.retry()
        assert.equal(page.snapshot().text,text)
        assert.equal(page.snapshot().loadFailed,false)
        if (choice==='fresh') {
          assert.equal(page.snapshot().focus,undefined)
          assert.equal(page.write('Druga izmena'),true)
        } else {
          assert.equal(page.snapshot().draft?.profileChanged,true)
          assert.equal(page.send(text),undefined)
        }
      }
      page.close()
    }
    assert.equal(app.sent.length,1)
    assert.equal(app.statuses.length,0)
    assert.equal(app.reads.length,choice==='unavailable'?2:3)
  }
})

test('a changed profile rejects a new edit once, keeps the text and opens current work',async()=>{
  const app=fixture()
  const draft=app.record(previous)
  const page=await app.open('WORKER',draft.id)
  app.io.send=async packet=>{app.sent.push(packet);throw fail('STALE')}
  app.io.get=async id=>{app.reads.push(id);return {...draft,profileChanged:true}}
  await page.send('Radim samo radnim danima')
  assert.deepEqual(page.snapshot().issue,fail('PROFILE_CHANGED'))
  assert.equal(page.snapshot().text,app.sent[0].text)
  assert.equal(page.snapshot().draft?.profileChanged,true)
  assert.equal(page.send('Novo'),undefined)
  assert.equal(app.statuses.length,0)
  assert.equal(app.sent.length,1)
  assert.equal(app.reads.length,2)
  page.close()
})

test('reloading an explicitly rejected task keeps a private photo only on the same draft revision',async()=>{
  for (const later of [false,true]) {
    const app=fixture()
    const draft=app.record({...previous,role:'NEED'})
    const page=await app.open('NEED',draft.id)
    page.addChatPhotos(['private'])
    app.io.send=async packet=>{app.sent.push(packet);throw fail('STALE')}
    app.io.get=async()=>({...draft,version:draft.version+Number(later)})
    await page.send('Detalj sa slike')
    assert.equal(page.snapshot().text,'Detalj sa slike')
    assert.deepEqual(page.snapshot().chatMediaIds,later?undefined:['private'])
    assert.deepEqual(page.snapshot().issue,fail('STALE'))
    assert.equal(app.sent.length,1)
    assert.equal(app.statuses.length,0)
    page.close()
  }
})

test('a profile changed before dispatch offers its current version instead of retrying the old question',async()=>{
  const app=fixture()
  const draft=app.record(previous)
  const page=await app.open('WORKER',draft.id)
  app.io.send=async packet=>{
    app.sent.push(packet)
    return {id:draft.id,state:'FAILED',code:'INTERRUPTED',draft:{...app.record(packet,'FAILED'),profileChanged:true}}
  }
  await page.send('Dodajte ovu uslugu')
  const state=page.snapshot()
  assert.equal(state.draft?.profileChanged,true)
  assert.equal(state.text,app.sent[0].text)
  assert.deepEqual(state.issue,fail('PROFILE_CHANGED'))
  assert.equal(state.pending,undefined)
  assert.equal(page.send(state.text),undefined)
  assert.equal(app.sent.length,1)
  assert.equal(app.reads.length,1)
  assert.equal(app.statuses.length,0)
  page.close()
})

test('a definitive refusal keeps a competing turn read-only and respects simultaneous publication',async()=>{
  for (const published of [false,true]) {
    const app=fixture()
    const draft=app.record(previous)
    const page=await app.open('WORKER',draft.id)
    app.io.send=async packet=>{
      app.sent.push(packet)
      throw fail(published?'ALREADY_PUBLISHED':'TURN_IN_PROGRESS')
    }
    app.io.get=async()=>published ? {...draft,stage:'PUBLISHED',resultId:'winner'} :
      app.record({...previous,requestId:'other-device',text:'Dopuna drugde',version:1},'SENT')
    await page.send('Neposlata dopuna')
    const state=page.snapshot()
    if (published) {
      assert.equal(state.published,'winner')
      assert.equal(state.text,'')
      assert.equal((await page.book.load(draft.id))?.input,undefined)
    } else {
      const watch=state.pending
      assert.equal(watch?.kind==='interview' && watch.watchOnly,true)
      assert.equal(watch?.kind==='interview' && watch.packet.requestId,'other-device')
      assert.equal((await page.book.load(draft.id))?.input?.text,'Neposlata dopuna')
    }
    assert.equal(page.send('Nova'),undefined)
    assert.equal(app.sent.length,1)
    assert.equal(app.statuses.length,0)
    page.close()
  }
})
