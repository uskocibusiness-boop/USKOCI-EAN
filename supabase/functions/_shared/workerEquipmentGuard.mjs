// Retired profile fields may still occur in a frozen legacy provider request.
// Strip them structurally; do not classify equipment words in ordinary dialogue.
export function guardWorkerEquipmentOutput(output) {
  if (!Object.hasOwn(output.patch, 'tools') && !Object.hasOwn(output.patch, 'vehicles')) return output;
  const { tools: _tools, vehicles: _vehicles, ...patch } = output.patch;
  if (output.safety === 'REVIEW' || output.safety === 'BLOCK') return { ...output, patch };
  return { ...output, patch, assistantMessage: 'Oprema i vozila se ne evidentiraju kao posebna polja profila.' };
}
