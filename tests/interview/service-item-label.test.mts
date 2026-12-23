import assert from 'node:assert/strict'
import test from 'node:test'
import { catalogRef, indexCatalog, validateServicePlans } from '../../supabase/functions/_shared/interview/catalog.ts'
import { serviceFromModel } from '../../supabase/functions/_shared/interview/services.ts'
import { validLabel } from '../../supabase/functions/_shared/interview/text.ts'
import { base } from './dialogue.mts'
import { seedCatalog } from './seed.mts'

test('catalogue labels admit a device or protocol name but only in plain text',()=>{
  const index=indexCatalog(seedCatalog)
  const parent=index.rows.find(node=>node.label==='Servis mobilnih telefona')!
  for(const label of ['Prebacivanje podataka na telefon','Podešavanje aplikacije za telefon',
    'Postavljanje zaštitnog stakla na telefon','Пренос слика на телефон','Obuka za pametne telefone']) {
    assert.equal(validLabel(label),true)
    const plan=serviceFromModel(index,base,{ref:catalogRef(parent),path:[{label}],modes:['ON_SITE']})
    validateServicePlans(index,[plan])
    assert.equal(plan.label,label)
  }
  for(const label of ['Obuka za HTTP protokol','Implementacija HTTPS protokola','Kurs izrade www stranica',
    'Servis putem WhatsApp','Dostava iz drogerije','Обука за рад на телефону','Snimanje 360 stepeni',
    'Kontrola po ISO 9001','3D štampa','Kontakt sa klijentima','Administracija poslovne pošte','A'.repeat(84)]) {
    assert.equal(validLabel(label),true,label)
  }
  for(const label of ['Telefon 00 00 00 00','Telefon 00000000','Telefon demo@example.invalid','//demo',
    'https://primer.invalid','Dve  reči','Zero\u200b\u200dwidth','Primer\tteksta','Primer\nteksta',
    '12345','ŠĐ','A'.repeat(85),'Pranje 12-34/56',' Slovo','Naziv ','-Naziv','Naziv-']) {
    assert.equal(validLabel(label),false)
  }
})
