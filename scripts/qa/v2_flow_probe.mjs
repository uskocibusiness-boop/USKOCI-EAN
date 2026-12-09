// DEV-only V2 flow probe: the same RPCs and arguments as the app after an AI conversation.
// WORKER: prepare signed review -> save. NEED: prepare signed review -> accept -> evaluate -> publish.
// Usage: QA_KEY=... QA_EMAIL=... QA_PASSWORD=... node scripts/qa/v2_flow_probe.mjs WORKER|NEED <conversationId> [out.json]
// Credentials are never stored in the repository.
import { randomUUID } from 'node:crypto';
import { writeFileSync } from 'node:fs';

const DEV = 'https://leqcwgzvjsxugfgzdmth.supabase.co';
const [purpose, conversationId, out] = process.argv.slice(2);
const key = process.env.QA_KEY;
if (!key || !process.env.QA_EMAIL || !process.env.QA_PASSWORD || !['WORKER', 'NEED'].includes(purpose) || !conversationId)
  throw new Error('usage: QA_KEY/QA_EMAIL/QA_PASSWORD node v2_flow_probe.mjs WORKER|NEED <conversationId> [out.json]');
const json = async (path, body, token) => {
  const started = performance.now();
  const response = await fetch(DEV + path, { method: 'POST', headers: { apikey: key, 'Content-Type': 'application/json',
    ...(token ? { Authorization: 'Bearer ' + token } : {}) }, body: JSON.stringify(body) });
  const text = await response.text();
  let data; try { data = JSON.parse(text); } catch { data = text; }
  return { status: response.status, ms: Math.round(performance.now() - started), data };
};
const login = await json('/auth/v1/token?grant_type=password', { email: process.env.QA_EMAIL, password: process.env.QA_PASSWORD });
const token = login.data.access_token;
const rpc = (name, args) => json('/rest/v1/rpc/' + name, args, token);
const steps = [];
const step = (name, result) => { steps.push({ name, status: result.status, ms: result.ms, data: result.data });
  console.log(name, result.status, result.ms + 'ms', typeof result.data === 'object' ? JSON.stringify(result.data).slice(0, 260) : String(result.data).slice(0, 260)); return result; };

if (purpose === 'WORKER') {
  const read = step('rpc_read_worker_ai_taxonomy', await rpc('rpc_read_worker_ai_taxonomy', { p_conversation_id: conversationId }));
  const revision = read.data?.revision;
  const prepared = step('rpc_prepare_worker_ai_review_taxonomy', await rpc('rpc_prepare_worker_ai_review_taxonomy',
    { p_conversation_id: conversationId, p_expected_revision: revision, p_activate: true }));
  const review = prepared.data?.review ?? prepared.data;
  if (prepared.status === 200 && review?.reviewId)
    step('rpc_save_worker_ai_review', await rpc('rpc_save_worker_ai_review', { p_review_id: review.reviewId,
      p_displayed_digest: review.displayedContentDigest, p_client_request_id: randomUUID() }));
} else {
  const prepared = step('rpc_prepare_ai_task_review_taxonomy', await rpc('rpc_prepare_ai_task_review_taxonomy',
    { p_conversation_id: conversationId, p_response_deadline: null, p_location: null }));
  const review = prepared.data?.review ?? prepared.data;
  if (prepared.status === 200 && review?.reviewId) {
    const requestId = randomUUID();
    const accepted = step('rpc_accept_ai_task_review', await rpc('rpc_accept_ai_task_review', { p_review_id: review.reviewId,
      p_displayed_content_digest: review.displayedContentDigest, p_client_request_id: requestId }));
    if (accepted.status === 200) {
      // Same request as aiTaskReviewClientService: the accepted command's Need, revision and review.
      const command = accepted.data;
      step('uskoci-publication-evaluate', await json('/functions/v1/uskoci-publication-evaluate',
        { needId: command.needId, expectedRevision: command.needRevision, acceptedReviewId: command.reviewId }, token));
      step('rpc_publish_accepted_ai_task_review', await rpc('rpc_publish_accepted_ai_task_review',
        { p_review_id: command.reviewId, p_client_request_id: command.clientRequestId }));
    }
  }
}
await fetch(DEV + '/auth/v1/logout?scope=local', { method: 'POST', headers: { apikey: key, Authorization: 'Bearer ' + token } });
if (out) writeFileSync(out, JSON.stringify({ purpose, conversationId, steps }, null, 1));
