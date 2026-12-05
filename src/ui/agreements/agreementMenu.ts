import type { SheetAction } from '../system/ActionSheet';

/**
 * The "···" menu of the CONVERSATION of a Dogovor (plan 2.6; T3c): while Poruke is shown, what can be done is one tap from its bar. In this order:
 *
 *   Izmenite uslove · Podeli lokaciju (only the requester) · Prijavite problem
 *   ----
 *   Otkažite Dogovor · Prijavite ili blokirajte osobu            (both in the danger colour)
 *
 * The overview has NO such menu (owner, 8 Oct 2026, J15: "jedva se nađu"): its actions are rows of the page, "Izmenite uslove", "Prijavite problem",
 * "Otkažite Dogovor" and "Prijavite ili blokirajte osobu", each in one place. This menu is the second way to the same commands for the person who is in
 * the conversation, so each entry is offered under the same condition as its row, and an action the page cannot take right now is shown grey
 * with its reason, never hidden and never faded.
 * Pure: it builds the entries, the route gives them their commands. `ActionSheet` puts the destructive ones last and draws the rule.
 */
export type AgreementMenuInput = {
  /** I am one of the two sides. Nothing is offered to anyone else. */
  party: boolean;
  /** The Dogovor names the other person (the safety entry needs someone to report or block). */
  hasOther: boolean;
  /** Agreed or waiting for the confirmation: the only states with something left to change, share or report. */
  active: boolean;
  requester: boolean;
  /** The page offers "Izmene i otkazivanje" (not to the requester once the work is reported done, not on a finished Dogovor). */
  canChange: boolean;
  /** A physical Dogovor with an exact location behind the grant. */
  hasLocation: boolean;
  /** No problem is open yet: an open one is shown on the page instead. */
  problemFree: boolean;
  /** The page can take a command now (read, not busy, not unconfirmed). */
  enabled: boolean;
};

export type AgreementMenuCommands = {
  onOpenTask?: () => void;
  onChange: () => void; onCancel: () => void; onLocation: () => void; onProblem: () => void; onSafety: () => void;
};

/** Why a row is grey: the page is reading or saving something. */
export const MENU_WAIT_REASON = 'Sačekajte da se Dogovor osveži.';

export function agreementMenuActions(input: AgreementMenuInput, commands: AgreementMenuCommands): SheetAction[] {
  if (!input.party) return [];
  const off = !input.enabled;
  const live = { disabled: off, reason: off ? MENU_WAIT_REASON : undefined };
  const rows: SheetAction[] = [];
  if (commands.onOpenTask) {
    rows.push({ key: 'task', label: 'Otvorite izvorni zadatak', icon: 'tasks', onPress: commands.onOpenTask, ...live });
  }
  // Owner, 25.11.2026: once agreed, the term and the price are not changed through the app; the time is arranged in Poruke.
  if (input.active && input.requester && input.hasLocation) {
    rows.push({ key: 'location', label: 'Tačna adresa i lokacija', icon: 'pin', onPress: commands.onLocation, hint: 'Otvara odeljak Tačna adresa i lokacija.', ...live });
  }
  if (input.active && input.problemFree) rows.push({ key: 'problem', label: 'Prijavite problem u Dogovoru', icon: 'alert', onPress: commands.onProblem, ...live });
  if (input.active && input.canChange) {
    rows.push({ key: 'cancel', label: 'Otkažite Dogovor', icon: 'tasks', destructive: true, onPress: commands.onCancel, ...live });
  }
  if (input.hasOther) rows.push({ key: 'safety', label: 'Prijavite ili blokirajte osobu', icon: 'shield', destructive: true, onPress: commands.onSafety, ...live });
  return rows;
}

const NO_COMMAND = () => {};
/** Whether the menu has any row for this input (the "···" is offered only then), without the route's commands. */
export function agreementMenuHasActions(input: AgreementMenuInput, hasTask: boolean): boolean {
  return agreementMenuActions(input, { onOpenTask: hasTask ? NO_COMMAND : undefined, onChange: NO_COMMAND, onCancel: NO_COMMAND,
    onLocation: NO_COMMAND, onProblem: NO_COMMAND, onSafety: NO_COMMAND }).length > 0;
}
