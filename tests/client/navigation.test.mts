import test from 'node:test'
import assert from 'node:assert/strict'
import { navLayout, tabLabelSize } from '../../src/ui/nav-layout.ts'

const routes=['index','zadaci','dogovori','poruke'] as const
// Measured Uskoci Sans Bold glyph advances before the tighter label tracking.
const advances=[
  [4.278,3.698,4.819,3.656], // Početna, Zadaci, Dogovori, Poruke
  [5.032,4.071,5.403,3.968], // Почетна, Задаци, Договори, Поруке
]

test('all four Serbian labels stay within their touch areas and preserve an accessible target',()=>{
  for (const width of [280,300,320,330,350,360,375,390,412,600,844]) {
    for (const scale of [.85,1,1.15,1.3,1.35,1.5,2]) for (const cyrillic of [false,true]) {
      const {cells,maxScale,margin}=navLayout(width,scale,cyrillic)
      const point=tabLabelSize*Math.min(scale,maxScale)
      const used=Object.values(cells).reduce((a,b)=>a+b,0)+2*margin+4
      assert.ok(Math.abs(used-width)<.001)
      for (const [i,name] of routes.entries()) {
        assert.ok(cells[name]>=48)
        assert.ok(cells[name]>=point*advances[Number(cyrillic)][i]+4.8,
          name+' width '+width+' scale '+scale+' cyrillic '+cyrillic)
      }
    }
  }
})

test('equal columns remain stable at default size and yield space only for large text',()=>{
  for (const cyrillic of [false,true]) {
    const regular=navLayout(320,1,cyrillic)
    assert.equal(new Set(Object.values(regular.cells)).size,1)
    const larger=navLayout(320,1.35,cyrillic)
    assert.ok(larger.cells.dogovori>larger.cells.poruke)
    assert.ok(larger.maxScale>=(cyrillic?1.17:1.32))
    assert.ok(navLayout(375,1.35,cyrillic).maxScale>=1.35)
    assert.equal(navLayout(412,2,cyrillic).maxScale,1.5)
  }
})
