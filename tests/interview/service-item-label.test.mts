import assert from 'node:assert/strict'
import test from 'node:test'
import { catalogRef, indexCatalog, validateServicePlans } from '../../supabase/functions/_shared/interview/catalog.ts'
import { serviceFromModel } from '../../supabase/functions/_shared/interview/services.ts'
import { validLabel } from '../../supabase/functions/_shared/interview/text.ts'
import { base } from './dialogue.mts'
import { seedCatalog } from './seed.mts'

test('a device can be a service subject but contact information stays private',()=>{
  const index=indexCatalog(seedCatalog)
  const parent=index.rows.find(node=>node.label==='Servis mobilnih telefona')!
  for(const label of ['Prebacivanje podataka na telefon','Podešavanje aplikacije za telefon',
    'Postavljanje zaštitnog stakla na telefon','Пренос слика на телефон','Obuka za pametne telefone']) {
    assert.equal(validLabel(label),true)
    const plan=serviceFromModel(index,base,{ref:catalogRef(parent),path:[{label}],modes:['ON_SITE']})
    validateServicePlans(index,[plan])
    assert.equal(plan.label,label)
  }
  for(const label of ['Telefon 00 00 00 00','Телефон нула шест нула два три четири пет шест',
    'Dajte mi telefon','Broj telefona','Moj broj telefona','Telefon 00000000',
    'Kontakt putem telefona','Telefon demo@example.invalid','Servis putem WhatsApp']) {
    assert.equal(validLabel(label),false)
  }
})
