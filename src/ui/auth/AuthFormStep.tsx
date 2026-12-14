import { useState, type RefObject } from 'react';
import { StyleSheet, View, type TextInputInstance } from 'react-native';
import { Press } from '../Press';
import { T } from '../Text';
import { FactArt } from '../system/FactArt';
import { layout } from '../system/layout';
import { sys } from '../system/tokens';
import { AuthField, AuthNote, LinkAction, PrimaryButton, RevealWhenShown } from './AuthControls';
import { SocialAuthButtons } from './SocialAuthButtons';
import { AuthIntentLine, type AuthIntentName } from './AuthIntentLine';
import { AuthIntro } from './AuthPresentation';
import { authCopy } from './authCopy';
import { authFieldMessages, type AuthFieldErrors, type AuthFieldName, type AuthFormValues } from './authValidation';
import { PublicLegalModal } from '../legal/LegalDocuments';
import type { LegalDocumentKind } from '../../contracts/legal';
import type { SignupReturnKind } from '../../data/signupConfirmationReturn';

export type AuthWay = 'LOGIN' | 'SIGNUP';

/** What the check of the other ways in has found so far. `failed` is a quiet note, never a closed form. */
export type AuthCheck = 'loading' | 'failed' | 'done';

export type AuthFormStepProps = {
  way: AuthWay;
  /** Switching between the two ways; drawn only when signing up is offered, because with one way there is nothing to switch. */
  onWay: (way: AuthWay) => void;
  /** Which of the ways in are open: email and password, making an account, the phone. A closed one is not drawn. */
  emailOpen: boolean;
  signUpOpen: boolean;
  phoneOpen: boolean;
  /** What the person came to do (from the entry), as one sentence with its "Promenite"; null when nothing was chosen. */
  intent: AuthIntentName | null;
  onIntentChange: (next: AuthIntentName) => void;
  values: AuthFormValues;
  onValue: (name: AuthFieldName, value: string) => void;
  /** What is wrong with a field, said under it. */
  errors: AuthFieldErrors;
  /** What the server or the connection answered to the command, and the one thing to do about it when there is one. */
  failure: string | null;
  failureAction: { label: string; onPress: () => void; note?: string } | null;
  /** The green confirmation ("we sent it again"). */
  notice: string | null;
  signupReturn?: SignupReturnKind | 'AUTO_LOGIN_FAILED' | null;
  onResendConfirmation?: () => void;
  /** The server wants the email confirmed before the first sign-in; said under the form that makes an account. */
  confirmEmail: boolean;
  adultDeclared: boolean;
  onAdultDeclaration: () => void;
  adultError: boolean;
  busy: boolean;
  check: AuthCheck;
  onRetryCheck: () => void;
  onForgot: () => void;
  onPhone: () => void;
  onGoogle?: () => void;
  onApple?: () => void;
  /** The keyboard's "go" on the last field sends the form. */
  onSubmit: () => void;
  inputRefs?: Partial<Record<AuthFieldName, RefObject<TextInputInstance | null>>>;
};

/**
 * The first step of the sign-in sheet: both ways in on one screen (N2). The selected way names the title, with one short
 * explanation below it; the switch, fields with labels and inline errors, and the available other ways follow. The one green
 * command ("Prijavite se" or "Napravite nalog") is NOT here: it stands in the foot of the sheet, which is where the keyboard
 * leaves it in reach.
 *
 * The form works whatever the check of the available ways in has found: with `check === 'failed'` it only says so, quietly,
 * under the form, with a way to try again; it never stands in front of the fields. Everything is a block of the sheet's column
 * (24 apart); the fields are 16 apart; a label is 4 over its box.
 */
export function AuthFormStep(p: AuthFormStepProps) {
  const signingUp = p.way === 'SIGNUP' && p.signUpOpen;
  const ref = (name: AuthFieldName) => p.inputRefs?.[name];
  const next = (name: AuthFieldName) => () => ref(name)?.current?.focus();
  const text = (name: AuthFieldName, editableAs?: boolean) => ({
    value: p.values[name], onChangeText: (value: string) => p.onValue(name, value), editable: editableAs ?? !p.busy, error: p.errors[name] ?? null, inputRef: ref(name),
  });
  return <>
    <AuthIntro title={signingUp ? authCopy.signUp : authCopy.signIn} />
    {p.intent ? <View style={s.group}>
      <AuthIntentLine intent={p.intent} disabled={p.busy} onChange={p.onIntentChange} />
    </View> : null}
    {p.notice ? <RevealWhenShown key={p.notice} testID="auth-notice"><AuthNote tone="ok">{p.notice}</AuthNote></RevealWhenShown> : null}
    {p.signupReturn ? <View style={s.group} accessibilityLiveRegion="polite" testID="signup-return">
      <AuthNote>{p.signupReturn === 'RETURNED' ? 'Potvrđujemo nalog i otvaramo aplikaciju…'
        : p.signupReturn === 'AUTO_LOGIN_FAILED'
          ? 'Automatska prijava nije uspela. Možete se prijaviti email adresom i lozinkom.'
        : p.signupReturn === 'LINK_UNAVAILABLE'
          ? 'Ovaj link više nije važeći. Ako je email već potvrđen, prijavite se. U suprotnom zatražite novu potvrdu.'
          : 'Ovaj link ne možemo da upotrebimo. Prijavite se ili zatražite novu potvrdu emaila.'}</AuthNote>
      {(p.signupReturn === 'LINK_UNAVAILABLE' || p.signupReturn === 'INVALID_LINK') && p.onResendConfirmation
        ? <LinkAction title="Pošaljite novu potvrdu" disabled={p.busy} onPress={p.onResendConfirmation} /> : null}
    </View> : null}

    {p.emailOpen ? <View style={s.fields}>
      <AuthField label="Email" keyboardType="email-address" returnKeyType="next" onSubmitEditing={next('lozinka')} {...text('email')} />
      {/* A new password field per way: what was shown with the eye is hidden again when the way changes. */}
      <AuthField key={`password:${p.way}`} label="Lozinka" secure newPassword={signingUp} returnKeyType="go" onSubmitEditing={p.onSubmit}
        hint={signingUp ? authFieldMessages.lozinkaHint : undefined} {...text('lozinka')} />
      {p.failure ? <RevealWhenShown key={p.failure} testID="auth-failure"><View style={s.failure} accessibilityLiveRegion="polite">
        <T variant="note" tone="danger" accessibilityRole="alert">{p.failure}</T>
        {p.failureAction ? <View>
          {p.failureAction.note ? <T variant="note" tone="muted">{p.failureAction.note}</T> : null}
          <LinkAction title={p.failureAction.label} onPress={p.failureAction.onPress} disabled={p.busy} />
        </View> : null}
      </View></RevealWhenShown> : null}
      {p.way === 'LOGIN' ? <LinkAction title={authCopy.forgot} align="end" disabled={p.busy} onPress={p.onForgot} /> : null}
    </View> : null}

    {signingUp && p.emailOpen ? <View style={s.group}>
      <SignupLegalPreview busy={p.busy} />
      <AdultDeclaration checked={p.adultDeclared} onPress={p.onAdultDeclaration} disabled={p.busy} error={p.adultError} />
    </View> : null}

    {!p.emailOpen && p.failure ? <T variant="note" tone="danger" accessibilityRole="alert">{p.failure}</T> : null}
    <SocialAuthButtons disabled={p.busy} onGoogle={p.onGoogle} onApple={p.onApple} />

    {p.emailOpen && !p.signUpOpen ? <T variant="note" tone="muted">Otvaranje novih naloga trenutno nije dostupno.</T> : null}
    {signingUp && p.emailOpen && p.confirmEmail ? <T variant="note" tone="muted">Pre prve prijave potrebno je da potvrdite email.</T> : null}

    {p.check === 'failed' ? <View>
      <T variant="note" tone="muted">Dodatne načine prijave nismo uspeli da proverimo.</T>
      <LinkAction title={authCopy.retry} onPress={p.onRetryCheck} />
    </View> : p.phoneOpen ? <View style={s.methods}>
      <T variant="meta" tone="muted" style={s.methodsTitle}>Drugi načini prijave</T>
      <Press accessibilityRole="button" accessibilityLabel="Telefon" accessibilityState={{ disabled: p.busy }} disabled={p.busy} onPress={p.onPhone} style={s.method}>
        <View accessible={false} importantForAccessibility="no-hide-descendants"><FactArt kind="phone" size={24} /></View>
        <T variant="bodyStrong">Telefon</T>
      </Press>
    </View> : !p.emailOpen && p.way === 'LOGIN' && p.signUpOpen ? <T variant="note" tone="muted">Možete da napravite nalog.</T>
      // No way in is open: the foot says why the command is grey, and here is what to do about it.
      : !p.emailOpen ? <T variant="note" tone="muted">Pokušajte ponovo malo kasnije.</T> : null}
  </>;
}

const s = StyleSheet.create({
  // The switch, the choice made on the entry and the one sentence about the account: one group, 12 apart.
  group: { gap: sys.space.md },
  // Field to field: 16. A label stands 4 over its box and an error 4 under it, inside the field itself.
  fields: { gap: sys.space.base },
  failure: { gap: sys.space.xs },
  centred: { textAlign: 'center' },
  methods: { gap: sys.space.sm },
  methodsTitle: { fontWeight: '600' },
  method: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md, minHeight: layout.rowMinPlain, paddingHorizontal: sys.space.base,
    borderRadius: sys.radius.control, borderWidth: 1, borderColor: sys.color.cardLine, backgroundColor: sys.color.surface },
  switchWay: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', marginTop: 12 },
  switchWayAction: { fontWeight: '700' },
  adultRow: { flexDirection: 'row', alignItems: 'center', minHeight: 48, gap: sys.space.sm },
  adultBox: { width: 24, height: 24, borderWidth: 1, borderColor: sys.color.lineStrong, borderRadius: 5, alignItems: 'center', justifyContent: 'center' },
  adultBoxChecked: { backgroundColor: sys.color.wash },
  adultText: { flex: 1 },
});

/**
 * Only the primary command and a compact way switch remain pinned. Age and
 * legal review belong to the scrolling form so short windows retain input room.
 */
export function AuthFormFooter({
  way,
  busy,
  onSubmit,
  onSwitchWay,
  signUpOpen = true,
}: {
  way: AuthWay;
  busy: boolean;
  onSubmit: () => void;
  onSwitchWay?: (way: AuthWay) => void;
  signUpOpen?: boolean;
}) {
  return <>
    <PrimaryButton title={way === 'SIGNUP' ? authCopy.signUp : authCopy.signIn} onPress={onSubmit} busy={busy} />
    {onSwitchWay && (way === 'SIGNUP' || signUpOpen) ? (
      <View style={s.switchWay}>
        <T variant="note" tone="muted">
          {way === 'SIGNUP' ? 'Već imate nalog? ' : 'Nemate nalog? '}
        </T>
        <Press accessibilityRole="button" disabled={busy} onPress={() => onSwitchWay(way === 'SIGNUP' ? 'LOGIN' : 'SIGNUP')}>
          <T variant="note" tone="green" style={s.switchWayAction}>
            {way === 'SIGNUP' ? 'Prijavite se' : 'Napravite nalog'}
          </T>
        </Press>
      </View>
    ) : null}
  </>;
}

/** An explicit age statement; legal document review and acceptance remain separate. */
export function AdultDeclaration({ checked, onPress, disabled, error }: { checked: boolean; onPress: () => void; disabled: boolean; error: boolean }) {
  const declaration = <View>
    <Press testID="adult-self-declaration" accessibilityRole="checkbox" accessibilityLabel="Potvrđujem da imam najmanje 18 godina"
      accessibilityState={{ checked, disabled }} disabled={disabled} onPress={onPress} style={s.adultRow}>
      <View style={[s.adultBox, checked && s.adultBoxChecked]}><T variant="note">{checked ? '✓' : ''}</T></View>
      <T variant="note" style={s.adultText}>Potvrđujem da imam najmanje 18 godina.</T>
    </Press>
    {error ? <T variant="note" tone="danger" accessibilityRole="alert">Potvrdite da imate najmanje 18 godina.</T> : null}
  </View>;
  return error ? <RevealWhenShown testID="adult-declaration-error">{declaration}</RevealWhenShown> : declaration;
}

/** Anonymous review only. Actual acceptance remains an account-owned server command. */
export function SignupLegalPreview({ busy }: { busy: boolean }) {
  const [kind, setKind] = useState<LegalDocumentKind | null>(null);
  return <>
    <T variant="note" tone="muted" style={s.centred}>Pre otvaranja naloga pregledajte pravna dokumenta. Pregled ne beleži prihvatanje.</T>
    <LinkAction title="Uslovi korišćenja" disabled={busy} onPress={() => { if (!busy) setKind('TERMS'); }} />
    <LinkAction title="Politika privatnosti" disabled={busy} onPress={() => { if (!busy) setKind('PRIVACY'); }} />
    <PublicLegalModal kind={kind} onClose={() => setKind(null)} />
  </>;
}
