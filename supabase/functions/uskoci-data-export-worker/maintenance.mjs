/** Run the two existing bounded maintenance operations independently. A failure
 * in preparation must not prevent expiry cleanup, or vice versa. SQL claims
 * retain the existing per-account lock, lease and exact generation checks.
 * @param {AbortSignal} signal
 * @param {() => Promise<unknown>} prepare
 * @param {() => Promise<unknown>} cleanup
 */
export async function runExportMaintenance(signal, prepare, cleanup) {
  if (signal.aborted) throw new Error('EXPORT_MAINTENANCE_ABORTED');
  const run = (/** @type {() => Promise<unknown>} */ operation) => Promise.resolve().then(() => {
    if (signal.aborted) throw new Error('EXPORT_MAINTENANCE_ABORTED');
    return operation();
  });
  const [preparation, removal] = await Promise.allSettled([run(prepare), run(cleanup)]);
  if (signal.aborted) throw new Error('EXPORT_MAINTENANCE_ABORTED');
  if (preparation.status === 'rejected') throw preparation.reason;
  if (removal.status === 'rejected') throw removal.reason;
}
