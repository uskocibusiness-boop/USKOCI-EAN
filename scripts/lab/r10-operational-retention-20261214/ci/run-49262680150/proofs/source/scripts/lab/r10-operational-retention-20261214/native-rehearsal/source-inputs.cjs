'use strict';
// Source admission only. No database connection or runtime qualification.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const ROOT=path.resolve(__dirname,'../../../..');
const PACKAGE='scripts/lab/r10-operational-retention-20261214';
const REVIEW_GIT='93ea72935e0c07c070b8ee5f29ecb0bf3cc77592';
const QUALIFIED_SOURCE='deb8939ea8dd3b775572206c6c7ed0efa90854b5';
const SQL_SHA='ddf05633035f399a9b616fc4c8709ad288c7603a93e329c70e0f788a0eee7195';
const PROVENANCE_SHA='7d65d789b9d1d2fbec9d75bb4b54274734a0801d591ba1858e2944cb35ebf229';
const sha=raw=>crypto.createHash('sha256').update(raw).digest('hex');
const gitBlob=raw=>crypto.createHash('sha1').update('blob '+Buffer.byteLength(raw)+'\0').update(raw).digest('hex');
function sourceInputs(){
 const packageHashes={};
 function read(relative,expectedGit=null){
  assert.ok(typeof relative==='string'&&!path.isAbsolute(relative)&&!relative.split('/').includes('..'),'repository-owned source');
  const raw=fs.readFileSync(path.join(ROOT,relative));
  if(expectedGit!==null)assert.equal(gitBlob(raw),expectedGit,'reviewed source '+relative);
  packageHashes[relative]=sha(raw);return raw;
 }
 function reviewFile(packagePath,git){
  const raw=read(packagePath+'/review-input.json',git);
  const review=JSON.parse(raw);
  assert.equal(review.packagePath,packagePath);
  return {packagePath,review,reviewSha256:sha(raw),reviewGitBlob:git};
 }
 const operational=reviewFile(PACKAGE,REVIEW_GIT);
 const core=reviewFile(operational.review.preimage.packagePath,operational.review.preimage.reviewInputGitBlob);
 const upload=reviewFile(core.review.preimage.packagePath,core.review.preimage.reviewInputGitBlob);
 const packages=[upload,core,operational];
 assert.deepEqual(packages.map(p=>p.review.postimage.applicationRoutines),[827,844,850]);
 assert.deepEqual(packages.map(p=>p.review.executionOrder.length),[6,7,5]);
 assert.deepEqual(packages.map(p=>p.review.postimage.sourceDigestRequiredSignatures),[277,305,312]);
 assert.equal(core.review.sqlGitBlobs['integrations.sql'],'cdc62a2a73cbc61608339a35d6aa01cc8901165d');
 read(core.packagePath+'/fixture.cjs',operational.review.preimage.fixtureGitBlob);
 read(upload.packagePath+'/fixture.cjs',core.review.preimage.fixtureGitBlob);
 read(operational.review.authority.policyInputPath,operational.review.authority.policyInputGitBlob);
 read(operational.review.authority.sourceMapPath,operational.review.authority.sourceMapGitBlob);
 const sources={},ORDER=[];
 for(const item of packages){
  assert.deepEqual(Object.keys(item.review.sqlGitBlobs).sort(),[...item.review.executionOrder].sort());
  for(const name of item.review.executionOrder){
   assert.match(name,/^[a-z][a-z-]*\.sql$/);
   const relative=item.packagePath+'/'+name,raw=read(relative,item.review.sqlGitBlobs[name]);
   assert.equal(sources[relative],undefined,'source appears once');
   sources[relative]={sql:raw.toString('utf8'),sha256:sha(raw),gitBlob:gitBlob(raw)};ORDER.push(relative);
  }
 }
 assert.equal(ORDER.length,18);
 const ancestor=upload.review.preimage;
 assert.equal(ancestor.applicationRoutines,812);
 const native=ancestor.nativeQualification;
 assert.equal(native.sourceSha,QUALIFIED_SOURCE);assert.equal(native.runId,49232904780);
 assert.equal(native.status,'ISOLATED_AGREEMENT_CONTENT_CANDIDATE_SQL_HTTP_AUTH_PASS');
 assert.equal(native.applicationSql.sha256,SQL_SHA);
 assert.equal(native.applicationProvenance.sha256,PROVENANCE_SHA);
 const sqlRaw=read(native.applicationSql.path,native.applicationSql.gitBlob);
 const provenanceRaw=read(native.applicationProvenance.path,native.applicationProvenance.gitBlob);
 const qualificationRaw=read(native.qualificationProof.path,native.qualificationProof.gitBlob);
 assert.equal(sha(sqlRaw),SQL_SHA);assert.equal(sha(provenanceRaw),PROVENANCE_SHA);
 const provenance=JSON.parse(provenanceRaw),qualification=JSON.parse(qualificationRaw);
 assert.equal(provenance.sql_sha256,SQL_SHA);assert.equal(provenance.sections.function_inventory.row_count,812);
 assert.equal(provenance.sections.application_relations.row_count,170);
 assert.equal(provenance.qualification_scope,'ISOLATED_NATIVE_REHEARSAL');
 assert.equal(qualification.sourceSha,QUALIFIED_SOURCE);
 assert.equal(qualification.status,native.status);assert.equal(qualification.sourceSqlSha256,SQL_SHA);
 assert.equal(qualification.candidateCaptureSha256,provenance.input_capture_sha256);
 assert.deepEqual(operational.review.preimage.sqlGitBlobs,core.review.sqlGitBlobs);
 assert.deepEqual(core.review.preimage.sqlGitBlobs,upload.review.sqlGitBlobs);
 const frozenORDER=['schema.sql','cancellation-clock.sql','new-functions.sql','integrations.sql','export.sql','grants.sql'].map(n=>ancestor.packagePath+'/'+n);
 read(ancestor.packagePath+'/review-input.json',ancestor.reviewInputGitBlob);
 const frozenSources={};
 for(const relative of frozenORDER){
  const raw=read(relative,ancestor.sqlGitBlobs[path.basename(relative)]);
  frozenSources[relative]={sql:raw.toString('utf8'),sha256:sha(raw),gitBlob:gitBlob(raw)};
 }
 const newRoutines=[...new Set(packages.flatMap(p=>p.review.newRoutines))].sort();
 assert.equal(newRoutines.length,38,'exact15+17+6 newly reviewed functions');
 const added=new Set(newRoutines);
 const changedRoutines=[...new Set(packages.flatMap(p=>p.review.changedRoutines))].filter(s=>!added.has(s)).sort();
 read('scripts/bootstrap/capture-metadata.sql','59031c4aa140de8382238fe5e7ee8f72fa1799dc');
 read('scripts/lab/r10-agreement-content-20261214/native-db.cjs','f1b0b78ec79c235ee01346cb2efb7ec2bfb783da');
 read('scripts/lab/export-parts-20261213/native-rehearsal/session-helpers.sql','f77c77082014f862ffb72f9a217599567caf0dd9');
 read(PACKAGE+'/fixture.cjs',operational.review.runtimeProof.fixtureGitBlob);
 read(PACKAGE+'/behavior.test.cjs',operational.review.runtimeProof.behaviorGitBlob);
 read(operational.review.runtimeProof.client.path,operational.review.runtimeProof.client.gitBlob);
 for(const name of ['source-inputs.cjs','catalog-projector.cjs','derive-catalog.cjs','phase-contract.cjs','phase-contract.test.cjs','phase-run.cjs'])read(PACKAGE+'/native-rehearsal/'+name);
 return {review:operational.review,packages,sources,ORDER,packageHashes,newRoutines,changedRoutines,frozenSources,frozenORDER,
  frozen812:{sql:sqlRaw.toString('utf8'),sqlSha256:SQL_SHA,provenance,provenanceSha256:PROVENANCE_SHA,
   qualification,qualificationSha256:sha(qualificationRaw),sourceSha:QUALIFIED_SOURCE,runId:49232904780}};
}
const reviewedInputs=sourceInputs;
module.exports={ROOT,PACKAGE,REVIEW_GIT,QUALIFIED_SOURCE,SQL_SHA,PROVENANCE_SHA,sha,gitBlob,sourceInputs,reviewedInputs};
