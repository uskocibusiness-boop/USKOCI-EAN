import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, {act,createElement as h} from 'react'
import ts from 'typescript'
import * as updates from '../../src/updates/play-session.ts'
import * as theme from '../../src/ui/theme.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const code=ts.transpileModule(readFileSync(new URL('../../src/updates/play-notice.tsx',import.meta.url),'utf8'),{
  compilerOptions:{jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},
}).outputText
type Props={testID?:string;children?:React.ReactNode;label?:string;onPress?:()=>void;onTouchStart?:()=>void;icon?:unknown;
  pointerEvents?:string;importantForAccessibility?:string;accessibilityViewIsModal?:boolean;onAccessibilityEscape?:()=>void}
const empty=()=>null
const available:updates.PlayStatus={state:'available',versionCode:70}
function screen(ctx:import('node:test').TestContext, store=true, system:'android'|'ios'='android'){
  const doc={nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty,removeEventListener:empty})
  const inputs=new Map<string,Props>()
  const calls:string[]=[],loads:string[]=[]
  let focused=true, back:(()=>boolean)|undefined, report:((value:updates.PlayStatus)=>void)|undefined
  const bridge:updates.PlayUpdates={
    async check(){calls.push('check');return available},
    async start(){calls.push('start');return {...available,state:'downloading'}},
    async complete(){calls.push('complete');return {state:'unavailable',versionCode:0}},
    addListener(_,notify){report=notify;return {remove(){report=undefined}}},
  }
  let intro=true
  const viewport={width:360,height:800,fontScale:1}
  const events=new Map<string,(next:string)=>void>()
  const app={currentState:'active',addEventListener:(name:string,cb:(next:string)=>void)=>{
    events.set(name,cb)
    return {remove:()=>{events.delete(name)}}
  },go(next:string){this.currentState=next;events.get('change')?.(next)},
  window(focus:boolean){events.get(focus?'focus':'blur')?.('')}}
  function capture(props:Props){
    const id=props.testID
    React.useLayoutEffect(()=>{
      if(!id)return
      inputs.set(id,props)
      return ()=>{if(inputs.get(id)===props)inputs.delete(id)}
    },[props,id])
    return props.children??null
  }
  const mods:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'expo-router':{useIsFocused:()=>focused},
    'react-native':{AppState:app,Platform:{OS:system},View:capture,ScrollView:capture,ActivityIndicator:empty,
      useWindowDimensions:()=>viewport,
      StyleSheet:{create:(x:unknown)=>x},BackHandler:{addEventListener:(name:string,cb:()=>boolean)=>{
        assert.equal(name,'hardwareBackPress');back=cb;return {remove(){back=undefined}}
      }}},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({left:0,right:0,top:0,bottom:0})},
    expo:{requireOptionalNativeModule:(name:string)=>{loads.push(name);return store?bridge:null}},'./play-session':updates,
    '@/data/client':{build:{target:system==='ios'?'appstore':'play'}},'@/i18n':{useT:()=>String},'@/ui/theme':theme,
    '@/entry/intro':{useIntroReady:()=>intro},'@/ui/art':{Art:empty},
    '@/ui/controls':{T:empty,IconButton:capture,Button:capture,Touch:capture},
    '@/ui/icons':{XIcon:empty,DownloadSimpleIcon:empty},
  }
  const out:Record<string,React.ComponentType<any>>={}
  new Function('exports','require',code)(out,(id:string)=>mods[id]??{})
  function draw(active=true,quiet=true,about=false){
    focused=active
    const route=h(capture,{testID:'route-content'},h(out.PlayNotice!,{quiet,about}))
    return act(async()=>root.render(h(out.PlayFrame??React.Fragment,null,route)))
  }
  ctx.after(async()=>{await act(async()=>root.unmount());assert.equal(back,undefined);assert.equal(report,undefined);assert.equal(events.size,0)})
  return {app,draw,loads,events,visible:()=>[...inputs.keys()],hide:()=>act(async()=>root.render(null)),bridge,calls,viewport,intro:(done:boolean)=>{intro=done},back:()=>back?.(),get:(key:string)=>inputs.get('play-update'+key),
    report:(value:updates.PlayStatus)=>act(async()=>report!(value))}
}

test('App Store keeps Home and About usable without loading Play or intercepting input',async ctx=>{
  // Deliberately offer a working Android module to catch an accidental lookup on iOS.
  const view=screen(ctx,true,'ios')
  for(const about of [false,true]){
    await view.draw(true,true,about)
    assert.deepEqual(view.visible(),['route-content'])
    assert.deepEqual(view.loads,[])
    assert.deepEqual(view.calls,[])
    assert.equal(view.events.size,0)
    assert.equal(view.back(),undefined)
  }
})

test('Home offers only when quiet and focused; Back defers, About stays inline',async ctx=>{
  const view=screen(ctx)
  await view.draw(false)
  assert.deepEqual(view.calls,[])
  await view.draw(true,false)
  assert.equal(view.get('-prompt'),undefined)
  await view.draw()
  assert.equal(view.get('-prompt')?.accessibilityViewIsModal,true)
  assert.equal(view.get('-background')?.pointerEvents,'none')
  assert.equal(view.get('-background')?.importantForAccessibility,'no-hide-descendants')
  assert.equal(view.get('-confirm')?.label,'Ažurirajte')
  assert.equal(view.get('-later')?.label,'Podsetite me kasnije')
  await act(async()=>{assert.equal(view.back(),true)})
  assert.equal(view.get('-background')?.pointerEvents,'auto')
  assert.equal(view.get('-prompt'),undefined)
  await view.draw(false)
  await view.draw()
  assert.equal(view.get('-prompt'),undefined)
  await view.draw(true,true,true)
  assert.ok(view.get('-confirm'))
  assert.equal(view.get('-prompt'),undefined)
  assert.deepEqual(view.calls,['check'])
})

test('one tap requests Play once; flexible download still needs an explicit restart',async ctx=>{
  const view=screen(ctx)
  await view.draw()
  const press=view.get('-confirm')!.onPress!
  await act(async()=>{press();press()})
  assert.deepEqual(view.calls,['check','start'])
  assert.equal(view.get('-prompt'),undefined)
  assert.equal(view.get('-confirm'),undefined)
  await view.report({...available,state:'downloaded'})
  await act(async()=>press())
  assert.deepEqual(view.calls,['check','start'])
  assert.ok(view.get('-prompt'))
  assert.equal(view.get('-confirm')?.label,'Ponovo pokrenite aplikaciju')
  await act(async()=>view.get('-confirm')!.onPress!())
  assert.deepEqual(view.calls,['check','start','complete'])
})

test('late tap after losing Home focus or leaving the app cannot launch Play',async ctx=>{
  const view=screen(ctx)
  await view.draw()
  const press=view.get('-confirm')!.onPress!
  view.app.currentState='background'
  await act(async()=>press())
  view.app.currentState='active'
  await view.draw(false)
  assert.equal(view.get('-prompt'),undefined)
  await act(async()=>press())
  assert.deepEqual(view.calls,['check'])
})

test('declining Play or losing its service never blocks the tabs',async ctx=>{
  const view=screen(ctx)
  view.bridge.start=async()=>({...available,state:'cancelled'})
  await view.draw()
  await act(async()=>view.get('-confirm')!.onPress!())
  assert.equal(view.get('-prompt'),undefined)
  assert.equal(view.get('-background')?.pointerEvents,'auto')
  await view.draw(true,true,true)
  view.bridge.start=async()=>{throw Error('offline')}
  await act(async()=>view.get('-confirm')!.onPress!())
  assert.ok(view.get('-confirm'))
  assert.equal(view.get('-prompt'),undefined)
  assert.equal(view.get('-background')?.pointerEvents,'auto')
})

test('missing bridge has no prompt, subscription or blocking surface',async ctx=>{
  const view=screen(ctx,false)
  await view.draw()
  assert.deepEqual(view.calls,[])
  assert.equal(view.get('-prompt'),undefined)
  assert.equal(view.get('-background'),undefined)
  assert.equal(view.back(),undefined)
})

test('only a clean Home tap can choose Play-managed installation; interruption defers',async ctx=>{
  const view=screen(ctx)
  view.bridge.startHome=async()=>{view.calls.push('home');return {...available,state:'cancelled'}}
  view.bridge.leaveHome=()=>{view.calls.push('leave')}
  await view.draw()
  assert.deepEqual(view.calls,['check'])
  const press=view.get('-confirm')!.onPress!
  await act(async()=>{press();press()})
  assert.deepEqual(view.calls,['check','home'])
  assert.equal(view.get('-prompt'),undefined)
  await view.draw(false)
  await view.draw()
  assert.deepEqual(view.calls,['check','home','leave'])
  assert.equal(view.get('-prompt'),undefined)
})

test('leaving Home before the offer or an About tap keeps flexible mode',async ctx=>{
  const view=screen(ctx)
  view.bridge.startHome=async()=>assert.fail('must remain flexible')
  view.bridge.leaveHome=()=>view.calls.push('leave')
  await view.draw(true,false)
  await view.draw(false)
  await view.draw()
  await act(async()=>view.get('-confirm')!.onPress!())
  assert.deepEqual(view.calls,['check','leave','start'])
  await view.report(available)
  await view.draw(false)
  await view.draw(true,true,true)
  await act(async()=>view.get('-confirm')!.onPress!())
  assert.deepEqual(view.calls,['check','leave','start','start'])
})

test('a fresh explicit choice is required for an interrupted immediate flow',async ctx=>{
  const view=screen(ctx)
  const interrupted={...available,homeOnly:true}
  view.bridge.check=async()=>interrupted
  view.bridge.startHome=async()=>{view.calls.push('resume');return {...available,state:'downloading'}}
  view.bridge.leaveHome=()=>view.calls.push('leave')
  await view.draw()
  assert.deepEqual(view.calls,[])
  await act(async()=>view.get('-confirm')!.onPress!())
  assert.deepEqual(view.calls,['resume'])
  await view.report(interrupted)
  await view.draw(true,true,true)
  assert.equal(view.get('-confirm'),undefined)
  await view.draw()
  assert.equal(view.get('-confirm'),undefined)
  assert.deepEqual(view.calls,['resume','leave'])
})

test('leaving Home while Play rechecks revokes the pending Home request',async ctx=>{
  const view=screen(ctx)
  let finish!:(result:updates.PlayStatus)=>void
  view.bridge.startHome=()=>new Promise(done=>{finish=done;view.calls.push('pending')})
  view.bridge.leaveHome=()=>view.calls.push('leave')
  await view.draw()
  await act(async()=>view.get('-confirm')!.onPress!())
  await view.draw(false)
  assert.deepEqual(view.calls,['check','pending','leave'])
  await act(async()=>finish({...available,state:'cancelled'}))
  await view.draw()
  assert.equal(view.get('-prompt'),undefined)
})

test('leaving and returning does not strand an immediate-only action',async ctx=>{
  const view=screen(ctx)
  view.bridge.check=async()=>({...available,homeOnly:true})
  view.bridge.startHome=async()=>assert.fail('must wait for a fresh entry')
  view.bridge.leaveHome=()=>view.calls.push('leave')
  await view.draw()
  assert.ok(view.get('-prompt'))
  await act(async()=>view.app.go('background'))
  await act(async()=>view.app.go('active'))
  assert.deepEqual(view.calls,['leave'])
  assert.equal(!!view.get('-prompt'),false)
  assert.equal(view.get('-background')?.pointerEvents,'auto')
})

test('Home waits for the intro and window focus, no second window or background press',async ctx=>{
  const view=screen(ctx)
  view.intro(false)
  await view.draw()
  assert.equal(!!view.get('-prompt'),false)
  view.intro(true)
  await view.draw()
  const press=view.get('-confirm')!.onPress!
  await act(async()=>view.app.window(false))
  assert.equal(!!view.get('-prompt'),false)
  await act(async()=>press())
  assert.deepEqual(view.calls,['check'])
  await act(async()=>view.app.window(true))
  await act(async()=>view.get('-confirm')!.onPress!())
  assert.deepEqual(view.calls,['check','start'])
})

test('a portrait phone at 200% retains one action and no decorative button icon',async ctx=>{
  const view=screen(ctx)
  view.viewport.fontScale=2
  view.bridge.startHome=async()=>{view.calls.push('home');return {...available,state:'downloading',homeOnly:true}}
  view.bridge.leaveHome=()=>view.calls.push('leave')
  await view.draw()
  assert.equal(view.get('-confirm')?.icon,undefined)
  assert.equal(view.get('-confirm')?.label,'Ažurirajte')
  await act(async()=>view.get('-confirm')!.onPress!())
  assert.deepEqual(view.calls,['check','home'])
  assert.equal(!!view.get('-prompt'),false)
  assert.equal(view.get('-background')?.pointerEvents,'auto')
})

test('a return from Play still on Home rechecks managed progress and offers continuation once',async ctx=>{
  const view=screen(ctx)
  const interrupted={...available,homeOnly:true}
  let finish!:(result:updates.PlayStatus)=>void
  view.bridge.startHome=()=>new Promise(done=>{finish=done;view.calls.push('home')})
  view.bridge.leaveHome=()=>view.calls.push('leave')
  await view.draw()
  await act(async()=>view.get('-confirm')!.onPress!())
  view.bridge.check=async()=>{view.calls.push('recheck');return interrupted}
  await act(async()=>view.app.go('background'))
  await act(async()=>view.app.go('active'))
  assert.deepEqual(view.calls,['check','home'])
  await act(async()=>finish({...interrupted,state:'downloading'}))
  assert.deepEqual(view.calls,['check','home','recheck'])
  assert.ok(view.get('-prompt'))
  await act(async()=>view.get('-later')!.onPress!())
  assert.equal(!!view.get('-prompt'),false)
  assert.equal(view.get('-background')?.pointerEvents,'auto')
})

test('Play rejection on return neither rechecks nor reopens the offer',async ctx=>{
  const view=screen(ctx)
  let finish!:(result:updates.PlayStatus)=>void
  view.bridge.startHome=()=>new Promise(done=>{finish=done;view.calls.push('home')})
  view.bridge.leaveHome=()=>view.calls.push('leave')
  await view.draw()
  await act(async()=>view.get('-confirm')!.onPress!())
  await act(async()=>view.app.go('background'))
  await act(async()=>view.app.go('active'))
  await act(async()=>finish({...available,state:'cancelled'}))
  assert.deepEqual(view.calls,['check','home'])
  assert.equal(!!view.get('-prompt'),false)
  assert.equal(view.get('-background')?.pointerEvents,'auto')
})

for (const about of [false,true]) {
  for (const exit of ['stay','navigate','blur'] as const) {
    test('deferred flexible launch from '+(about?'About':'Home')+' with '+exit, async ctx=>{
      const view=screen(ctx)
      let entry=0, answer!:()=>void
      view.bridge.leaveScreen=()=>{entry++}
      view.bridge.leaveHome=()=>{}
      view.bridge.startHome=async()=>assert.fail('must remain flexible')
      view.bridge.start=()=>new Promise(done=>{
        const atEntry=entry
        view.calls.push('start')
        answer=()=>{
          if (atEntry!==entry) return done({...available,state:'cancelled'})
          view.calls.push('dialog')
          done({...available,state:'downloading'})
        }
      })
      if (!about) {
        await view.draw(true,false)
        await view.draw(false)
      }
      await view.draw(true,true,about)
      await act(async()=>view.get('-confirm')!.onPress!())
      if (exit==='navigate') {
        await view.draw(false,true,about)
        await view.draw(true,true,about)
      } else if (exit==='blur') {
        await act(async()=>view.app.window(false))
        await act(async()=>view.app.window(true))
      }
      await act(async()=>answer())
      if (exit!=='stay') {
        assert.deepEqual(view.calls,['check','start'])
        assert.equal(view.get('-prompt'),undefined)
        await view.draw(true,true,true)
        await act(async()=>view.get('-confirm')!.onPress!())
        await act(async()=>answer())
      }
      const expected=exit==='stay'?['check','start','dialog']:['check','start','start','dialog']
      assert.deepEqual(view.calls,expected)
      await view.draw(false,true,about)
      await view.report({...available,state:'downloaded'})
      await view.draw(true,true,true)
      assert.ok(view.get('-confirm'))
      assert.deepEqual(view.calls,expected)
    })
  }
}

for (const wait of ['feed','Play']) {
  for (const homeOnly of [false,true]) {
    test('browsing Home while waiting for '+wait+' retains the first choice, homeOnly='+homeOnly,async ctx=>{
      const view=screen(ctx)
      let respond!:()=>void
      view.bridge.check=()=>new Promise(done=>{
        view.calls.push('check')
        respond=()=>done({...available,homeOnly})
        if (wait==='feed') respond()
      })
      view.bridge.startHome=async()=>{view.calls.push('home');return {...available,state:'downloading',homeOnly:true}}
      view.bridge.leaveHome=()=>view.calls.push('leave')
      await view.draw(true,wait==='Play')
      assert.equal(view.get('-prompt'),undefined)
      await act(async()=>{view.get('-background')!.onTouchStart!();view.get('-background')!.onTouchStart!()})
      if (wait==='Play') await act(async()=>respond())
      else await view.draw()
      await act(async()=>view.get('-confirm')?.onPress?.())
      assert.deepEqual(view.calls,['check','home'])
    })
  }
}

test('interaction after confirming still cancels a late Home launch',async ctx=>{
  const view=screen(ctx)
  let respond!:(result:updates.PlayStatus)=>void
  view.bridge.startHome=()=>new Promise(done=>{view.calls.push('pending');respond=done})
  view.bridge.leaveHome=()=>view.calls.push('leave')
  await view.draw()
  await act(async()=>view.get('-confirm')!.onPress!())
  await act(async()=>view.get('-background')!.onTouchStart!())
  assert.deepEqual(view.calls,['check','pending','leave'])
  await act(async()=>respond({...available,state:'cancelled'}))
  assert.equal(view.get('-prompt'),undefined)
})

test('unmounting the account before the offer never restores a clean launch',async ctx=>{
  const view=screen(ctx)
  view.bridge.startHome=async()=>assert.fail('must remain flexible')
  view.bridge.leaveHome=()=>view.calls.push('leave')
  await view.draw(true,false)
  await view.hide()
  await view.draw()
  await act(async()=>view.get('-confirm')!.onPress!())
  assert.deepEqual(view.calls,['check','leave','start'])
})
