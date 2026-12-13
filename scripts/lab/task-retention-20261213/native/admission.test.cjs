'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const {admit,scenarioFor,REPOSITORY,REF,RESUME_REF,RESUME_MARKER,CANDIDATE_REF,RETENTION_MARKER}=require('../../fresh-install-20261211/admit.cjs');
const sha='1234567890abcdef1234567890abcdef12345678';
const input=()=>({eventName:'push',repository:REPOSITORY,ref:RESUME_REF,sha,head:sha,
 event:{repository:{full_name:REPOSITORY},ref:RESUME_REF,after:sha,deleted:false,head_commit:{id:sha,message:RETENTION_MARKER}}});

test('O10 marker ulazi samo na postojeću codex granu i tačan pregledani HEAD',()=>{
 const value=input();assert.equal(admit(value),true);assert.equal(scenarioFor(value.ref,value.event,value.eventName),'retention-candidate');
 for(const ref of [REF,CANDIDATE_REF,'refs/heads/work/retention-candidate','refs/heads/main']) {
  const other=input();other.ref=other.event.ref=ref;assert.equal(admit(other),false,ref);
 }
 for(const mutate of [x=>x.event.head_commit.message+='\n',x=>x.head='a'.repeat(40),x=>x.event.after='b'.repeat(40),
  x=>x.event.deleted=true,x=>x.repository='fork/USKOCI-EAN',x=>x.event.repository.full_name='fork/USKOCI-EAN']) {
  const other=input();mutate(other);assert.equal(admit(other),false);
 }
 const original=input();original.event.head_commit.message=RESUME_MARKER;
 assert.equal(admit(original),true);assert.equal(scenarioFor(original.ref,original.event,original.eventName),'current-lab');
});

test('ručni O10 poziv zahteva reviewed_sha i eksplicitni dozvoljeni scenario',()=>{
 const value=input();value.eventName='workflow_dispatch';value.event.inputs={reviewed_sha:sha,scenario:'retention-candidate'};
 assert.equal(admit(value),true);assert.equal(scenarioFor(value.ref,value.event,value.eventName),'retention-candidate');
 for(const scenario of ['unknown','wi70-candidate','retention-candidate ']) {
  const other=structuredClone(value);other.event.inputs.scenario=scenario;assert.equal(admit(other),false);
 }
 const original=structuredClone(value);original.event.inputs.scenario='branch-default';
 assert.equal(admit(original),true);assert.equal(scenarioFor(original.ref,original.event,original.eventName),'current-lab');
 value.event.inputs.reviewed_sha='f'.repeat(40);assert.equal(admit(value),false);
});

test('workflow koristi admission izlaz; O10 ne preuzima strogi WI70 HTTP transport',()=>{
 const workflow=fs.readFileSync(path.resolve(__dirname,'../../../../.github/workflows/uskoci-fresh-qualification.yml'),'utf8');
 const runner=fs.readFileSync(path.resolve(__dirname,'../../fresh-install-20261211/run.py'),'utf8');
 assert.ok(workflow.includes(RETENTION_MARKER));assert.ok(workflow.includes('steps.admission.outputs.scenario'));
 assert.ok(workflow.includes('--scenario "$ADMITTED_SCENARIO"'));
 assert.ok(runner.includes("if self.scenario == 'retention-candidate':\n            self.rehearse_retention(review, manifest, actual, actual_manifest)\n            return"));
 const method=runner.slice(runner.indexOf('    def rehearse_retention('),runner.indexOf('    def concurrency('));
 assert.ok(!method.includes('readRehearsalCohort'));assert.ok(!method.includes("self.runtime['rehearsal']"));
 assert.ok(method.includes("'newHttpQualification': False"));
});
