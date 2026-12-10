import test from 'node:test';
import assert from 'node:assert/strict';
import { runExportMaintenance } from '../supabase/functions/uskoci-data-export-worker/maintenance.mjs';

test('both existing operations run once and await completion', async () => {
  const calls = [];
  await runExportMaintenance(new AbortController().signal,
    async () => { calls.push('prepare'); }, async () => { calls.push('cleanup'); });
  assert.deepEqual(calls.sort(), ['cleanup', 'prepare']);
});

test('a synchronous preparation failure cannot suppress cleanup or report success', async () => {
  const failure = new Error('claim failed');
  let cleaned = false;
  await assert.rejects(runExportMaintenance(new AbortController().signal,
    () => { throw failure; }, async () => { await Promise.resolve(); cleaned = true; }), error => error === failure);
  assert.equal(cleaned, true);
});

test('a slow preparation cannot hold up the start of cleanup', async () => {
  let release;
  const preparation = new Promise(resolve => { release = resolve; });
  let signalCleanup;
  const cleanupStarted = new Promise(resolve => { signalCleanup = resolve; });
  const tick = runExportMaintenance(new AbortController().signal,
    () => preparation, async () => { signalCleanup(); });
  await cleanupStarted;
  release();
  await tick;
});

test('cleanup failure cannot suppress preparation or report success', async () => {
  const failure = new Error('cleanup claim failed');
  let prepared = false;
  await assert.rejects(runExportMaintenance(new AbortController().signal,
    async () => { prepared = true; }, async () => { throw failure; }), error => error === failure);
  assert.equal(prepared, true);
});

test('an already aborted tick admits neither operation', async () => {
  const controller = new AbortController(); controller.abort();
  let calls = 0;
  const operation = async () => { calls++; };
  await assert.rejects(runExportMaintenance(controller.signal, operation, operation), /EXPORT_MAINTENANCE_ABORTED/);
  assert.equal(calls, 0);
});

test('an abort after admission cannot report a successful tick', async () => {
  const controller = new AbortController();
  await assert.rejects(runExportMaintenance(controller.signal,
    async () => { await Promise.resolve(); controller.abort(); }, async () => {}), /EXPORT_MAINTENANCE_ABORTED/);
});
