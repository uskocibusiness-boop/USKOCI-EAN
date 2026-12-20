import { authorizeAccount } from './account-action.ts'

export type MessageIntent = { userId:string; threadId:string; active:()=>boolean }
type Session = Parameters<typeof authorizeAccount>[0]
type Params = { op:'messages.send'; body:Record<string,unknown>; request_id:string }
type Reply = { status:number; error:{code:string;message:string}|null; data:unknown }
type Request<T> = PromiseLike<T> & { setHeader(name:string,value:string):unknown }

const sleep = (ms:number) => new Promise<void>(resolve=>setTimeout(resolve,ms))

// Only the PostgREST pool timeout is known to precede SQL. Keep the exact
// message, attachment reference, quote and request ID for both attempts.
export async function sendMessageRpc<T extends Reply>(
  body:Record<string,unknown>, requestId:string, intent:MessageIntent,
  session:()=>Promise<Session>, create:(params:Params)=>Request<T>, pause=sleep,
) {
  if (body.id !== intent.threadId || !intent.userId || !intent.threadId) return
  const params:Params = {op:'messages.send',body:{...body},request_id:requestId}
  const attempt = async (deadline=Infinity) => {
    const active = () => Date.now() <= deadline && intent.active()
    if (!active()) return
    const current = await session().catch(()=>null)
    const request = authorizeAccount(current,{userId:intent.userId,active},()=>create(params))
    if (request) return await request
  }
  const first = await attempt()
  if (first?.status !== 504 || first.error?.code !== 'PGRST003' || !intent.active()) return first
  // A suspended app may wake long after the timer was due. Leave a manual
  // retry with the original ID in that case, or on a lost session.
  const deadline = Date.now()+4000
  await pause(500+Math.floor(Math.random()*1500))
  return (await attempt(deadline)) ?? first
}
