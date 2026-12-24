import assert from 'node:assert/strict'
import test from 'node:test'
import { checkSql } from '../../scripts/check-sql.mts'

const fixture = {
  migrations:{'20260101000000_first.sql':'select 1;'},
  contracts:{'00_fixture.sql':'select 1;', '10_first.sql':'select 2;', '100_last.sql':'select 3;'},
  standalone:{'one.sql':'-- local\nbegin;\nselect 1;\nrollback;\n'},
}

test('SQL inventory includes three-digit cases and separates the shared fixture from standalone tests',()=>{
  assert.deepEqual(checkSql(fixture),{migrations:1,contracts:2,standalone:1})
  assert.throws(()=>checkSql({...fixture,contracts:{'100_last.sql':'select 3;'}}),/00_fixture/)
  assert.throws(()=>checkSql({...fixture,contracts:{...fixture.contracts,'01_skipped.sql':'select 1;'}}),/contracts.py/)
  assert.throws(()=>checkSql({...fixture,contracts:{...fixture.contracts,'11_empty.sql':'  \n'}}),/Empty/)
  assert.throws(()=>checkSql({...fixture,migrations:{...fixture.migrations,'20260101000000_other.sql':'select 1;'}}),/version/)
  assert.throws(()=>checkSql({...fixture,migrations:{'123_bad.sql':'select 1;'}}),/version/)
})

test('SQL inventory flags accidental transaction boundaries in rollback tests',()=>{
  for (const command of ['begin;', 'commit;', 'ROLLBACK;']) {
    const contracts={...fixture.contracts,'11_extra.sql':command}
    assert.throws(()=>checkSql({...fixture,contracts}),/transaction/)
  }
  for (const sql of ['begin;\nselect 1;', 'select 1;\nrollback;', 'begin;\ncommit;\nrollback;']) {
    assert.throws(()=>checkSql({...fixture,standalone:{'test.sql':sql}}),/transaction/)
  }
})
