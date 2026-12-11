'use strict';

// Read-only admission audit for a proposed full current-schema R10 replay.
// This checks source completeness, not SQL execution or a DEV postflight.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const root = path.join(__dirname, '..');
const bootstrapPath = path.join(root, 'scripts/bootstrap/production-application-schema-20261110.sql');
const manifestPath = path.join(root, 'supabase/schema/current/manifest.json');
const structurePath = path.join(root, 'supabase/schema/current/r10-digest-structure-preimage-20261211.json');
const sha256 = value => crypto.createHash('sha256').update(value).digest('hex');
const sorted = values => [...values].sort((a, b) => a.localeCompare(b, 'en'));
const application = name => /^(public|private|rls_private)\./.test(name);
const counts = names => names.reduce((result, name) =>
  result.set(name, (result.get(name) ?? 0) + 1), new Map());

function namesFromDDL(sql, kind) {
  const object = kind === 'routines' ? '(?:FUNCTION|PROCEDURE)' : 'TABLE';
  const pattern = new RegExp(`^CREATE (?:OR REPLACE )?${object}\\s+"?([a-z_]+)"?\\."?([a-z_0-9]+)"?\\s*\\(`, 'gim');
  return [...sql.matchAll(pattern)].map(match => `${match[1].toLowerCase()}.${match[2].toLowerCase()}`);
}

function audit({ bootstrap, manifest, structure }) {
  if (!Array.isArray(manifest.entries) || manifest.entries.length !== manifest.capturedCount ||
      !Array.isArray(structure.schemaTables) || structure.schemaTables.length !== structure.counts.schemaTables ||
      manifest.project !== structure.project || structure.kind !== 'R10_DIGEST_STRUCTURE_PREIMAGE_ONLY')
    throw new Error('CURRENT_SNAPSHOT_INCOMPLETE_OR_MISMATCHED');
  const bootstrapRoutines = namesFromDDL(bootstrap, 'routines');
  const bootstrapTables = namesFromDDL(bootstrap, 'tables');
  const currentRoutines = manifest.entries.map(row => `${row.schema}.${row.name}`);
  const currentTables = structure.schemaTables.map(row => row.table).filter(application);
  const bootstrapRoutineNames = new Set(bootstrapRoutines.filter(application));
  const bootstrapTableNames = new Set(bootstrapTables.filter(application));
  const currentRoutineNames = new Set(currentRoutines);
  const currentTableNames = new Set(currentTables);
  const bootstrapRoutineCounts = counts(bootstrapRoutines.filter(application));
  const currentRoutineCounts = counts(currentRoutines.filter(application));
  const missingRoutineNames = sorted([...currentRoutineNames].filter(name => !bootstrapRoutineNames.has(name)));
  // Name presence alone hides missing overloads (for example, the current
  // versioned WI-21 command beside its older versionless implementation).
  // Declaration counts are a lower bound, not a full signature comparison.
  const underrepresentedRoutineNames = sorted([...currentRoutineCounts.keys()].filter(name =>
    bootstrapRoutineCounts.has(name) && currentRoutineCounts.get(name) > bootstrapRoutineCounts.get(name)))
    .map(name => ({ name, bootstrapDeclarations: bootstrapRoutineCounts.get(name),
      currentDefinitions: currentRoutineCounts.get(name) }));
  const missingApplicationTables = sorted([...currentTableNames].filter(name => !bootstrapTableNames.has(name)));
  const obsoleteBootstrapTables = sorted([...bootstrapTableNames].filter(name => !currentTableNames.has(name)));
  const postgisColumns = structure.schemaTables.flatMap(row => row.columns
    .filter(column => /(?:^|\.)geograph(?:y|ic)|(?:^|\.)geometry/i.test(column[1]))
    .map(column => `${row.table}.${column[0]}: ${column[1]}`));
  const prodBound = /^-- USKOCI PROD baseline for project /m.test(bootstrap) &&
    /pg_control_system\(\)/.test(bootstrap) && /R01_BOOTSTRAP_NOT_ADMITTED/.test(bootstrap);
  // The R10 structure captures a digest projection (column name/type/nullability,
  // trigger and constraint signatures). It has no executable CREATE TABLE,
  // defaults, indexes, complete policy definitions, grants or extension catalog.
  const relationDdlAvailable = structure.schemaTables.every(row => typeof row.createTableSql === 'string');
  const blockers = [];
  if (prodBound) blockers.push('PROD_SYSTEM_IDENTIFIER_BOUND_BOOTSTRAP');
  if (missingRoutineNames.length) blockers.push('CURRENT_ROUTINES_MISSING_FROM_BOOTSTRAP');
  if (underrepresentedRoutineNames.length) blockers.push('CURRENT_ROUTINE_OVERLOADS_MISSING_FROM_BOOTSTRAP');
  if (missingApplicationTables.length) blockers.push('CURRENT_TABLES_MISSING_FROM_BOOTSTRAP');
  if (obsoleteBootstrapTables.length) blockers.push('BOOTSTRAP_TABLES_ABSENT_FROM_CURRENT_SNAPSHOT');
  if (!relationDdlAvailable) blockers.push('CURRENT_SNAPSHOT_HAS_NO_EXECUTABLE_RELATION_DDL');
  return {
    status: blockers.length ? 'NO_GO' : 'SOURCE_CENSUS_PASS',
    source: 'local files only; no database connection or SQL execution',
    project: structure.project,
    bootstrapSha256: sha256(bootstrap),
    bootstrap: {
      routineDeclarations: bootstrapRoutines.length,
      applicationTables: bootstrapTables.filter(application).length,
      prodSystemIdentifierBound: prodBound,
    },
    currentSnapshot: {
      routineDefinitions: manifest.entries.length,
      uniqueRoutineNames: currentRoutineNames.size,
      applicationTables: currentTables.length,
      postgisColumnCount: postgisColumns.length,
      relationDdlAvailable,
    },
    missingRoutineNames,
    underrepresentedRoutineNames,
    missingApplicationTables,
    obsoleteBootstrapTables,
    postgisColumns,
    blockers,
    nextEvidence: 'Fresh DEV application/managed schema DDL and platform prerequisites; isolated PostgreSQL 17/PostGIS replay with postimage catalog/R10 digests and external caller preflight.',
  };
}

function localAudit() {
  return audit({
    bootstrap: fs.readFileSync(bootstrapPath, 'utf8'),
    manifest: JSON.parse(fs.readFileSync(manifestPath, 'utf8')),
    structure: JSON.parse(fs.readFileSync(structurePath, 'utf8')),
  });
}

if (require.main === module) {
  const result = localAudit();
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  if (process.argv.includes('--require-source-census') && result.status !== 'SOURCE_CENSUS_PASS')
    process.exitCode = 2;
}

module.exports = { audit, localAudit, namesFromDDL };
