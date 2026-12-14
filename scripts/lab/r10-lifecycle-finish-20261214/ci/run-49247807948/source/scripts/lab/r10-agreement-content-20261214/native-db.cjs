'use strict';
// Test-only native transport. One pg.Client owns every statement and SAVEPOINT.
// The outer owned runner must enter the inspected DB network namespace first.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const DRIVER_VERSION = '8.23.1';
const UPSTREAM_COMMIT = '0980cefebe0ae461da8883703be049fe13ca96cf';
const DESCRIPTOR_ENV = 'USKOCI_AGREEMENT_NATIVE_DB_DESCRIPTOR';
const SCHEMA = 'USKOCI_AGREEMENT_NATIVE_DB_V1';
const POSTMASTER_SQL = "pg_postmaster_start_time()::text";

function privateJson(filename, directory = null) {
  assert.equal(typeof filename, 'string', 'Native descriptor path is required');
  assert.ok(path.isAbsolute(filename), 'Native descriptor paths must be absolute');
  const real = fs.realpathSync(filename), st = fs.lstatSync(filename);
  assert.ok(st.isFile() && !st.isSymbolicLink(), 'Native descriptor must be a regular file');
  assert.equal(real, path.resolve(filename), 'Native descriptor path must be canonical');
  assert.equal(st.mode & 0o777, 0o600, 'Native descriptor must have mode 0600');
  assert.equal(st.uid, process.getuid(), 'Native descriptor must belong to the runner user');
  const parent = path.dirname(real), parentStat = fs.statSync(parent);
  assert.equal(parentStat.mode & 0o777, 0o700, 'Native private directory must have mode 0700');
  assert.equal(parentStat.uid, process.getuid(), 'Native private directory must belong to the runner user');
  if (directory) assert.equal(parent, directory, 'Native ownership files must share the private directory');
  return { value: JSON.parse(fs.readFileSync(real, 'utf8')), directory: parent };
}
function loopback(value) {
  return typeof value === 'string' && ['127.0.0.1', '::1', 'localhost'].includes(value.replace(/^\[|\]$/g, ''));
}
function descriptor(filename) {
  const { value: d, directory } = privateJson(filename);
  assert.equal(d.schemaVersion, SCHEMA, 'Native descriptor schema mismatch');
  assert.match(d.sourceSha, /^[a-f0-9]{40}$/, 'Native source SHA is required');
  assert.match(d.containerId, /^[a-f0-9]{64}$/, 'Native owned container ID is required');
  for (const key of ['stackId', 'daemonId']) assert.ok(typeof d[key] === 'string' && d[key].length > 0, 'Native ownership identity is required');
  if (process.env.GITHUB_SHA) assert.equal(d.sourceSha, process.env.GITHUB_SHA, 'Native source must match this Actions checkout');
  const owner = privateJson(d.ownerFile, directory).value;
  const docker = privateJson(d.dockerConfigFile, directory).value;
  assert.equal(docker.schemaVersion, 'USKOCI_OWN_DOCKER_PSQL_V1', 'Owned Docker descriptor schema mismatch');
  const ownerKeys = { sourceSha: 'sourceSha', stackId: 'stackId', containerId: 'databaseContainerId', daemonId: 'dockerDaemonId' };
  for (const [key, ownerKey] of Object.entries(ownerKeys)) {
    assert.equal(owner[ownerKey], d[key], 'Native owner identity mismatch: ' + key);
    assert.equal(docker[key], d[key], 'Native Docker identity mismatch: ' + key);
  }
  assert.equal(d.internalHost, '127.0.0.1', 'Native transport must use the owned internal loopback endpoint');
  assert.equal(d.internalPort, 5432, 'Native transport must use the owned internal PostgreSQL port');
  assert.match(d.networkNamespace, /^net:\[\d+\]$/, 'Native network namespace identity is required');
  assert.equal(fs.readlinkSync('/proc/self/ns/net'), d.networkNamespace, 'Node must be inside the inspected DB network namespace');
  assert.ok(Number.isInteger(d.serverVersionNum) && Math.floor(d.serverVersionNum / 10000) === 17, 'The owned descriptor must identify PostgreSQL 17');
  assert.match(d.postmasterStartedAtText, /^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d(?:\.\d{1,6})?\+00$/, 'Canonical UTC native postmaster clock is required');
  let url;
  try { url = new URL(d.databaseUrl); } catch { throw new Error('Native database URL is invalid'); }
  assert.ok(['postgres:', 'postgresql:'].includes(url.protocol) && loopback(url.hostname), 'Original database URL must be local PostgreSQL');
  assert.equal(url.search, '', 'Native database URL cannot supply connection options');
  assert.equal(url.hash, '', 'Native database URL cannot supply a fragment');
  assert.equal(url.pathname, '/postgres', 'Native database must be postgres');
  assert.ok(loopback(docker.externalHost), 'Owned external endpoint must be loopback');
  assert.equal(url.hostname.replace(/^\[|\]$/g, ''), String(docker.externalHost).replace(/^\[|\]$/g, ''), 'Original endpoint must match owned Docker');
  assert.equal(Number(url.port || 5432), docker.externalPort, 'Original port must match owned Docker');
  let user, password;
  try { user = decodeURIComponent(url.username); password = decodeURIComponent(url.password); } catch { throw new Error('Native database credentials are malformed'); }
  assert.equal(user, 'postgres', 'Native database role must be postgres');
  assert.ok(password.length > 0, 'Native local password is required');
  return { descriptor: d, config: { host: d.internalHost, port: d.internalPort, database: 'postgres', user, password } };
}

async function createNativeDatabase(filename = process.env[DESCRIPTOR_ENV]) {
  const { descriptor: d, config } = descriptor(filename);
  // Resolve only the dedicated, locked test package. Never fall back to an
  // application dependency or a global npm installation.
  const packageRoot = path.join(__dirname, 'native-db', 'node_modules', 'pg');
  const installed = require(path.join(packageRoot, 'package.json'));
  assert.equal(installed.version, DRIVER_VERSION, 'Native PostgreSQL test dependency must match its exact pin');
  const { Client } = require(packageRoot);
  const client = new Client({ ...config, ssl: false, pipeline: false, connectionTimeoutMillis: 10000,
    application_name: 'uskoci_agreement_native_behavior', client_encoding: 'UTF8' });
  let connectionError = null, closing = null, closed = false;
  client.on('error', error => { connectionError = error; });
  const close = () => {
    if (closing) return closing;
    closed = true;
    closing = (async () => {
      try {
        if (!connectionError && ['T', 'E'].includes(client.getTransactionStatus())) {
          // If ROLLBACK itself cannot finish, end() still forcibly disconnects
          // an active non-pipeline query. No failed prepare can strand the client.
          try { await client.query({ text: 'ROLLBACK', query_timeout: 5000 }); } catch {}
        }
      } finally { await client.end(); }
    })();
    return closing;
  };
  const run = async (sql, args) => {
    if (closed) throw new Error('Native database transport is closed');
    if (connectionError) throw connectionError;
    assert.equal(typeof sql, 'string', 'Native SQL must be text');
    if (args !== undefined) assert.ok(Array.isArray(args), 'Native SQL parameters must be an array');
    return client.query(sql, args);
  };
  try {
    await client.connect();
    await client.query("SET timezone='UTC'");
    // The shared capture helper extracts the catalog SELECT from the capture
    // script. Pin its documented formatting before the first baseline read,
    // just as the existing relational fixture does.
    await client.query('SET search_path=pg_catalog');
    const result = await client.query(`SELECT current_setting('server_version_num')::integer AS server_version_num,
      version() AS server_version, current_database() AS database_name, current_user AS role_name,
      (SELECT rolsuper FROM pg_roles WHERE rolname=current_user) AS role_is_superuser,
      inet_server_addr()::text AS server_address, inet_server_port() AS server_port,
      pg_backend_pid() AS backend_pid, ${POSTMASTER_SQL} AS postmaster_started_at`);
    assert.equal(result.rows.length, 1, 'Native identity probe must return one row');
    const actual = result.rows[0];
    assert.equal(actual.server_version_num, d.serverVersionNum, 'Native server version changed after ownership inspection');
    assert.equal(Math.floor(actual.server_version_num / 10000), 17, 'Native behavior requires PostgreSQL 17');
    assert.equal(actual.database_name, 'postgres'); assert.equal(actual.role_name, 'postgres');
    assert.equal(actual.role_is_superuser, false, 'Native behavior must use the existing non-superuser postgres role');
    assert.ok(['127.0.0.1', '127.0.0.1/32', '::1', '::1/128'].includes(actual.server_address), 'Native server must see a loopback connection');
    assert.equal(actual.server_port, 5432);
    assert.ok(Number.isSafeInteger(actual.backend_pid) && actual.backend_pid > 0, 'Native backend PID must be real');
    assert.equal(actual.backend_pid, client.processID, 'Native identity query must use this one Client backend');
    assert.equal(actual.postmaster_started_at, d.postmasterStartedAtText, 'Native server identity changed after ownership inspection');
    const provenance = Object.freeze({
      schemaVersion: 'USKOCI_NATIVE_PG17_TRANSPORT_V1', driver: 'pg', driverVersion: DRIVER_VERSION,
      upstreamCommit: UPSTREAM_COMMIT, engine: 'PostgreSQL 17 (native)', serverVersion: actual.server_version,
      serverVersionNum: actual.server_version_num, sourceSha: d.sourceSha, stackId: d.stackId,
      containerId: d.containerId, daemonId: d.daemonId, networkNamespace: d.networkNamespace,
      database: actual.database_name, role: actual.role_name, roleIsSuperuser: false,
      serverAddress: actual.server_address, serverPort: actual.server_port,
      backendPid: actual.backend_pid, clientBackendPid: client.processID,
      postmasterStartedAtText: actual.postmaster_started_at, singlePersistentClient: true
    });
    return {
      nativeProvenance: provenance,
      exec: sql => run(sql),
      query: async (sql, args = []) => {
        const result = await run(sql, args);
        assert.ok(!Array.isArray(result) && Array.isArray(result.rows), 'query() requires exactly one SQL result; use exec() for a batch');
        return { rows: result.rows };
      },
      close
    };
  } catch (error) {
    await close().catch(() => {});
    throw error;
  }
}

async function prepareWithDatabase(prepare, onNativeConnected = () => {}) {
  assert.equal(typeof prepare, 'function', 'Existing behavior prepare function is required');
  assert.equal(typeof onNativeConnected, 'function', 'Native provenance callback must be a function');
  const filename = process.env[DESCRIPTOR_ENV];
  // An explicitly supplied but empty or invalid descriptor is a native setup
  // failure. It must never silently execute the PGlite path instead.
  if (filename === undefined) return prepare();
  const db = await createNativeDatabase(filename);
  try {
    // Report only the actual connected/probed engine, including failed setup.
    // Do not wait for prepare to return: its before hook may fail before f exists.
    await onNativeConnected(db.nativeProvenance);
    const fixture = await prepare(db);
    assert.equal(fixture.db, db, 'Native behavior must retain the supplied persistent database');
    return fixture;
  } catch (error) {
    await db.close().catch(() => {});
    throw error;
  }
}
module.exports = { createNativeDatabase, prepareWithDatabase, DESCRIPTOR_ENV, POSTMASTER_SQL };
