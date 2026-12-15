import { useCallback, useMemo, useRef, useState } from 'react';
import { useFocusEffect } from 'expo-router';
import { agreementPhotoClientService, type AgreementPhotoUpload, type AgreementUploadRef } from '../data/agreementPhotoClientService';
import { agreementPhotoJournal } from '../data/agreementPhotoJournal';
import type { OutboxSnapshot } from '../data/agreementOutbox';
import type { AgreementMessageCommand } from '../contracts/agreementMessages';
import { pickPreparedPhoto, photoSelectionMessage, type PhotoSource, type PreparedPhoto } from '../features/media/nativePhotoPicker';
import { noviUuidZahtevId } from '../lib/idempotencija';
import { sesijaSada, useSesija } from '../store/sesija';
import { useSyncRef } from './useSyncRef';
import { attempt, settle } from '../lib/settle';


type Item = { ref: AgreementUploadRef; receipt: AgreementPhotoUpload | null };
type State = { loaded: boolean; busy: boolean; items: readonly Item[]; saved: readonly AgreementPhotoUpload[]; message: string | null; sending?: string | null };
/** A photo is reserved while a message in the outbox carries its asset. */
const reservedIn = (snapshot: Pick<OutboxSnapshot, 'entries'>) => (item: Item) => !!item.receipt?.assetId
  && snapshot.entries.some(entry => entry.command.photos?.assetIds.includes(item.receipt!.assetId!));
/** The photos a message may carry now, or null; the same rule for the rendered answer and for the command. */
function selection(view: { loaded: boolean; items: readonly Item[] }, writable: boolean, agreementVersion: number | null,
  reserved: (item: Item) => boolean): AgreementMessageCommand['photos'] | null {
  if (!writable || !view.loaded) return null;
  const selected = view.items.filter(item => !reserved(item));
  if (selected.length < 1 || selected.some(item => item.receipt?.state !== 'READY' || item.receipt.attachedMessageId
    || item.ref.agreementVersion !== agreementVersion || !item.receipt.assetId)) return null;
  return { agreementVersion: agreementVersion!, assetIds: selected.map(item => item.receipt!.assetId!) };
}
/**
 * `outboxState` is the outbox snapshot the screen renders (`useAgreementOutbox().state`): render derives the reservation
 * from it, so the answer follows the outbox as React sees it (WI-40). Commands still read the outbox at the moment they run.
 */
export function useAgreementPhotos(accountId: string, agreementId: string, agreementVersion: number | null, writable: boolean,
  outbox: { getSnapshot(): Pick<OutboxSnapshot, 'capturing' | 'entries'> }, outboxState: Pick<OutboxSnapshot, 'capturing' | 'entries'>) {
  const { accountRevision } = useSesija();
  const live = useRef({ agreementVersion, writable, outbox }); useSyncRef(live, { agreementVersion, writable, outbox });
  const identity = useMemo(() => ({ accountId, accountRevision, agreementId }), [accountId, accountRevision, agreementId]);
  const scope = `${accountRevision}:${accountId}:${agreementId}`;
  const focus = useRef<object | null>(null), operation = useRef<object | null>(null);
  // The visit render belongs to: written with `focus` (WI-40: render does not read the ref).
  const [focusShown, setFocusShown] = useState<{ token: object; scope: string } | null>(null);
  const prepared = useRef(new Map<string, PreparedPhoto>()), abort = useRef<AbortController | null>(null);
  const [state, setState] = useState<State>({ loaded: false, busy: false, items: [], saved: [], message: null });
  const latest = useRef(state); useSyncRef(latest, state);
  const owns = () => sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision;
  const apply = (patch: Partial<State> | ((old: State) => Partial<State>)) => setState(old => {
    const next = { ...old, ...(typeof patch === 'function' ? patch(old) : patch) }; latest.current = next; return next;
  });
  async function read(current: () => boolean) {
    if (!current()) return;
    const refs = await agreementPhotoJournal.load(accountId, agreementId);
    if (!current()) return;
    const inventory = await agreementPhotoClientService.list(agreementId, identity);
    if (!current()) return;
    // Without the authoritative inventory the selection cannot be used. Exact
    // reads of every journal key would only add requests before the same
    // blocked result; keep the keys for a later successful refresh.
    if (!inventory.ok) { apply({ loaded: false, items: [], saved: [], message: inventory.poruka }); return; }
    const items: Item[] = []; let unknown = false;
    // LIST cannot finish a STAGED storage transfer. READ can settle that same
    // dispatch without uploading another copy. Check at most six independent
    // journal entries together, then reconcile in the user's original order.
    const receipts = await Promise.all(refs.map(async ref => {
      const listed = inventory.podatak.find(upload => upload.clientRequestId.toLowerCase() === ref.clientRequestId.toLowerCase()
        && upload.agreementVersion === ref.agreementVersion);
      if (listed && listed.state !== 'STAGED') return listed;
      const result = await attempt(() => agreementPhotoClientService.read(ref, identity));
      return !result.threw && result.value.ok ? result.value.podatak : null;
    }));
    for (const [index, ref] of refs.entries()) {
      const receipt = receipts[index];
      if (!current()) return;
      // READY is held by the server under its asset id. The original JPEG is
      // needed only while an ABSENT/unknown command may still be retried.
      if (receipt?.state === 'READY') prepared.current.delete(ref.clientRequestId);
      if (receipt && (receipt.state === 'CANCELLED' || receipt.state === 'FAILED' || receipt.attachedMessageId)) {
        await agreementPhotoJournal.clear(accountId, ref, current); prepared.current.delete(ref.clientRequestId);
        if (!current()) return;
      } else {
        items.push({ ref, receipt });
        if (!receipt) unknown = true;
      }
    }
    if (!current()) return;
    apply({ loaded: true, items, saved: inventory.podatak.filter(upload => !refs.some(ref => ref.clientRequestId.toLowerCase() === upload.clientRequestId.toLowerCase())),
      message: unknown ? 'Ne znamo da li je fotografija poslata. Osvežite fotografije pre novog izbora.' : null });
  }
  // The focus callback uses the committed `owns` and `read` (WI-40: the scope includes the identity).
  const focusWork = useRef({ owns, read }); useSyncRef(focusWork, { owns, read });
  useFocusEffect(useCallback(() => {
    const { owns: ownsNow, read: readNow } = focusWork.current;
    const token = {}; focus.current = token; setFocusShown({ token, scope }); operation.current = token;
    const current = () => focus.current === token && ownsNow();
    apply({ loaded: false, busy: true, items: [], saved: [], message: null, sending: null });
    void readNow(current).catch(() => { if (current()) apply({ loaded: false, message: 'Sačuvani izbor nije učitan. Osvežite fotografije.' }); })
      .finally(() => { if (current()) { operation.current = null; apply({ busy: false }); } });
    return () => { if (focus.current === token) { focus.current = null; setFocusShown(null); } operation.current = null; abort.current?.abort(); prepared.current.clear(); };
  }, [scope]));
  const renderedFocus = focusShown;
  const scopeVisible = renderedFocus?.scope === scope;
  const current = () => scopeVisible && focus.current === renderedFocus.token && owns();
  async function run(work: (isCurrent: () => boolean) => Promise<void>) {
    if (!current() || operation.current) return;
    const token = {}; operation.current = token; apply({ busy: true, message: null });
    const valid = () => current() && operation.current === token;
    await settle(async () => {
      if ((await attempt(() => work(valid))).threw && valid()) apply({ loaded: false, message: 'Ishod nije potvrđen. Proverite fotografije pre novog pokušaja.' });
    }, () => { if (valid()) { operation.current = null; apply({ busy: false, sending: null }); } });
  }
  async function upload(ref: AgreementUploadRef, photo: PreparedPhoto, valid: () => boolean) {
    await agreementPhotoJournal.save(accountId, ref, valid);
    if (!valid()) return;
    if (!live.current.writable || live.current.agreementVersion !== ref.agreementVersion) {
      apply({ message: 'Osvežite uslove Dogovora pre slanja fotografije.' }); await read(valid); return;
    }
    const controller = new AbortController(); abort.current = controller;
    // The journal owns the request before the first pixel is sent. The preview stays in this focused visit's memory.
    apply({ sending: ref.clientRequestId, message: 'Šaljemo fotografiju…',
      items: [...latest.current.items.filter(item => item.ref.clientRequestId !== ref.clientRequestId), { ref, receipt: null }] });
    const result = await agreementPhotoClientService.upload(ref, photo.bytes, identity, controller.signal);
    if (!valid()) return;
    apply({ sending: null, message: result.ok ? null : result.poruka });
    // The upload response has already passed the account/ref/asset decoder. A
    // complete READY receipt is the authoritative readback for this command;
    // re-reading every previously selected photo adds no new send authority.
    // Keep the journal until the message captures/attaches the asset. Focus,
    // refresh and every uncertain outcome still reconcile with the server.
    if (result.ok && result.podatak.state === 'READY' && !result.podatak.attachedMessageId) {
      prepared.current.delete(ref.clientRequestId);
      apply(old => ({ items: old.items.map(item => item.ref.clientRequestId === ref.clientRequestId
        ? { ref, receipt: result.podatak } : item),
        saved: old.saved.filter(item => item.clientRequestId !== ref.clientRequestId) }));
      return;
    }
    await read(valid);
  }
  // Rendered reservation (the snapshot this render holds) and the one a command checks when it runs (the outbox now).
  const reserved = reservedIn(outboxState);
  const reservedNow = (item: Item) => reservedIn(live.current.outbox.getSnapshot())(item);
  // A prop change renders before the old focus effect cleans up. Never return its
  // inventory or message to a different agreement/account during that render.
  const view = scopeVisible ? state : { loaded: false, busy: true, items: [] as readonly Item[],
    saved: [] as readonly AgreementPhotoUpload[], message: null, sending: null };
  const editable = view.loaded && !view.busy && writable;
  const pending = view.items.some(item => !item.receipt || !['READY', 'CANCELLED', 'FAILED'].includes(item.receipt.state));
  const unreserved = view.items.filter(item => !reserved(item));
  function capture(): AgreementMessageCommand['photos'] | null {
    if (!current() || operation.current) return null;
    return selection(latest.current, live.current.writable, live.current.agreementVersion, reservedNow);
  }
  // The rendered answer: the same rule over this render's values. `busy` is set and cleared with `operation`.
  const ready = scopeVisible && owns() && !view.busy && selection(view, writable, agreementVersion, reserved) !== null;
  return { ...view, agreementId, available: editable && !pending && view.items.length < 6,
    selected: unreserved, hasSelection: unreserved.length > 0, ready, capture,
    versionConflict: unreserved.some(item => item.ref.agreementVersion !== agreementVersion),
    canSubmit: () => current() && !operation.current && live.current.writable && latest.current.loaded
      && (latest.current.items.every(reservedNow) || capture() !== null),
    canRetry: (id: string) => scopeVisible && prepared.current.has(id), reserved,
    preview: (id: string) => current() ? prepared.current.get(id)?.bytes : undefined,
    refresh: () => run(read),
    restore: (clientRequestId: string) => run(async valid => {
      if (live.current.outbox.getSnapshot().capturing || !latest.current.loaded || latest.current.items.length >= 6) return;
      const upload = latest.current.saved.find(item => item.clientRequestId === clientRequestId); if (!upload) return;
      const ref = { agreementId, agreementVersion: upload.agreementVersion, clientRequestId };
      await agreementPhotoJournal.save(accountId, ref, valid); await read(valid);
    }),
    pick: (source: PhotoSource) => run(async valid => {
      if (live.current.outbox.getSnapshot().capturing || !latest.current.loaded || !live.current.writable || !live.current.agreementVersion || latest.current.items.length >= 6
        || latest.current.items.some(item => !item.receipt || item.receipt.state !== 'READY')) return;
      const version = live.current.agreementVersion;
      const picked = await attempt(() => pickPreparedPhoto(source, valid, () => { if (valid()) apply({ message: 'Pripremamo fotografiju…' }); }));
      if (picked.threw) { if (valid()) apply({ message: photoSelectionMessage(picked.error) }); return; }
      const photo = picked.value;
      if (!valid()) return;
      if (!photo) { apply({ message: null }); return; }
      const ref = { agreementId, agreementVersion: version, clientRequestId: noviUuidZahtevId() };
      prepared.current.set(ref.clientRequestId, photo); await upload(ref, photo, valid);
    }),
    retry: (ref: AgreementUploadRef) => run(async valid => {
      const item = latest.current.items.find(item => item.ref.clientRequestId === ref.clientRequestId), photo = prepared.current.get(ref.clientRequestId);
      if (!item || !photo || reservedNow(item) || live.current.outbox.getSnapshot().capturing) return;
      // Read first. A dispatched unknown request never allocates another key or
      // asserts absence; the server also refuses a second Storage dispatch.
      const receipt = await agreementPhotoClientService.read(item.ref, identity); if (!valid()) return;
      if (receipt.ok && receipt.podatak.state === 'ABSENT') await upload(item.ref, photo, valid);
      else await read(valid);
    }),
    remove: (ref: AgreementUploadRef) => run(async valid => {
      const item = latest.current.items.find(item => item.ref.clientRequestId === ref.clientRequestId);
      if (!item || reservedNow(item) || live.current.outbox.getSnapshot().capturing) return;
      const result = await agreementPhotoClientService.cancel(item.ref, identity); if (!valid()) return;
      if (!result.ok) { apply({ message: result.poruka }); return; }
      if (result.podatak.state === 'CANCELLED' || result.podatak.attachedMessageId) {
        await agreementPhotoJournal.clear(accountId, item.ref, valid); prepared.current.delete(item.ref.clientRequestId);
      }
      await read(valid);
    }),
  };
}
export type AgreementPhotosController = ReturnType<typeof useAgreementPhotos>;
