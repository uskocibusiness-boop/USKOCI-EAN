import type { SignupSessionTokens } from './signupConfirmationReturn';
import { supabaseKlijent } from './supabaseClient';
import { sesijaSada } from '../store/sesija';

/** A confirmation link signs in only the server-confirmed account it names, never an already active account. */
export async function completeSignupConfirmation(tokens: SignupSessionTokens, isCurrent: () => boolean): Promise<void> {
  const owner = sesijaSada();
  if (!owner.isLoaded || owner.user || !isCurrent()) throw new Error('SIGNUP_CONFIRMATION_SCOPE_CHANGED');
  const client = supabaseKlijent();
  const verified = await client.auth.getUser(tokens.access_token);
  if (verified.error || !verified.data.user?.id || !verified.data.user.email_confirmed_at) {
    throw new Error('SIGNUP_CONFIRMATION_INVALID');
  }
  const now = sesijaSada();
  if (now.user || now.accountRevision !== owner.accountRevision || !isCurrent()) {
    throw new Error('SIGNUP_CONFIRMATION_SCOPE_CHANGED');
  }
  const adopted = await client.auth.setSession(tokens);
  if (adopted.error || adopted.data.session?.user.id !== verified.data.user.id) {
    throw new Error('SIGNUP_CONFIRMATION_INVALID');
  }
}
