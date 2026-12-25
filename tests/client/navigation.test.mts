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
  for (const width of [240,241,252,264,265,272,279,280,300,320,330,350,360,375,390,412,600,844]) {
    for (const scale of [.85,1,1.15,1.3,1.35,1.5,2]) for (const cyrillic of [false,true]) {
      const {cells,maxScale,margin,labelSize,compact}=navLayout(width,scale,cyrillic?'sr-Cyrl':'sr-Latn')
      assert.equal(labelSize,width<265 && cyrillic ? 12 : tabLabelSize)
      assert.equal(compact,width<265)
      const point=labelSize*Math.min(scale,maxScale)
      const used=Object.values(cells).reduce((a,b)=>a+b,0)+2*margin+4
      assert.ok(Math.abs(used-width)<.001)
      for (const [i,name] of routes.entries()) {
        assert.ok(cells[name]>=48)
        assert.ok(cells[name]>=point*advances[Number(cyrillic)][i]+(width<280?1.9:4.8),
          name+' width '+width+' scale '+scale+' cyrillic '+cyrillic)
      }
    }
  }
})

test('equal columns remain stable at default size and yield space only for large text',()=>{
  for (const cyrillic of [false,true]) {
    const regular=navLayout(320,1,cyrillic?'sr-Cyrl':'sr-Latn')
    assert.equal(new Set(Object.values(regular.cells)).size,1)
    const larger=navLayout(320,1.35,cyrillic?'sr-Cyrl':'sr-Latn')
    assert.ok(larger.cells.dogovori>larger.cells.poruke)
    assert.ok(larger.maxScale>=(cyrillic?1.17:1.32))
    assert.ok(navLayout(375,1.35,cyrillic?'sr-Cyrl':'sr-Latn').maxScale>=1.35)
    assert.equal(navLayout(412,2,cyrillic?'sr-Cyrl':'sr-Latn').maxScale,1.5)
  }
})

test('localized tab labels keep the shortest target tappable and the longest label readable',()=>{
  const translated={
    bs:advances[0]!,hr:advances[0]!,
    sl:[3.621,3.776,4.819,5.105],mk:[5.032,3.968,5.403,4.156],
    sq:[2.456,3.906,6.954,5.066],en:[3.105,2.991,6.291,5.203],
  }
  for(const language of Object.keys(translated) as (keyof typeof translated)[]) {
    for (const width of [240,252,264,265,279,280,320,375,412,600]) for(const scale of [.85,1,1.3,1.5,2]) {
      const {cells,maxScale,labelSize,margin}=navLayout(width,scale,language)
      const point=labelSize*Math.min(scale,maxScale)
      const used=Object.values(cells).reduce((a,b)=>a+b,0)+2*margin+4
      assert.ok(Math.abs(used-width)<.001)
      assert.ok(labelSize>=(width>=320?13:11))
      for (const [i,name] of routes.entries()) {
        assert.ok(cells[name]>=48)
        assert.ok(cells[name]>=point*translated[language][i]+(width<280?1.9:4.8),
          language+' '+name+' width '+width+' scale '+scale)
      }
    }
  }
})
