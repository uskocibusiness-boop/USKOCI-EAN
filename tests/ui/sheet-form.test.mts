import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
type Props={children?:React.ReactNode;ref?:React.Ref<unknown>;style?:unknown;label?:string;onScrollBeginDrag?():void
  onLayout?(event:{nativeEvent:{layout:{height:number}}}):void
  onScroll?(event:{nativeEvent:{contentOffset:{y:number}}}):void}

test('a sheet keeps the same form and focused field when the keyboard or rotation leaves little room',async()=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const inside=React.createContext(false)
  const views=new Set<Props>()
  const headings=new Set<Props>(),buttons=new Set<Props>()
  const moves:number[]=[]
  const measured:Array<(x:number,y:number,w:number,h:number)=>void>=[]
  const content={}
  const field={measureLayout:(ref:unknown,done:typeof measured[number])=>{assert.equal(ref,content);measured.push(done)}}
  const handle={getInnerViewRef:()=>content,scrollTo:({y}:{y:number})=>moves.push(y)}
  let focus:typeof field|null=field,scroll:Props,viewport={width:320,height:568,fontScale:1}
  let left=0,mounts=0,value='',input:(s:string)=>void,titleInside=false,actionInside=false
  function Form(){
    const [text,type]=React.useState('')
    React.useLayoutEffect(()=>{mounts++},[])
    input=type
    value=text
    assert.ok(React.useContext(inside))
    return null
  }
  function capture(set:Set<Props>,p:Props){
    React.useLayoutEffect(()=>{set.add(p);return()=>{set.delete(p)}})
  }
  function View(p:Props){capture(views,p);return p.children}
  function Scroll(p:Props){
    scroll=p
    React.useImperativeHandle(p.ref,()=>handle)
    return h(inside.Provider,{value:true},p.children)
  }
  function Title(p:Props){capture(headings,p);titleInside=React.useContext(inside);return null}
  function Action(p:Props){capture(buttons,p);actionInside=React.useContext(inside);return null}
  const modules:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View,KeyboardAvoidingView:View,ScrollView:Scroll,Pressable:noop,Modal:View,
      Keyboard:{dismiss:noop},TextInput:{State:{currentlyFocusedInput:()=>focus}},
      StyleSheet:{create:(s:unknown)=>s},useWindowDimensions:()=>viewport},
    'react-native-gesture-handler':{GestureDetector:View,GestureHandlerRootView:View,usePanGesture:noop},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({top:24,bottom:16,left,right:0})},
    'react-native-reanimated':{__esModule:true,default:{View},useReducedMotion:()=>true,useAnimatedStyle:noop,
      useSharedValue:()=>({set:noop})},'@/i18n':{useT:()=>String},'./theme':{color:{}},
    './controls':{T:Title,IconButton:noop},
  }
  const page={} as typeof import('../../src/ui/page.tsx')
  const code=ts.transpileModule(readFileSync(new URL('../../src/ui/page.tsx',import.meta.url),'utf8'),{
    fileName:'page.tsx',compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022},
  }).outputText
  new Function('exports','require',code)(page,(key:string)=>modules[key]??{})
  const render=(keyboard=true,scrollFooterOnShortScreen=false)=>act(async()=>root.render(h(page.Sheet,{title:'Prijava',visible:true,onClose:noop,
    keyboard,scrollFooterOnShortScreen,children:h(Form),footer:h(Action)})))
  const report=(p:Props,height:number)=>p.onLayout!({nativeEvent:{layout:{height}}})
  function layout(room:number,bar:number,footer:number){
    return act(async()=>{
      for(const p of views)if(p.onLayout){
        const style=Object.assign({},...[p.style].flat())
        if(style.justifyContent==='flex-end')report(p,room)
        else if(style.paddingTop===9)report(p,footer)
        else if(style.flexDirection==='row')report(p,bar)
      }
    })
  }
  function verify(title:boolean,action:boolean){
    assert.deepEqual([titleInside,actionInside],[title,action])
    assert.deepEqual([headings.size,buttons.size,mounts,value],[1,1,1,'Moja ponuda'])
  }
  try{
    await render()
    await act(async()=>input('Moja ponuda'))
    await layout(532,62,133)
    verify(false,false)
    await layout(259,62,133)
    verify(false,true)
    report(scroll!,154)
    measured.shift()!(0,360,200,72)
    assert.deepEqual(moves,[284])
    scroll!.onScroll!({nativeEvent:{contentOffset:{y:284}}})
    report(scroll!,154)
    measured.shift()!(0,360,200,72)
    assert.deepEqual(moves,[284],'an already visible input stays still')
    viewport={width:568,height:320,fontScale:1.6}
    await render()
    await layout(135,68,73)
    verify(true,true)
    report(scroll!,92)
    report(scroll!,96)
    measured.shift()!(0,100,200,72)
    assert.deepEqual(moves,[284],'ignore measurements from the previous orientation')
    measured.shift()!(0,410,200,72)
    assert.deepEqual(moves,[284,392])
    report(scroll!,92)
    scroll!.onScrollBeginDrag!()
    measured.shift()!(0,620,200,72)
    assert.deepEqual(moves,[284,392],'an earlier measurement cannot interrupt manual scrolling')
    report(scroll!,92)
    focus=null
    measured.shift()!(0,620,200,72)
    assert.deepEqual(moves,[284,392],'do not jump to a field after blur')
    viewport={width:320,height:568,fontScale:1.6}
    await render()
    await layout(504,58,129)
    verify(false,false)
    // At 320 dp with large text, Gboard can occupy the entire previous
    // viewport before onLayout moves both bars. Android drops focus at zero.
    const minViewport=()=>Object.assign({},...[scroll!.style].flat()).minHeight
    assert.ok(minViewport()>0)
    await layout(220,58,129)
    assert.ok(minViewport()>0)
    verify(true,true)
    await layout(504,58,129)
    verify(false,false)
    // A tall declaration should not leave just 151 dp to enter a bid.
    await layout(504,62,248)
    verify(false,true)
    viewport={width:320,height:568,fontScale:2}
    await render()
    await layout(259,103,225)
    verify(true,true)
    await layout(532,103,225)
    verify(false,true)
    await layout(532,103,88)
    verify(false,false)
    await render(true,true)
    verify(false,true)
    viewport={width:390,height:844,fontScale:1}
    await render(true,true)
    await layout(790,62,144)
    verify(false,false)
    viewport={width:320,height:568,fontScale:2}
    await render(false)
    assert.equal(scroll!.onLayout,undefined)
    assert.equal(scroll!.onScroll,undefined)
    assert.equal(minViewport(),0)
    assert.equal(titleInside || actionInside,false)
    // A read-only panel has no keyboard listeners. Keep the same body on resize.
    const initial=mounts
    await act(async()=>input('Sačuvano'))
    function passive(title:boolean,action:boolean){
      assert.deepEqual([titleInside,actionInside],[title,action])
      assert.deepEqual([headings.size,buttons.size,mounts,value],[1,1,initial,'Sačuvano'])
      assert.equal(scroll!.onLayout,undefined)
      assert.equal(scroll!.onScroll,undefined)
      assert.equal(scroll!.onScrollBeginDrag,undefined)
    }
    await layout(532,103,88)
    passive(false,false)
    viewport={width:640,height:320,fontScale:1}
    await render(false)
    await layout(284,62,67) // Exactly 112 dp remain for the body.
    passive(false,false)
    await layout(284,62,88)
    passive(false,true)
    viewport={width:640,height:240,fontScale:1}
    await render(false)
    await layout(204,62,62)
    passive(true,true)
    viewport={width:390,height:844,fontScale:1}
    await render(false)
    passive(false,false)
    left=40
    viewport={width:460,height:568,fontScale:2}
    await render(false)
    await layout(532,103,225)
    passive(false,true)
    const heading=[...headings][0]!
    assert.equal(Object.assign({},...[heading.style].flat()).fontSize,18)
    await layout(532,278,88)
    passive(true,true)
    left=0
    viewport={width:320,height:568,fontScale:2}
    await render(false)
    await layout(532,103,88)
    passive(false,false)
    const screen=(adaptive:boolean)=>act(async()=>root.render(h(page.Screen,{
      scrollFooterOnShortScreen:adaptive,children:h(Form),footer:h(Action),
    })))
    await screen(true)
    assert.equal(actionInside,true,'compact offer shows actions after the conditions')
    await screen(false)
    assert.equal(actionInside,false,'other footers stay outside the scroll area')
    viewport={width:390,height:844,fontScale:1}
    await screen(true)
    assert.equal(actionInside,false,'the same decision stays docked in a tall viewport')
    assert.equal(buttons.size,1)
  }finally{await act(async()=>root.unmount())}
})
