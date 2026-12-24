// Inventory only. Execution still belongs to the isolated local PostgreSQL stack.
import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'

type Files = Record<string,string>

export function checkSql({ migrations, contracts, standalone }: {
  migrations:Files; contracts:Files; standalone:Files
}) {
  const versions = new Set<string>()
  for (const [name,sql] of Object.entries(migrations)) {
    const version = /^(\d{14})_[A-Za-z0-9_-]+\.sql$/.exec(name)?.[1]
    assert.ok(version && !versions.has(version), 'Invalid or duplicate migration version in '+name)
    assert.ok(sql.trim(), 'Empty migration '+name)
    versions.add(version)
  }
  assert.ok(versions.size, 'Missing migrations')
  assert.ok(contracts['00_fixture.sql'], 'Missing 00_fixture.sql')
  // Match the standalone transaction commands used in these files. This is not a SQL parser.
  function boundaries(sql:string) {
    const commands = sql.matchAll(/^[ \t]*(begin|commit|rollback)[ \t]*;[ \t]*(?:--.*)?\r?$/gim)
    return Array.from(commands,m=>m[1].toLowerCase())
  }
  for (const [name,sql] of Object.entries(contracts)) {
    assert.ok(name==='00_fixture.sql' || /^[1-9]\d+_.*\.sql$/.test(name), 'Skipped by contracts.py: '+name)
    assert.ok(sql.trim(), 'Empty contract '+name)
    assert.deepEqual(boundaries(sql),[], 'contracts.py supplies the transaction for '+name)
  }
  for (const [name,sql] of Object.entries(standalone)) {
    assert.deepEqual(boundaries(sql),['begin','rollback'], 'Expected a rollback transaction in '+name)
  }
  const counts = {migrations:versions.size,contracts:Object.keys(contracts).length-1,standalone:Object.keys(standalone).length}
  assert.ok(counts.contracts && counts.standalone, 'Missing SQL tests')
  return counts
}

if (import.meta.main) {
  function files(folder:string):Files {
    const dir = join(import.meta.dirname,'..',folder)
    return Object.fromEntries(readdirSync(dir).filter(name=>/\.sql$/i.test(name))
      .map(name=>[name,readFileSync(join(dir,name),'utf8')]))
  }
  console.log('SQL inventory',checkSql({
    migrations:files('supabase/migrations'), contracts:files('tests/database'), standalone:files('supabase/tests'),
  }))
}
