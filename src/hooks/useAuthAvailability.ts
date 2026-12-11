import { useCallback, useEffect, useRef, useState } from 'react';
import { AppState } from 'react-native';
import type { AuthAvailability } from '../contracts/authAvailability';
import { authAvailabilityClientService } from '../data/authAvailabilityClientService';
import { attempt, settle } from '../lib/settle';

type AvailabilityState =
  | { status: 'loading'; data: null }
  | { status: 'error'; data: null }
  | { status: 'ready'; data: AuthAvailability };

export function useAuthAvailability(enabled: boolean) {
  const [state, setState] = useState<AvailabilityState>({ status: 'loading', data: null });
  const revision = useRef(0);
  const active = useRef(false);
  const pending = useRef<AbortController | null>(null);
  const currentData = useRef<AuthAvailability | null>(null);
  const current = useCallback(() => currentData.current, []);
  const cancel = useCallback(() => {
    revision.current++;
    currentData.current = null;
    pending.current?.abort();
    pending.current = null;
  }, []);
  const retry = useCallback(async () => {
    if (!active.current) return;
    cancel();
    const ownRevision = revision.current;
    const controller = new AbortController();
    pending.current = controller;
    setState({ status: 'loading', data: null });
    const current = () => active.current && ownRevision === revision.current && !controller.signal.aborted;
    await settle(async () => {
      const read = await attempt(() => authAvailabilityClientService.read(controller.signal));
      if (!current()) return;
      if (read.threw) { setState({ status: 'error', data: null }); return; }
      currentData.current = read.value;
      setState({ status: 'ready', data: read.value });
    }, () => {
      if (pending.current === controller) pending.current = null;
    });
  }, [cancel]);
  useEffect(() => {
    const foreground = AppState.currentState !== 'background' && AppState.currentState !== 'inactive';
    active.current = enabled && foreground;
    if (!enabled) return;
    if (foreground) void retry();
    const subscription = AppState.addEventListener('change', value => {
      if (value === 'active') {
        if (active.current) return;
        active.current = true;
        void retry();
      } else {
        active.current = false;
        cancel();
        setState({ status: 'loading', data: null });
      }
    });
    return () => { active.current = false; cancel(); subscription.remove(); };
  }, [enabled, retry, cancel]);
  return { ...state, retry, current };
}
