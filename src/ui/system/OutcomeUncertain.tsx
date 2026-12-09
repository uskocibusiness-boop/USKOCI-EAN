
import { type UncertainSubject } from './outcomeCopy';
import { type StateAction } from './StateView';

export type OutcomeUncertainProps = {
  /** What the person did and the app is not sure about: picks the title and the picture ("Ne znamo da li je prijava stigla"). The generic line when left out. */
  about?: UncertainSubject;
  /** The flow's own title or sentence, when it knows better than the table (`outcomeCopy.ts`). Say what is not known, never that it failed. */
  title?: string;
  copy?: string;
  /** Reads the state again: the ONE main action. What it finds is the screen's to show: the thing arrived (say so) or it did not (the form is back). */
  onCheck: () => void;
  /** The read is on its way: the button keeps its colour and shows its spinner, cannot be pressed twice, and a screen reader is told. */
  checking?: boolean;
  /** The one quiet way out: back, edit, leave. Never a second way to send the same thing again. */
  quiet?: StateAction;
  /**
   * `screen` (the default): the state view, a centred column that takes the screen's place. `inline`: a calm note for a footer, a thread or a
   * sheet, where the form or the conversation stays and the note stands over its action.
   */
  layout?: 'screen' | 'inline';
  /** `screen` inside a section or a sheet: smaller (see `StateView`). */
  compact?: boolean;
  testID?: string;
};
