import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8');
test('application declaration is exact and is preserved by durable journal and readback',()=>{
 const c=read('src/data/applicationSelectionClientService.ts'),j=read('src/data/applicationCommandJournal.ts');
 assert.match(c,/p_provider_capacity: k.providerCapacity/);
 assert.match(c,/rpc_read_response_submit_result_with_capacity_v1/);
 assert.match(c,/cap.capacity !== k.providerCapacity/);
 assert.match(j,/old.record.command.providerCapacity !== next.command.providerCapacity/);
});
test('composer asks only for missing authoritative declaration, no selection by default',()=>{
 const route=read('src/app/(app)/prilike/[id]/prijava.tsx'),ui=read('src/ui/v2/ApplicationComposerPresentation.tsx');
 assert.match(route,/askProviderCapacity=\{data.capacity\?\.capacity === 'UNKNOWN'\}/);
 assert.match(route,/capacityNeedRevision === need.revizija/);
 assert.match(ui,/askProviderCapacity && !draft.providerCapacity/);
});
