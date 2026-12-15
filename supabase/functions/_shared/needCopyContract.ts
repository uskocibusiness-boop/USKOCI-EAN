/** Private server provenance for copy generated under the current request contract.
 * This is never a Gemini output field, permission or public fact.
 */
export const NEED_COPY_CONTRACT = 'LOCATION_SEPARATE_V1';

export function needCopyPersistenceProposals(proposals: Array<Record<string, unknown>>, contract: unknown) {
  return proposals.map(proposal => {
    const { copyContract: _untrusted, ...value } = proposal;
    return contract === NEED_COPY_CONTRACT && (value.key === 'need.title' || value.key === 'need.description')
      ? { ...value, copyContract: NEED_COPY_CONTRACT } : value;
  });
}
