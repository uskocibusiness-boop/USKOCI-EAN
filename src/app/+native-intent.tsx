import * as Linking from 'expo-linking';
import { passwordRecoveryIntent } from '../store/passwordRecoveryIntent';
import { signupConfirmationIntent } from '../store/signupConfirmationIntent';
import { hasSignupReturnData, parseSignupReturn } from '../data/signupConfirmationReturn';
import { sesijaSada } from '../store/sesija';
import { isGoogleAuthReturn } from '../data/googleAuthReturn';

/** Native OS callbacks enter through a clean route, never token-bearing params. */
export function redirectSystemPath({ path, initial }: { path: string; initial: boolean }): string | null {
  let link = path;
  if (path === '/oporavak' || path.startsWith('/oporavak#') || path.startsWith('/oporavak?')) {
    link = 'uskociapp://oporavak' + path.slice('/oporavak'.length);
  }
  if (path === '/auth' || path.startsWith('/auth#') || path.startsWith('/auth?')) {
    link = 'uskociapp://auth' + path.slice('/auth'.length);
  }
  let url: URL;
  try { url = new URL(link); } catch { return path; }
  if (isGoogleAuthReturn(url)) {
    // openAuthSessionAsync owns this one in-memory PKCE attempt. Router must
    // never receive the code, impersonate email confirmation or adopt tokens.
    try { Linking.clearInitialURL(); } catch { /* No credential enters Router. */ }
    return initial ? '/auth?form=login' : null;
  }
  if (url.protocol === 'uskociapp:' && url.hostname === 'auth' && hasSignupReturnData(url)) {
    try { Linking.clearInitialURL(); } catch { /* No credential is handed to Router. */ }
    const previous = signupConfirmationIntent.snapshot();
    if (sesijaSada().user) {
      if (previous) signupConfirmationIntent.clear(previous.id);
      return initial ? '/' : null;
    }
    const result = parseSignupReturn(link, 'uskociapp://auth?form=login');
    signupConfirmationIntent.publish(result.kind, result.tokens);
    return '/auth?form=login';
  }
  if (url.protocol !== 'uskociapp:' || url.hostname !== 'oporavak') return path;
  passwordRecoveryIntent.publish(link);
  try { Linking.clearInitialURL(); } catch { /* The transient handoff already owns this callback. */ }
  return '/oporavak';
}
