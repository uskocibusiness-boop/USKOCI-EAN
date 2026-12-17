import { useCallback, useRef } from 'react';
import { AppState } from 'react-native';
import { useFocusEffect } from 'expo-router';
import { onChange, type ChangeArea } from '../data/changeBus';
import { useSyncRef } from './useSyncRef';

/**
 * 17.12.2026: a screen that is not one of the shared resources re-reads through `refresh` when one of `areas` changes while it is
 * focused and enabled. The app-wide change signal (`useChangeSignal`) owns the server channels; no screen opens its own.
 * Calls arriving during a read share one trailing read.
 */
export function useChangeRefresh(areas: readonly ChangeArea[], refresh: () => Promise<unknown> | unknown, enabled = true): void {
  const latest = useRef({ refresh, enabled }); useSyncRef(latest, { refresh, enabled });
  const areasKey = areas.join(',');
  useFocusEffect(useCallback(() => {
    let running = false, again = false;
    const run = async () => {
      if (running) { again = true; return; }
      running = true;
      try {
        do {
          again = false;
          if (!latest.current.enabled || AppState.currentState !== 'active') return;
          await latest.current.refresh();
        } while (again);
      } catch { /* The screen's own read shows its failure. */ } finally { running = false; }
    };
    return onChange(areasKey.split(',') as ChangeArea[], () => { void run(); });
  }, [areasKey]));
}
