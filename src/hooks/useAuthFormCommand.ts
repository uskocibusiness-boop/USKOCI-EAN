import { useCallback, useEffect, useRef, useState } from 'react';
import { sesijaSada } from '../store/sesija';
import { attempt, settle } from '../lib/settle';

/** One Auth mutation at a time; Auth events retain ownership of session changes. */
export function useAuthFormCommand() {
  const [busy, setBusy] = useState(false);
  const mounted = useRef(true);
  const inFlight = useRef(false);
  const formRevision = useRef(0);
  const [renderedRevision, setRenderedRevision] = useState(0);
  const lifetime = useRef(0);
  const accountAtRender = sesijaSada().accountRevision;
  const signedOutAtRender = !sesijaSada().user;
  useEffect(() => {
    mounted.current = true;
    const lifetimeNow = lifetime;
    return () => { mounted.current = false; lifetimeNow.current++; };
  }, []);

  const changeForm = useCallback((change: () => void) => {
    if (!mounted.current || inFlight.current || !signedOutAtRender || sesijaSada().user ||
      sesijaSada().accountRevision !== accountAtRender) return false;
    formRevision.current++;
    setRenderedRevision(formRevision.current);
    change();
    return true;
  }, [accountAtRender, signedOutAtRender]);

  const run = useCallback(async <T,>(
    command: () => Promise<T>,
    success: (value: T) => void,
    failure: (error: unknown) => void,
  ) => {
    if (!mounted.current || inFlight.current || formRevision.current !== renderedRevision) return;
    const owner = sesijaSada();
    if (!signedOutAtRender || owner.user || owner.accountRevision !== accountAtRender) return;
    const revision = formRevision.current;
    const ownLifetime = lifetime.current;
    const accountRevision = owner.accountRevision;
    inFlight.current = true;
    setBusy(true);
    const current = () => mounted.current && lifetime.current === ownLifetime && formRevision.current === revision &&
      !sesijaSada().user && sesijaSada().accountRevision === accountRevision;
    await settle(async () => {
      const outcome = await attempt(async () => {
        const value = await command();
        if (current()) success(value);
      });
      if (outcome.threw && current()) failure(outcome.error);
    }, () => {
      inFlight.current = false;
      // Completion always releases this mount's form, even if a new account made its result stale.
      if (mounted.current && lifetime.current === ownLifetime) setBusy(false);
    });
  }, [renderedRevision, accountAtRender, signedOutAtRender]);
  return { busy, changeForm, run };
}
