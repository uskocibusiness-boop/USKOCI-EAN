import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as theme from '../../src/ui/theme.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const empty=()=>null
type Initial={opacity?:number;transform?:{scale:number}[]}
type Props={
  children?:React.ReactNode; style?:unknown; onPress?():void; entering?:{initial:Initial;ms:number}
  accessibilityRole?:string; accessibilityState?:{checked?:boolean}; accessibilityLiveRegion?:string
  accessible?:boolean; importantForAccessibility?:string; accessibilityElementsHidden?:boolean
}
const animation={withInitialValues:(initial:Initial)=>({
  initial,ms:0,duration(ms:number){this.ms=ms;return this},easing(){return this},
})}

test('shared controls show feedback in the same render and keep one decorative slot per row',async t=>{
  // Nothing advances the clock. An animation may enhance an existing cue,
  // but a delayed mount would leave the checkbox or message missing.
  t.mock.timers.enable({apis:['setTimeout','setInterval']})
  const doc={nodeType:9,addEventListener:empty,removeEventListener:empty,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:empty,removeEventListener:empty})
  const nodes=new Set<Props>()
  function Host(p:Props) {
    React.useLayoutEffect(()=>{nodes.add(p);return ()=>{nodes.delete(p)}})
    return h(React.Fragment,null,...React.Children.toArray(p.children).filter(React.isValidElement))
  }
  const Mark=()=>null,Art=()=>null,Line=()=>null
  const Custom=()=>h(Host,{accessible:true},'Ukras')
  let reduced=false
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),'./theme':theme,'./art':{Art},
    'react-native':{View:Host,Text:Host,Pressable:Host,StyleSheet:{create:(s:object)=>s},
      useWindowDimensions:()=>({width:320,fontScale:1.75})},
    'react-native-reanimated':{__esModule:true,default:{View:Host,createAnimatedComponent:(v:unknown)=>v},
      ZoomIn:animation,FadeIn:animation,Easing:{out:empty},useReducedMotion:()=>reduced,
      useAnimatedStyle:(fn:()=>unknown)=>fn(),useSharedValue:(value:number)=>({get:()=>value,set:empty})},
    '@/ui/icons':{CheckIcon:Mark,CaretRightIcon:empty},
  }
  const api={} as typeof import('../../src/ui/controls.tsx')
  const code=ts.transpileModule(readFileSync(new URL('../../src/ui/controls.tsx',import.meta.url),'utf8'),{
    fileName:'controls.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  new Function('exports','require',code)(api,(name:string)=>mocks[name]??{})
  const {Check,Notice,Row,T}=api
  const contains=(p:Props,type:unknown)=>React.isValidElement(p.children)&&p.children.type===type
  function Form(){
    const [checked,set]=React.useState(false)
    return h(React.Fragment,null,h(Check,{checked,onChange:set,label:'Izbor'}),
      h(Notice,{text:checked?'Potvrđeno':undefined}))
  }
  try {
    for (reduced of [false,true]) await t.test(reduced?'reduced motion':'ordinary motion',async()=>{
      const box=()=>[...nodes].find(p=>p.accessibilityRole==='checkbox')!
      const cue=()=>[...nodes].find(p=>contains(p,Mark))
      const message=()=>[...nodes].find(p=>p.accessibilityLiveRegion==='polite')
      await act(async()=>root.render(h(Form,{key:String(reduced)})))
      assert.ok(!cue()&&!message())
      await act(async()=>box().onPress!())
      assert.equal(box().accessibilityState?.checked,true)
      assert.equal(message()?.children,'Potvrđeno')
      const check=cue(),notice=[...nodes].find(p=>contains(p,T))
      assert.ok(check&&notice)
      if(reduced) assert.ok(!check.entering&&!notice.entering)
      else {
        assert.ok((check.entering?.initial.transform?.[0]?.scale??0)>0)
        assert.ok((notice.entering?.initial.opacity??0)>0)
        for(const p of [check,notice]) assert.ok(p.entering!.ms>0 && p.entering!.ms<=200)
      }
      await act(async()=>box().onPress!())
      assert.equal(box().accessibilityState?.checked,false)
      assert.ok(!cue()&&!message())
    })
    await t.test('standalone controls reserve space for touches instead of extending into adjacent controls',async()=>{
      await act(async()=>root.render(h(React.Fragment,null,
        h(api.IconButton,{label:'Nazad',onPress:empty,icon:Mark}),
        h(api.Chip,{label:'Svi',onPress:empty}),
        h(api.LinkButton,{label:'Da',onPress:empty}),
        h(Check,{label:'Izbor',checked:false,onChange:empty}))))
      const controls=[...nodes].filter(p=>p.onPress)
      assert.equal(controls.length,4)
      for(const p of controls) {
        const style=Object.assign({},...[p.style].flat(Infinity))
        assert.ok((style.height??style.minHeight)>=48)
        if (p.accessibilityRole!=='checkbox') assert.ok((style.width??style.minWidth)>=48)
        assert.ok(!('hitSlop' in p))
      }
    })
    await t.test('art, line and custom icons are centered, non-shrinking and hidden from announcements',async()=>{
      await act(async()=>root.render(h(React.Fragment,null,
        h(Row,{label:'Podrška',art:'support',onPress:empty}),
        h(Row,{label:'Poruka',icon:Line,onPress:empty}),
        h(Row,{label:'Fotografija',art:'camera',icon:Line,leading:h(Custom),onPress:empty}))))
      const slots=[...nodes].filter(p=>p.importantForAccessibility==='no-hide-descendants')
      assert.equal(slots.length,3)
      for (const icon of [Art,Line,Custom]) {
        const slot=slots.find(p=>contains(p,icon))
        assert.ok(slot && slot.accessible===false && slot.accessibilityElementsHidden)
        const style=Object.assign({},...[slot.style].flat())
        assert.deepEqual([style.width,style.minHeight,style.flexShrink,style.alignItems,style.justifyContent],
          [32,32,0,'center','center'])
      }
      assert.equal([...nodes].filter(p=>p.children==='Fotografija').length,1)
    })
  } finally {
    await act(async()=>root.unmount())
    for(const key of ['window','document','IS_REACT_ACT_ENVIRONMENT']) Reflect.deleteProperty(globalThis,key)
  }
})
