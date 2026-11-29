import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8');
test('application list never shows persistent service-add actions',()=>{
 assert.doesNotMatch(read('src/ui/v2/MyApplicationsPresentation.tsx'),/props\.onService|Usluga u radnom profilu/);
 assert.doesNotMatch(read('src/app/(app)/moje-prijave.tsx'),/onService=|\/profil\/usluga-iz-prijave/);
});
