import test from 'node:test'
import assert from 'node:assert/strict'
import { homeLayout } from '../../src/ui/home-layout.ts'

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
