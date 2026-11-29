import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8');
test('application list never shows persistent service-add actions',()=>{
 assert.doesNotMatch(read('src/ui/v2/MyApplicationsPresentation.tsx'),/props\.onService|Usluga u radnom profilu/);
 assert.doesNotMatch(read('src/app/(app)/moje-prijave.tsx'),/onService=|\/profil\/usluga-iz-prijave/);
});

test('receipt is the only live entry and the optional offer disappears',()=>{
 const route=read('src/app/(app)/prilike/[id]/prijava.tsx'),offer=read('src/ui/workerProfile/ApplicationServiceOffer.tsx');
 assert.match(route,/afterConfirmation=\{data.receipt && pending\?\.result\?\.ok/);
 assert.match(route,/receiptOnly/);
 assert.match(offer,/receiptOnly && \(dismissed \|\| confirmed/);
 assert.match(offer,/label="Ne sada"/);
 assert.match(offer,/Dodajte uslugu u radni profil/);
});
test('application addition is signed from owned exact current declaration, not a new classification',()=>{
 const sql=read('scripts/sql/worker_provider_capacity_interview_candidate.sql');
 assert.match(sql,/snap.response_version=app.current_version/);
 assert.match(sql,/d.revision=snap.provider_capacity_revision/);
 assert.match(sql,/doc:=private.worker_provider_capacity_review_v1\(aid,cid,doc\)/);
 assert.match(sql,/IF NOT p_prepare THEN RETURN result\|\|jsonb_build_object\('state','NONE'\)/);
});

test('receipt offer is invalidated on blur and explicit dismissal', () => {
 const route=read('src/app/(app)/prilike/[id]/prijava.tsx');
 const offer=read('src/ui/workerProfile/ApplicationServiceOffer.tsx');
 assert.match(route,/session\.offerReceiptId = null; if \(session\.pending\) session\.pending\.offerEligible = false/);
 assert.match(route,/session\.offerReceiptId === data\.receipt\.prijavaId/);
 assert.match(offer,/receiptOnly && owner\.dismissed/);
 assert.match(offer,/owner\.dismissed = true/);
});
