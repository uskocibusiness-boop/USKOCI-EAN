import type { SignupSessionTokens } from './signupConfirmationReturn';
import { beginAuthSessionAdmission, createSignInTransport, supabaseKlijent } from './supabaseClient';
import { sesijaSada } from '../store/sesija';

/** A confirmation link signs in only the server-confirmed account it names, never an already active account. */
export async function completeSignupConfirmation(tokens: SignupSessionTokens, isCurrent: () => boolean): Promise<void> {
  const owner = sesijaSada();
  if (!owner.isLoaded || owner.user || !isCurrent()) throw new Error('SIGNUP_CONFIRMATION_SCOPE_CHANGED');
  const current = () => isCurrent() && !sesijaSada().user && sesijaSada().isLoaded
    && sesijaSada().accountRevision === owner.accountRevision;
  const admission = beginAuthSessionAdmission(current);
  let transport: ReturnType<typeof createSignInTransport> | undefined;
  try {
    transport = createSignInTransport();
    // Expired callback tokens may refresh only inside this isolated client.
    const verified = await transport.auth.setSession(tokens);
    const session = verified.data.session;
    if (verified.error || !session?.user.id || !session.user.email_confirmed_at || session.user.is_anonymous) {
      throw new Error('SIGNUP_CONFIRMATION_INVALID');
    }
    admission.assertCurrent();
    await admission.adopt(supabaseKlijent().auth, session);
  } finally { transport?.dispose(); admission.release(); }
}
