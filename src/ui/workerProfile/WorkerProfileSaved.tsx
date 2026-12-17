import { useState, type ReactNode } from 'react';
import { workerAreasLabel } from '../../contracts/workerAreas';
import { StyleSheet, View } from 'react-native';
import { T } from '../Text';
import { Press } from '../Press';
import { FactArt } from '../system/FactArt';
import { Glyph } from '../system/Glyph';
import { layout, ruleWidth } from '../system/layout';
import { ListRow } from '../system/ListRow';
import { sys } from '../system/tokens';
import { V2Action } from '../v2/V2Action';
import { ProductSheet } from '../product/ProductSheet';
import { NameDifference, namesDiffer } from './NameDifference';
import type { WorkerProfileView } from './workerProfileDraft';
import type { WorkerExecutionModeView } from '../../hooks/useWorkerExecutionModes';
import type { WorkerAiPart } from './workerProfileFacts';
import { serviceHandoffText } from '../../contracts/serviceHandoff';
import { workerProviderCapacityLabel } from '../../contracts/workerProviderCapacityReview';
import { savedServiceScope, savedServiceScopeText, type WorkerSavedService } from '../../contracts/workerSavedServices';

/** Number of services shown before the disclosure. */
export const SKILL_CHIPS_MAX = 8;

/**
 * The saved card reads the current profile facts. Disclosures reveal long lists without
 * entering an editor or sending a command. Editing is an explicit conversation action.
 * The route owns status, the AI entry and restrictions on a suspended profile.
 */
export function WorkerProfileSaved({ draft, status, disabled, openConversation, accountName = null, onUseAccountName, nameWorking = false,
  face, rating, readOnly = false, executionModes, refreshModes, showConversationAction = true, onEarnings, onRemoveService }: {
  draft: WorkerProfileView; status: ReactNode; disabled: boolean;
  /** A part opens as local context in the same owned AI conversation. */ openConversation: (part?: WorkerAiPart) => void;
  /** Hide the generic entry when the route already supplies its main conversation action. */ showConversationAction?: boolean;
  /** A suspended profile remains readable; its area cannot be edited. */ readOnly?: boolean;
  /** The name of the account, when it could be read. */ accountName?: string | null;
  /** Writes the account's name into the work profile; without it the difference is only said. */ onUseAccountName?: () => void;
  /** That write is in flight. */ nameWorking?: boolean;
  /** The face in the card: the photo, or what stands in for it. */ face?: ReactNode;
  /** The rating in the card (a line, or nothing). */ rating?: ReactNode;
  executionModes?: WorkerExecutionModeView; refreshModes?: () => void;
  /** V30: the private record of done and agreed work. */ onEarnings?: () => void;
  onRemoveService?: (service: string) => void;
}) {
  const area = draft.workAreas?.length ? workerAreasLabel(draft.workAreas) : '';
  const name = accountName?.trim() || draft.ime.trim();
  const confirmed = executionModes?.kind === 'confirmed' ? executionModes.modes : [];
  const onSite = confirmed.includes('ON_SITE');
  const services = executionModes?.kind === 'confirmed' || executionModes?.kind === 'unconfirmed' ? executionModes.services : undefined;
  // V30 (owner, 15.12.2026): the person on the page, then "Vaše usluge" as a quiet list (each with its capacity, status, way of
  // working and area), "Dodajte uslugu", and "O meni" with its own "Izmenite". No boxed cards around the sections.
  return <View testID="worker-profile-saved" style={s.saved}>
    <View testID="worker-profile-card" style={s.head}>
      <View style={s.face}>{face}</View>
      <View style={s.cardCopy}>
        {name ? <T variant="title" accessibilityRole="header" style={s.ink}>{name}</T> : null}
        {status}
      </View>
      {showConversationAction && !readOnly ? <Press accessibilityRole="button" accessibilityLabel="Uredite radni profil"
        accessibilityHint="Otvara razgovor za izmenu profila." disabled={disabled} onPress={() => { if (!disabled) openConversation(); }} style={s.edit}><Glyph name="edit" size={22} tone="ink" /></Press> : null}
    </View>
    {rating ? <View style={s.rating}>{rating}</View> : null}
    {onUseAccountName && namesDiffer(draft.ime, accountName)
      ? <NameDifference workName={draft.ime} accountName={accountName!} disabled={disabled || nameWorking || readOnly} working={nameWorking} onUse={onUseAccountName} /> : null}
    <View testID="worker-profile-work-card" style={s.section}>
      <T variant="heading" accessibilityRole="header">Vaše usluge</T>
      <SkillsRow skills={draft.vestine} services={services} loading={executionModes?.kind === 'loading'}
        area={onSite ? area : ''} disabled={disabled} readOnly={readOnly} openConversation={openConversation} onRemoveService={onRemoveService} />
      {executionModes?.kind === 'unavailable' && refreshModes ? <V2Action label="Proverite način rada" tone="neutral" kind="quiet" compact onPress={refreshModes} /> : null}
      {!readOnly ? <Press accessibilityRole="button" accessibilityLabel="Dodajte uslugu" accessibilityHint="Otvara razgovor u kom dodajete uslugu."
        disabled={disabled} onPress={() => { if (!disabled) openConversation('skills'); }} style={s.add}>
        <Glyph name="plus" size={20} tone="green" /><T variant="bodyStrong" style={s.green}>Dodajte uslugu</T>
      </Press> : null}
    </View>
    <View style={s.section}>
      <View style={s.sectionHead}>
        <T variant="heading" accessibilityRole="header" style={s.flex}>O meni</T>
        {!readOnly ? <Press accessibilityRole="button" accessibilityLabel="Izmenite opis O meni" disabled={disabled}
          onPress={() => { if (!disabled) openConversation('identity'); }} style={s.inlineEdit}>
          <Glyph name="edit" size={16} tone="muted" /><T variant="note" tone="muted">Izmenite</T>
        </Press> : null}
      </View>
      {draft.biografija.trim() ? <Biography text={draft.biografija} />
        : <T variant="note" tone="muted">Kratko predstavite sebe i svoj rad kroz razgovor.</T>}
    </View>
    <T variant="note" tone="muted">Potvrđene usluge određuju zadatke za Vas. Termin i cenu dogovarate za svaku saradnju.</T>
    {onEarnings ? <Press accessibilityRole="button" accessibilityLabel="Moja zarada" accessibilityHint="Realizovani i dogovoreni iznosi, vidljivi samo Vama."
      disabled={disabled} onPress={() => { if (!disabled) onEarnings(); }} style={s.earnings}>
      <FactArt kind="money" size={30} />
      <View style={s.serviceCopy}><T variant="bodyStrong">Moja zarada</T><T variant="note" tone="muted">Realizovano i dogovoreno, samo za Vas</T></View>
      <Glyph name="caret-right" size={18} tone="muted" />
    </Press> : null}
  </View>;
}

function SkillsRow({ skills, services, loading, area, disabled, readOnly, openConversation, onRemoveService }: {
  skills: readonly string[]; services?: readonly WorkerSavedService[]; loading?: boolean; area: string;
  disabled: boolean; readOnly: boolean; openConversation: (part?: WorkerAiPart) => void;
  /** The small trash beside a service: opens the conversation with its removal written out. */ onRemoveService?: (service: string) => void;
}) {
  const [expanded, setExpanded] = useState(false);
  const [selectedName, setSelectedName] = useState<string | null>(null);
  // Keep only a key in local UI state. A fresh owned read supplies every displayed
  // fact, including when a previously selected service was changed or removed.
  const selected = services?.find(service => service.service === selectedName);
  if (selectedName && !selected) setSelectedName(null);
  // The owned reader replaces the names as well as the details. A stale local
  // conversation/draft must not add services to a newer authoritative read.
  const names = services ? services.map(service => service.service) : skills;
  const shown = expanded ? names : names.slice(0, SKILL_CHIPS_MAX);
  return <View testID="worker-skills-row" style={s.skillsRow}>
    <View style={s.skillsCopy}>
      {names.length
        ? <View testID="worker-profile-skills" style={s.services}>
          {/* V17: a readable row opens existing facts; there is no per-service description or direct editor. */}
          {shown.map((skill, index) => {
            const detail = services?.find(service => service.service === skill);
            const modes = detail?.modes ?? [];
            // WI-20: ON_SITE, REMOTE and BOTH read differently, from confirmed modes only.
            const scope = savedServiceScope(detail);
            const capacity=workerProviderCapacityLabel(detail?.providerCapacity?.capacity);
            const waiting = detail && (!modes.length || modes.some(mode => mode.status !== 'CONFIRMED') || detail.providerCapacity?.capacity==='UNKNOWN');
            const pending = waiting && (!modes.length || modes.some(mode => mode.status !== 'CONFIRMED'));
            const content = <>
              <View style={s.serviceCopy}>
                <T variant="bodyStrong">{skill}</T>
                {detail ? <View style={s.serviceMeta}>
                  {capacity ? <T testID="worker-saved-service-capacity" variant="note" tone="muted">{capacity}</T> : null}
                  {pending ? <T testID="worker-saved-service-status" variant="note" tone="muted">{detail?.status === 'PENDING' ? 'čeka potvrdu' : 'nije potvrđeno'}</T>
                    : <T variant="note" style={s.green}>Aktivna</T>}
                </View> : null}
                {scope ? <View style={s.serviceWhere}>
                  <FactArt kind={scope === 'REMOTE' ? 'remote' : 'pin'} size={20} />
                  <View style={s.serviceCopy}>
                    <T testID="worker-saved-service-scope" variant="note">{savedServiceScopeText[scope].charAt(0).toUpperCase() + savedServiceScopeText[scope].slice(1)}</T>
                    {scope !== 'REMOTE' && area ? <T variant="note" tone="muted">{area}</T> : null}
                  </View>
                </View> : null}
              </View>
              {detail ? <Glyph name="caret-right" size={18} tone="muted" /> : null}
            </>;
            const spoken = `${skill}${scope ? `, ${savedServiceScopeText[scope]}` : ''}${capacity ? `, ${capacity}` : ''}${waiting ? `, ${detail?.status === 'PENDING' ? 'čeka potvrdu' : 'nije potvrđeno'}` : ''}`;
            const row = detail ? <Press accessibilityRole="button" accessibilityLabel={spoken}
              accessibilityHint="Otvara pregled sačuvanih podataka o usluzi." disabled={disabled}
              onPress={() => { if (!disabled) setSelectedName(skill); }} style={[s.serviceRow, s.flex]}>{content}</Press>
              : <View accessible accessibilityLabel={spoken} style={[s.serviceRow, s.flex]}>{content}</View>;
            return <View key={`${index}:${skill}`} style={s.serviceLine}>
              {row}
              {onRemoveService && !readOnly ? <Press accessibilityRole="button" accessibilityLabel={`Uklonite uslugu ${skill}`}
                accessibilityHint="Otvara razgovor u kom potvrđujete uklanjanje." disabled={disabled} hitSlop={4}
                onPress={() => { if (!disabled) onRemoveService(skill); }} style={s.trash}>
                <Glyph name="trash" size={18} tone="muted" />
              </Press> : null}
            </View>;
          })}
        </View>
        : <T variant="note" tone="muted">Nema sačuvanih usluga.</T>}
      {names.length > 0 && !services ? <T variant="note" tone="muted">{loading ? 'Učitavamo detalje usluga…' : 'Detalji po uslugama trenutno nisu dostupni.'}</T> : null}
      {names.length > SKILL_CHIPS_MAX ? <Disclosure label="Usluge" expanded={expanded} onPress={() => setExpanded(value => !value)} /> : null}
    </View>
    {selected ? <ProductSheet title={selected.service} contentKey={selected.service} onClose={() => setSelectedName(null)}
      footer={!readOnly ? dismiss => <V2Action label="Uredite kroz razgovor" disabled={disabled}
        accessibilityLabel={`Uredite kroz razgovor: ${selected.service}`}
        onPress={() => { if (!disabled) { dismiss(); openConversation('skills'); } }} /> : undefined}>
      {() => <SavedServiceFacts service={selected} area={area} />}
    </ProductSheet> : null}
  </View>;
}

/** A read-only disclosure of the same authoritative projection. Pending modes
 * remain separate from the confirmed scope and REMOTE never inherits an area. */
function SavedServiceFacts({ service, area }: { service: WorkerSavedService; area: string }) {
  const scope = savedServiceScope(service);
  const capacity = workerProviderCapacityLabel(service.providerCapacity?.capacity);
  const pendingModes = service.modes.filter(mode => mode.status !== 'CONFIRMED');
  const handoffs = service.modes.filter(mode => mode.handoff);
  return <View testID="worker-saved-service-detail" style={s.serviceFacts}>
    <ListRow title="Način rada" subtitle={scope ? savedServiceScopeText[scope] : 'Još nije potvrđen'}
      leading={<FactArt kind={scope === 'REMOTE' ? 'remote' : 'pin'} size={28} />} />
    <ListRow title="Svojstvo pružaoca usluge" subtitle={capacity ?? 'Trenutno nije dostupno'}
      leading={<Glyph name="profile" size={24} />} />
    {(scope === 'ON_SITE' || scope === 'BOTH') && area ? <ListRow title="Područje dolaska" subtitle={area}
      leading={<FactArt kind="pin" size={28} />} /> : null}
    {pendingModes.map(mode => <T key={`${mode.mode}:${mode.status}`} variant="note" tone="muted">
      {mode.mode === 'REMOTE' ? 'Na daljinu' : 'Na lokaciji'} · {mode.status === 'PENDING' ? 'čeka potvrdu' : 'nije potvrđeno'}
    </T>)}
    {handoffs.map(mode => <View key={`${mode.mode}:${mode.status}`} style={s.serviceCopy}>
      <T variant="bodyStrong">Predaja izrađenog predmeta{mode.status !== 'CONFIRMED' ? ' · nije potvrđena' : ''}</T>
      <T testID="worker-saved-service-handoff" variant="note" tone="muted">{serviceHandoffText(mode.handoff!)}</T>
    </View>)}
  </View>;
}

function Disclosure({ label, expanded, onPress }: { label: string; expanded: boolean; onPress: () => void }) {
  return <Press accessibilityRole="button" accessibilityLabel={`${expanded ? 'Prikažite manje' : 'Prikažite sve'}: ${label}`}
    accessibilityState={{ expanded }} onPress={onPress} style={s.disclosure}>
    <T variant="note" style={s.ink}>{expanded ? 'Prikažite manje' : 'Prikažite sve'}</T>
  </Press>;
}

function Biography({ text }: { text: string }) {
  const [expanded, setExpanded] = useState(false);
  const long = Array.from(text).length > 240;
  return <View style={s.group}>
    <T selectable variant="body" numberOfLines={long && !expanded ? 4 : undefined}>{text}</T>
    {long ? <Disclosure label="O meni" expanded={expanded} onPress={() => setExpanded(value => !value)} /> : null}
  </View>;
}

const s = StyleSheet.create({
  serviceLine: { flexDirection: 'row', alignItems: 'center', gap: sys.space.xs },
  trash: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center', borderRadius: 22 },
  ink: { color: sys.color.ink },
  saved: { gap: layout.gutter },
  identity: { gap: sys.space.base },
  head: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md },
  section: { gap: sys.space.sm },
  sectionHead: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm },
  flex: { flex: 1 },
  green: { color: sys.color.green },
  add: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm, minHeight: layout.touch, alignSelf: 'flex-start' },
  inlineEdit: { flexDirection: 'row', alignItems: 'center', gap: 4, minHeight: layout.touch, paddingHorizontal: 4 },
  earnings: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md, padding: sys.space.md, borderRadius: 16,
    backgroundColor: sys.color.surface, borderWidth: ruleWidth, borderColor: sys.color.line },
  serviceWhere: { flexDirection: 'row', alignItems: 'flex-start', gap: sys.space.sm, marginTop: 2 },
  face: { alignItems: 'center', justifyContent: 'center' },
  cardCopy: { flex: 1, minWidth: 0, gap: sys.space.xs },
  rating: { gap: sys.space.md },
  skillsRow: { minHeight: layout.rowMin },
  skillsCopy: { minWidth: 0, gap: sys.space.sm },
  services: { gap: 0 },
  serviceRow: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md, paddingVertical: 12, minHeight: 64,
    borderBottomWidth: ruleWidth, borderBottomColor: sys.color.line },
  serviceCopy: { flex: 1, minWidth: 0, gap: 4 },
  serviceMeta: { flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', gap: 6 },
  serviceMetaText: { flexShrink: 1 },
  serviceFacts: { gap: sys.space.sm },
  edit: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center', alignSelf: 'flex-start' },
  group: { gap: layout.group },
  disclosure: { minHeight: layout.touch, justifyContent: 'center', alignSelf: 'flex-start' },
});
