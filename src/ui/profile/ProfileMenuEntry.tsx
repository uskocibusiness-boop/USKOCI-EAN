import { useCallback, useRef, useState } from 'react';
import { AppState } from 'react-native';
import { router, useFocusEffect, usePathname } from 'expo-router';
import { authClientService } from '../../data/authClientService';
import type { OwnProfileIdentity } from '../../data/ownProfileClientService';
import { inicijali } from '../../lib/inicijali';
import { attempt } from '../../lib/settle';
import { sesijaSada, useSesija } from '../../store/sesija';
import { ProfilePhoto } from '../media/ContextPhotos';
import { ActualUserAvatar } from '../system/ActualUserAvatar';
import { Avatar } from '../system/Avatar';
import { useConfirmSheet } from '../system/ConfirmSheet';
import { AccountMenu, type AccountMenuPath } from './AccountMenu';

type Visit = { accountId: string; revision: number; busy: boolean };
type Menu = { visit: Visit; identity: OwnProfileIdentity | null };
const setBusy = (visit: Visit, busy: boolean) => { visit.busy = busy; };

/** The header's existing identity read supplies the menu too; opening it starts no second profile read. */
export function ProfileMenuEntry() {
  const { user, accountRevision } = useSesija();
  const pathname = usePathname();
  const accountId = user?.id;
  const current = useRef<Visit | null>(null), question = useRef<Visit | null>(null);
  const [visit, setVisit] = useState<Visit | null>(null);
  const [menu, setMenu] = useState<Menu | null>(null);
  const [error, setError] = useState<string | null>(null);
  const confirmation = useConfirmSheet(), closeConfirmation = confirmation.close;
  useFocusEffect(useCallback(() => {
    const scope = accountId ? { accountId, revision: accountRevision, busy: false } : null;
    current.current = scope; setVisit(scope); setMenu(null); setError(null);
    const subscription = AppState.addEventListener('change', next => {
      if (next !== 'active') { setMenu(null); question.current = null; closeConfirmation(); }
    });
    return () => {
      if (current.current === scope) current.current = null;
      if (question.current === scope) question.current = null;
      subscription.remove(); closeConfirmation(); setMenu(null); setVisit(null);
    };
  }, [accountId, accountRevision, closeConfirmation]));
  const owns = (scope: Visit) => current.current === scope && sesijaSada().user?.id === scope.accountId
    && sesijaSada().accountRevision === scope.revision && AppState.currentState !== 'background' && AppState.currentState !== 'inactive';
  const visible = menu?.visit === visit && visit?.accountId === accountId && visit.revision === accountRevision ? menu : null;
  const openMenu = (identity: OwnProfileIdentity | null) => {
    if (!visit || visit.busy || question.current || !owns(visit)) return;
    setError(null); setMenu({ visit, identity: identity?.accountId === accountId ? identity : null });
  };
  const select = (scope: Visit, path: AccountMenuPath) => {
    if (scope.busy || question.current || !owns(scope) || pathname === path) return;
    setBusy(scope, true); router.navigate(path);
  };
  const askLogout = (shown: Menu) => {
    const scope = shown.visit;
    if (scope.busy || question.current || !owns(scope)) return;
    question.current = scope;
    confirmation.ask({ title: 'Odjaviti se?',
      message: 'Ako se odjavite, neposlate poruke u Dogovorima i lokalni glasovni snimci možda više neće biti dostupni na ovom uređaju.',
      confirmLabel: 'Odjavite se', cancelLabel: 'Ostanite prijavljeni', tone: 'danger',
      onCancel: () => { if (question.current === scope) question.current = null; },
      onConfirm: async () => {
        if (question.current !== scope || scope.busy || !owns(scope)) return;
        question.current = null; setBusy(scope, true);
        const result = await attempt(() => authClientService.signOutLocal({ accountId: scope.accountId, accountRevision: scope.revision }));
        // Release this captured visit even when the app paused while Auth settled.
        // A late result still cannot reopen a menu or report an error for another visit/account.
        setBusy(scope, false);
        if (!owns(scope)) return;
        if (result.threw) { setError('Odjava nije uspela. Pokušajte ponovo.'); setMenu(shown); }
      },
    });
  };
  const fallback = <Avatar initials={inicijali(visible?.identity?.ime)} size={48} />;
  return <>
    <ActualUserAvatar label="Otvorite meni profila" expanded={!!visible} onPress={openMenu} />
    {visible ? <AccountMenu name={visible.identity?.ime ?? null} error={error}
      photo={visible.identity?.profileId ? <ProfilePhoto profileId={visible.identity.profileId} size={48} fallback={fallback} own /> : fallback}
      onClose={() => setMenu(null)} onSelect={path => select(visible.visit, path)} onLogout={() => askLogout(visible)} /> : null}
    {confirmation.sheet}
  </>;
}
