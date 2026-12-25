import test from 'node:test'
import assert from 'node:assert/strict'
import * as geometry from '../../src/ui/home-layout.ts'
import { type as typography } from '../../src/ui/theme.ts'

const { cardTitleLayout, homeLayout, stackCardSlots }=geometry

test('aligned home titles reserve both real font lines without adding space to single cards',()=>{
  const line=typography.card.lineHeight
  assert.ok(line)
  for(const scale of [1,1.15,1.2,1.25]){
    const title=cardTitleLayout(scale,2,true)
    assert.equal(title.numberOfLines,2)
    assert.equal(title.style?.minHeight,Math.ceil(2*line*scale))
    assert.equal(cardTitleLayout(scale,2,false).style,undefined)
    assert.equal(cardTitleLayout(scale,3).numberOfLines,3)
  }
})

test('large text can grow past two lines and separates the slot count on narrow cards',()=>{
  for(const scale of [1.3,1.65,2]){
    assert.equal(cardTitleLayout(scale,2,true).numberOfLines,undefined)
    assert.equal(cardTitleLayout(scale,3).numberOfLines,undefined)
    assert.equal(cardTitleLayout(scale,2,true).style,undefined)
    assert.equal(stackCardSlots(320,scale),true)
  }
  assert.equal(stackCardSlots(320,1),false)
  assert.equal(stackCardSlots(420,1.3),false)
  assert.equal(stackCardSlots(720,2),false)
})

test('single and multiple home cards align, wide screens fit two, readable scale gives text more room',()=>{
  for(const width of [320,359,360,375,390,411,428,480,650,660,720,1024]){
    const single=homeLayout(width,1,1)
    const rail=homeLayout(width,1,3)
    const large=homeLayout(width,1.5,3)
    assert.equal(single.size+2*single.margin,Math.min(width,720))
    assert.equal(rail.interval,rail.size+rail.gap)
    assert.ok(rail.size<single.size && rail.size>=260)
    assert.ok(large.size>=rail.size)
    if(width>=660) assert.equal(rail.interval+rail.size,single.size)
    else assert.ok(rail.interval+rail.margin<width)
  }
})

test('the same available width sets the visible count, card edges and reachable last snap',()=>{
  for(const w of [320,360,600,659,660,672,720,800,840,1060]){
    for(const scale of [1,1.25,1.26,2]){
      for(const n of [1,2,5]){
        const layout=homeLayout(w,scale,n)
        const {width,margin,size,gap,interval,shown,maxOffset}=layout
        assert.equal(shown,w>=660 && scale<=1.25 ? 2 : 1)
        assert.equal(maxOffset,Math.max(0,2*margin+n*size+(n-1)*gap-width))
        assert.equal(Math.round(maxOffset/interval),Math.max(n-shown,0))
        assert.ok(size*Math.min(shown,n)+gap*(Math.min(shown,n)-1)<=width-2*margin)
      }
    }
  }
})

test('a rail follows its first id, retains the last card on unfolding and resets after an empty list',()=>{
  const list=(ids:string)=>ids.split('').map(id=>({id}))
  const at=(ids:string,w:number,previous:{index:number;id?:string})=>
    geometry.homePosition(list(ids),homeLayout(w,1,ids.length),previous)
  const second=at('abcd',600,{index:1})
  assert.deepEqual(second,{id:'b',index:1,first:1,x:527})
  const shifted=at('eabcd',840,second)
  assert.deepEqual(shifted,{id:'b',index:2,first:2,x:695})
  const last=at('ab',840,shifted)
  assert.deepEqual(last,{id:'b',index:1,first:0,x:0})
  assert.deepEqual(at('ab',600,last),{id:'b',index:1,first:1,x:479})
  const removed=at('eacd',840,shifted)
  assert.deepEqual(removed,{id:'c',index:2,first:2,x:695})
  const empty=at('',600,removed)
  assert.deepEqual(empty,{id:undefined,index:0,first:0,x:0})
  assert.equal(at('abc',600,empty).id,'a')
})
