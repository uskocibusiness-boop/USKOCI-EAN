'use strict';
// O-34 (owner, 06.12.2026): an application total for several places also says what one place gets; nothing is converted or stored.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {createHarness}=require('./ux-component-harness.cjs');
const read=f=>fs.readFileSync(path.join(__dirname,'..',f),'utf8');

test('the share says "po osobi", "oko" when it does not divide, and nothing for one person',()=>{
 const {udeoPoOsobi}=createHarness({}).load('src/lib/novac.ts');
 assert.equal(udeoPoOsobi(4000,2),'2.000 RSD po osobi');
 assert.equal(udeoPoOsobi(5000,3),'oko 1.667 RSD po osobi');
 assert.equal(udeoPoOsobi(5000,1),null);
 assert.equal(udeoPoOsobi(0,2),null);
 assert.equal(udeoPoOsobi(null,2),null);
 assert.equal(udeoPoOsobi(12.5,2),null);
});

test('the task owner and the applicant both see the total and the share',()=>{
 assert.match(read('src/ui/v2/ApplicationSelectionPresentation.tsx'),/Ukupno za \$\{osobuAkuz\(candidate\.pokrivaMesta\)\}\$\{udeoPoOsobi\(candidate\.cena\?\.iznos, candidate\.pokrivaMesta\)/);
 assert.match(read('src/ui/v2/MyApplicationsPresentation.tsx'),/ukupno · \$\{udeoPoOsobi\(Number\(draft\.price\.trim\(\)\), people\)\}/);
});

test('the applicant review of a new application says the share under the total',()=>{
 const s=read('src/ui/v2/ApplicationComposerPresentation.tsx');
 assert.match(s,/Za sve ljude iz Vaše prijave\$\{share \? ` · \$\{share\}` : ''\}/);
 assert.match(s,/share=\{priceBasis === 'TOTAL' \? udeoPoOsobi\(price, count\) : null\}/);
});
