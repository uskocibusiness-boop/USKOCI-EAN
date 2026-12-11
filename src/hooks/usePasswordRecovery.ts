import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { PasswordRecoverySession, RecoveryIdentity } from '../contracts/passwordRecovery';
import { PasswordRecoveryError } from '../contracts/passwordRecovery';
import { passwordRecoveryClientService } from '../data/passwordRecoveryClientService';
import { recoveryError } from '../data/passwordRecoveryErrors';
import { sesijaSada, useSesija } from '../store/sesija';
import { attempt as attemptRun, settle } from '../lib/settle';

type State =
  | { status: 'verifying' }
  | { status: 'ready' | 'saving'; identity: RecoveryIdentity; error?: PasswordRecoveryError }
  | { status: 'success' }
  | { status: 'error'; error: PasswordRecoveryError };

export function usePasswordRecovery(link: string | null, intentId: number | null) {
  const account = useSesija();
  const [attempt, setAttempt] = useState(0);
  const scope = JSON.stringify([link, intentId, attempt, account.accountRevision, account.user?.id]);
  const [record, setRecord] = useState<{ scope: string; state: State }>(() => ({ scope, state: { status: 'verifying' } }));
  // A new callback or account never draws the previous link's verified identity while its own read starts.
  if (record.scope !== scope) setRecord({ scope, state: { status: 'verifying' } });
  const state = useMemo<State>(() => account.user?.id ? { status: 'error', error: new PasswordRecoveryError('SIGNED_IN') }
    : !link ? { status: 'error', error: new PasswordRecoveryError('INVALID_LINK') }
      : record.scope === scope ? record.state : { status: 'verifying' }, [account.user?.id, link, record, scope]);
  const active = useRef<{ service: PasswordRecoverySession; revision: number } | null>(null);
  const saving = useRef(false);
  const interruptedWrite = useRef(false);

  useEffect(() => {
    if (account.user?.id) return;
    if (interruptedWrite.current) {
      saving.current = false;
      // Cleanup of the previous lease has already marked the write uncertain. Publish that outcome after this commit.
      let cancelled = false;
      queueMicrotask(() => { if (!cancelled) setRecord({ scope, state: { status: 'error', error: new PasswordRecoveryError('UPDATE_UNKNOWN') } }); });
      return () => { cancelled = true; };
    }
    if (!link) return;
    const lease = { service: passwordRecoveryClientService.createSession(), revision: account.accountRevision };
    active.current = lease;
    saving.current = false;
    const current = () => active.current === lease && !sesijaSada().user && sesijaSada().accountRevision === lease.revision;
    void lease.service.verify(link).then(identity => {
      if (current()) setRecord({ scope, state: { status: 'ready', identity } });
    }, error => {
      if (current()) setRecord({ scope, state: { status: 'error', error: recoveryError(error, 'verify') } });
    });
    return () => {
      if (saving.current) interruptedWrite.current = true;
      if (active.current === lease) active.current = null;
      lease.service.dispose();
    };
  // A new OS event is a new attempt even when it carries the same link.
  // Never reuse a prior success as the result of a newly opened callback.
  }, [link, intentId, attempt, account.accountRevision, account.user?.id, scope]);

  const save = useCallback(async (password: string) => {
    const lease = active.current;
    if (saving.current || state.status !== 'ready' || !lease) return false;
    const current = () => active.current === lease && !sesijaSada().user && sesijaSada().accountRevision === lease.revision;
    if (!current()) return false;
    saving.current = true;
    const identity = state.identity;
    setRecord({ scope, state: { status: 'saving', identity } });
    let confirmed = false;
    await settle(async () => {
      const outcome = await attemptRun(async () => {
        await lease.service.updatePassword(password);
        if (current()) { confirmed = true; setRecord({ scope, state: { status: 'success' } }); }
      });
      if (!outcome.threw || !current()) return;
      const failure = recoveryError(outcome.error, 'update');
      if (['WEAK_PASSWORD', 'SAME_PASSWORD', 'RATE_LIMITED'].includes(failure.code)) {
        setRecord({ scope, state: { status: 'ready', identity, error: failure } });
      } else setRecord({ scope, state: { status: 'error', error: failure } });
    }, () => {
      if (active.current === lease) saving.current = false;
    });
    return confirmed;
  }, [scope, state]);

  const retry = useCallback(() => {
    if (state.status === 'error' && state.error.code === 'VERIFY_UNAVAILABLE' && !saving.current) setAttempt(value => value + 1);
  }, [state]);

  return { state, save, retry };
}
