import { WorkerAiTopicEntry } from '../../../ui/workerProfile/WorkerAiTopicEntry';

// A submitted application never grants a new service or provider declaration.
// Existing links open the same owned JA MOGU conversation; nothing is sent,
// inferred or saved automatically.
export default function UslugaIzPrijave() {
  return <WorkerAiTopicEntry part="skills" />;
}
