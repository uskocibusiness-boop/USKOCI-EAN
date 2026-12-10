import { useEffect, useRef, useState } from 'react';
import type { PrilikaProjekcija, DogovorProjekcija } from '../../../contracts/projections';
import type { Izvor } from '../../../data/ports';
import type { TaskRelation } from '../../../data/taskRelation';
import { sesijaSada } from '../../../store/sesija';
import { overlappingAgreementTitle, type TaskFitContext } from './taskFit';
import { useSyncRef } from '../../../hooks/useSyncRef';
import { attempt } from '../../../lib/settle';

/**
 * An accepted Dogovor can overlap an exact task window. This optional hint reads only for that window;
 * a failed or retired read is omitted, and never delays the task itself.
 */
export function useTaskFit({ prilika, relation, izvor, accountId, accountRevision }: {
  prilika: PrilikaProjekcija | null; relation: TaskRelation; izvor: Pick<Izvor, 'mojiDogovori'>; accountId: string | undefined; accountRevision: number;
}): TaskFitContext | undefined {
  const [read, setRead] = useState<{ key: string; fit: TaskFitContext } | null>(null);
  const key = prilika && accountId && relation.kind === 'NONE' && prilika.primaNovePrijave !== false
    && prilika.schedule?.kind === 'FIXED_WINDOW' && prilika.schedule.startsAt && prilika.schedule.endsAt ? JSON.stringify([
    accountId, accountRevision, prilika.id, prilika.revision,
    prilika.schedule?.kind, prilika.schedule?.startsAt, prilika.schedule?.endsAt,
  ]) : null;
  const live = useRef({ prilika, izvor, key }); useSyncRef(live, { prilika, izvor, key });
  useEffect(() => {
    // The returned key hides old results immediately when the task changes.
    const task = live.current.prilika;
    if (!key || !accountId || !task) return;
    let alive = true;
    const controller = new AbortController();
    const same = () => alive && live.current.key === key && sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision;
    const agreements = async (): Promise<readonly DogovorProjekcija[] | null> => {
      const read = await attempt(async () => typeof live.current.izvor.mojiDogovori === 'function' ? await live.current.izvor.mojiDogovori({ includeRatings: false, scope: 'ACTIVE', signal: controller.signal }) : null);
      return read.threw ? null : read.value;
    };
    void agreements().then(held => {
      if (!same()) return;
      const overlapTitle = held ? overlappingAgreementTitle(task.schedule, held) : null;
      setRead(overlapTitle ? { key, fit: { overlapTitle } } : null);
    });
    return () => { alive = false; controller.abort(); };
  }, [key, accountId, accountRevision]);
  return read && read.key === key ? read.fit : undefined;
}
