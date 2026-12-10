import { WorkerAiTopicEntry } from '../../../ui/workerProfile/WorkerAiTopicEntry';

/**
 * Profil › Lokacija. N-15 (WI-20): the work area and its approximate point are changed only in the JA MOGU conversation
 * and saved by its confirmed review (`rpc_save_worker_ai_review`). Every old link to this route opens that conversation;
 * the earlier direct point editor (rpc_save_worker_location, closed for authenticated on DEV) was unreachable and is removed.
 */
export default function PodrucjeRada() {
  return <WorkerAiTopicEntry part="area" />;
}
