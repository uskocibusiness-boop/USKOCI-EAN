import type { SignupReturnKind, SignupSessionTokens } from '../data/signupConfirmationReturn';

/** Subscribers receive only a safe outcome; credentials are held separately in memory and taken once. */
export interface SignupConfirmationIntent { readonly id: number; readonly kind: SignupReturnKind }
let current: SignupConfirmationIntent | null = null;
let transientTokens: { id: number; value: SignupSessionTokens } | null = null;
let revision = 0;
const listeners = new Set<() => void>();

export const signupConfirmationIntent = {
  snapshot: (): SignupConfirmationIntent | null => current,
  serverSnapshot: (): null => null,
  publish(kind: SignupReturnKind, tokens: SignupSessionTokens | null = null): void {
    current = { id: ++revision, kind };
    transientTokens = kind === 'RETURNED' && tokens ? { id: current.id, value: tokens } : null;
    for (const listener of listeners) listener();
  },
  takeTokens(expectedId: number): SignupSessionTokens | null {
    if (transientTokens?.id !== expectedId || current?.id !== expectedId) return null;
    const value = transientTokens.value;
    transientTokens = null;
    return value;
  },
  clear(expectedId: number): void {
    if (current?.id !== expectedId) return;
    current = null;
    transientTokens = null;
    for (const listener of listeners) listener();
  },
  subscribe(listener: () => void): () => void {
    listeners.add(listener);
    return () => {
      listeners.delete(listener);
      const released = current?.id;
      queueMicrotask(() => {
        if (!listeners.size && current?.id === released) {
          current = null;
          transientTokens = null;
        }
      });
    };
  },
};
