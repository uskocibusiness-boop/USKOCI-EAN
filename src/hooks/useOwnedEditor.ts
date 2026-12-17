import { useCallback, useMemo, useRef, useState } from 'react';
import { useFocusEffect } from 'expo-router';
import type { Ishod } from '../data/ports';
import { sesijaSada, useSesija } from '../store/sesija';
import { attempt, settle } from '../lib/settle';

type Scope = { identity: object; current: () => boolean; generation: number;
  writing: boolean; reading: boolean; loaded: boolean; reconcileRequired: boolean;
  accountId: string | undefined; accountRevision: number };
/** What a render may know about the owner: published from the same places that change it (WI-40, no ref read in render). */
type View = { scope: Scope; generation: number; loaded: boolean };

/** A focused editor owns its read, draft and command outcome across account changes. */
export function useOwnedEditor<T>(read: () => Promise<Ishod<T>>) {
  const { user, accountRevision } = useSesija();
  const accountId = user?.id;
  // eslint-disable-next-line react-hooks/exhaustive-deps -- identity key: rebuilt only when these values change (stale-answer fence)
  const identity = useMemo(() => ({}), [read, accountId, accountRevision]);
  // The owner itself lives in a ref, for the asynchronous fences below; the render reads only `view`.
  const owner = useRef<Scope | null>(null);
  const seenIdentity = useRef<object | null>(null);
  // Losing focus has to reach the render: the blur publishes an empty view itself.
  const [view, setView] = useState<View | null>(null);
  const [data, setData] = useState<T | null>(null);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [uncertain, setUncertain] = useState(false);
  const [saved, setSaved] = useState(false);
  const renderedScope = view?.scope ?? null;
  const renderedGeneration = view?.generation;
  const publish = useCallback((scope: Scope) => {
    if (owner.current === scope) setView({ scope, generation: scope.generation, loaded: scope.loaded });
  }, []);

  const refresh = useCallback(async () => {
    const scope = owner.current;
    if (!scope?.current() || scope.identity !== identity || scope.writing) return;
    scope.generation += 1;
    const generation = scope.generation;
    scope.reading = true;
    scope.loaded = false;
    publish(scope);
    setLoading(true);
    setError(null);
    // Not `setData(null)` here. Pressing "Osvežite" or "Proverite stanje" used to empty the screen and
    // then draw it again, which on a phone reads as having deleted the thing you were looking at.
    // A change of account or intent is what makes a previous read worthless, and that is the identity
    // guard above and the reset in the identity effect — both still clear everything. Whether this
    // read keeps the old values is decided below, by what comes back.
    setSaved(false);
    await settle(async () => {
      const outcome = await attempt(read);
      if (outcome.threw) {
        // The call never got an answer. Nothing has said the values are wrong — only that we could not
        // check them — so they stay, under the error.
        if (scope.current() && generation === scope.generation) setError('Podaci nisu učitani. Proverite vezu i pokušajte ponovo.');
        return;
      }
      const result = outcome.value;
      if (!scope.current() || generation !== scope.generation) return;
      if (result.ok) { scope.loaded = true; scope.reconcileRequired = false; publish(scope); setData(result.podatak); setUncertain(false); }
      // The server answered and refused: it is saying our view is not the current one, so there is
      // nothing left on screen worth believing.
      else { setData(null); setError(result.poruka); }
    }, () => {
      if (scope.current() && generation === scope.generation) { scope.reading = false; setLoading(false); }
    });
  }, [read, identity, publish]);

  useFocusEffect(useCallback(() => {
    // This effect runs both when the screen is focused again and when the account or intent has
    // changed under it. Only the second is a reason to forget: coming back to a screen you left a
    // moment ago used to empty it and read it from the server again, so every step in and out of a
    // sub-screen cost a round trip and a skeleton. The unknown outcome of a save survives too,
    // because leaving the screen does not settle it.
    const changed = seenIdentity.current !== identity;
    seenIdentity.current = identity;
    const scope: Scope = { identity, generation: 0, writing: false, reading: false, loaded: false, reconcileRequired: false,
      accountId, accountRevision,
      current: () => owner.current === scope &&
      !!accountId && sesijaSada().user?.id === accountId &&
      sesijaSada().accountRevision === accountRevision };
    owner.current = scope;
    publish(scope);
    setBusy(false); setSaved(false);
    if (changed) { setUncertain(false); setData(null); }
    if (accountId) void refresh();
    else { setLoading(false); setError('Prijavite se da uredite podatke.'); }
    return () => {
      if (owner.current !== scope) return;
      owner.current = null;
      // Nothing is shown while blurred either way: `visible` below is false without an owner, so a
      // native modal above a retained tab still sees no editor body. What is kept is only kept for
      // the moment the screen comes back.
      setBusy(false); setSaved(false); setError(null); setView(null);
    };
  }, [accountId, accountRevision, refresh, identity, publish]));

  async function save(command: () => Promise<Ishod<T>>, options?: { settledFailure?: (result: Ishod<unknown>) => boolean }) {
    const scope = owner.current;
    if (!scope?.current() || scope !== renderedScope || scope.generation !== renderedGeneration ||
      scope.identity !== identity || scope.writing || scope.reading ||
      !scope.loaded || scope.reconcileRequired || loading || uncertain || !data) return;
    scope.writing = true;
    setBusy(true); setError(null); setSaved(false);
    await settle(async () => {
      const outcome = await attempt(command);
      if (outcome.threw) {
        if (scope.current()) { scope.reconcileRequired = true;
          setError('Čuvanje nije potvrđeno. Proverite sačuvano stanje pre novog pokušaja.'); setUncertain(true); }
        return;
      }
      {
        const result = outcome.value;
        if (!scope.current()) return;
        if (result.ok) { scope.generation += 1; publish(scope); setData(result.podatak); setSaved(true); }
        else if (options?.settledFailure?.(result)) {
          // A narrowly proven command-owned refusal is terminal for this write.
          scope.generation += 1; publish(scope);
          scope.reconcileRequired = false;
          setError(result.poruka);
          setUncertain(false);
        } else {
          scope.reconcileRequired = true;
          setError(result.poruka);
          // Unknown, malformed and non-proven write failures still require reconciliation.
          // Keep the draft visible until the user explicitly reads server state.
          setUncertain(true);
        }
      }
    }, () => {
      if (scope.current()) { scope.writing = false; setBusy(false); }
    });
  }
  // The rendered owner is current when it belongs to this identity and to the session this render sees.
  const visible = !!view && view.scope.identity === identity && !!accountId
    && view.scope.accountId === accountId && view.scope.accountRevision === accountRevision;
  return { data: visible ? data : null, loaded: visible && view.loaded,
    loading: accountId ? !visible || loading : false,
    busy: visible && busy, error: visible || !accountId ? error : null,
    uncertain: visible && uncertain, saved: visible && saved, refresh, save };
}
