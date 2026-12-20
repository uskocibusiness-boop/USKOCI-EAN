// Standalone web handler. Requires only a publishable key. No operator,
// admin, mail or database credentials are accepted from the browser.
const ROOT = '/prava/'
const REQUIRED = ['code','verify','rpc','logout']
const STATIC = new Map([
  ['portal.mjs','text/javascript; charset=utf-8'], ['labels.mjs','text/javascript; charset=utf-8'],
  ['portal.css','text/css; charset=utf-8'], ['logo.png','image/png'], ['symbol.png','image/png'],
])
const SCREEN = ['','brisanje','podrska','prigovor','privatnost','predmeti']
const BASE_HEADERS = {
  'Content-Security-Policy': "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; connect-src 'self'; base-uri 'none'; object-src 'none'; frame-ancestors 'none'; form-action 'none'",
  'Cache-Control': 'private, no-store',
  'Cross-Origin-Opener-Policy': 'same-origin',
  'Cross-Origin-Resource-Policy': 'same-origin',
  'Referrer-Policy': 'no-referrer',
  'Permissions-Policy': 'camera=(),microphone=(),geolocation=(),payment=()',
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
}
const EMAIL = /^[^\s@<>?&#:"'/\\]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,63}$/u
const validEmail = value => typeof value === 'string' && value.length <= 254 && EMAIL.test(value)
const tokenShape = /^[a-zA-Z0-9_-]{10,2048}\.[a-zA-Z0-9_-]{10,8192}\.[a-zA-Z0-9_-]{10,2048}$/
const response = (status, body = {code:'UNAVAILABLE'}) => new Response(JSON.stringify(body), {
  status, headers:{...BASE_HEADERS,'Content-Type':'application/json; charset=utf-8'},
})
const neutral = () => response(202,{status:'CHECK_EMAIL'})
const fields = (v,names) => v && Object.getPrototypeOf(v) === Object.prototype &&
  Object.keys(v).length === names.length && names.every(n => Object.hasOwn(v,n))

function approved(env, origin) {
  const local = env.MODE === 'local'
  if (env.PORTAL_ORIGIN !== origin.origin || !validEmail(env.CONTACT) ||
    !/^sb_publishable_[A-Za-z0-9_-]{12,200}$/.test(env.PUBLISHABLE_KEY) ||
    !env.AUTH_LIMIT?.limit || !env.CODE_LIMIT?.limit) return false
  if (local) {
    if (origin.protocol !== 'http:' || origin.hostname !== '127.0.0.1' ||
      env.SUPABASE_ORIGIN !== 'http://127.0.0.1:57521' || !env.CONTACT.endsWith('@uskoci.test')) return false
  } else if (env.MODE !== 'reviewed' || origin.protocol !== 'https:' ||
    !/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(env.SUPABASE_ORIGIN)) return false
  return true
}

function publicNotice(env, locale) {
  if (!/^(sr-Latn|sr-Cyrl|hr|bs|sl|sq|mk|en)$/.test(locale)) return
  const notice = env.NOTICES?.[locale]
  if (!notice || typeof notice.summary !== 'string' || !notice.summary.trim() || [...notice.summary].length > 640 ||
    typeof notice.version !== 'string' || !/^[a-zA-Z0-9._-]{1,64}$/.test(notice.version) ||
    (env.MODE !== 'local' && notice.version === 'trial.1') || typeof notice.path !== 'string' ||
    !/^\/legal\/[a-zA-Z0-9_-]+(?:\.[a-zA-Z0-9_-]+)*$/.test(notice.path)) return
  return { summary:notice.summary,version:notice.version,path:notice.path }
}

async function allowed(binding,key) {
  const digest = await crypto.subtle.digest('SHA-256',new TextEncoder().encode(key))
  const id = Array.from(new Uint8Array(digest),b => b.toString(16).padStart(2,'0')).join('')
  return (await binding.limit({key:id}))?.success === true
}

// Bound both declared and streamed sizes, including chunked requests.
async function input(request) {
  if (Number(request.headers.get('content-length')) > 16384 || !request.body) return
  const reader = request.body.getReader()
  const content = new Uint8Array(16384)
  let size = 0
  while (true) {
    const part = await reader.read()
    if (part.done) break
    if (part.value.byteLength > content.length-size) {
      await reader.cancel()
      return
    }
    content.set(part.value,size)
    size += part.value.byteLength
  }
  try { return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(content.subarray(0,size))) }
  catch { return }
}

// Raw REST equivalents of the Supabase Auth OTP and PostgREST RPC calls.
// No request body, token, response details or personal data are logged.
async function upstream(env,path,body,token) {
  const headers = {'Content-Type':'application/json',apikey:env.PUBLISHABLE_KEY}
  if (token) headers.Authorization = 'Bearer '+token
  return fetch(env.SUPABASE_ORIGIN+path, {
    method:'POST',headers,body:JSON.stringify(body),redirect:'error',
    signal:AbortSignal.timeout(12500),
  })
}

async function revoke(env,token) {
  if (token) {
    try { await upstream(env,'/auth/v1/logout?scope=local',{},token) } catch {}
  }
}
const messageCodes = new Set(['SESSION_EXPIRED','ACTIVE_AGREEMENTS','UNAVAILABLE','STALE',
  'INVALID_INPUT','REQUEST_REUSED','CONFIRM_REQUIRED','TOO_FAST','ACCOUNT_CHANGED','ACCOUNT_REQUIRED'])

async function handle(request,env) {
  const url = new URL(request.url)
  if (!url.pathname.startsWith(ROOT) || url.username || url.password || url.search ||
    env.PORTAL_ORIGIN !== url.origin) return response(404)
  const path = url.pathname.slice(ROOT.length)
  const ready = approved(env,url)
  if (request.method === 'GET') {
    if (path === 'info') {
      if (!ready) return response(503)
      const languages = {}
      for (const language of ['sr-Latn','sr-Cyrl','bs','hr','sl','mk','sq','en']) {
        const notice = publicNotice(env,language)
        if (notice) languages[language] = notice
      }
      return response(200,{contact:env.CONTACT,languages,trial:env.MODE==='local'})
    }
    const page = SCREEN.includes(path)
    if (!page && !STATIC.has(path)) return response(404)
    const source = new URL(ROOT+(page?'page.html':path),url.origin)
    const asset = await env.ASSETS.fetch(new Request(source))
    if (asset.status !== 200) return response(404)
    const content = page ? (await asset.text()).replace('<!--manual-contact-->',
      ready ? '<p>'+env.CONTACT+'</p>' : '') : asset.body
    return new Response(content,{headers:{ ...BASE_HEADERS,
      'Content-Type': page ? 'text/html; charset=utf-8' : STATIC.get(path),
    }})
  }
  if (request.method!=='POST' || !REQUIRED.includes(path)) return response(404)
  if (!ready) return response(503)
  if (request.headers.get('Origin') !== url.origin ||
    !['same-origin',null].includes(request.headers.get('Sec-Fetch-Site')) ||
    !/^application\/json(?:;\s*charset=utf-8)?$/i.test(request.headers.get('Content-Type')??'')) return response(403)
  const body = await input(request)
  if (!body) return response(400,{code:'INVALID_INPUT'})
  if (path === 'code' || path === 'verify') {
    const sending = path === 'code'
    const list = sending ? ['email','language','version'] : ['email','token']
    if (!fields(body,list) || !validEmail(body.email)) return response(400,{code:'INVALID_INPUT'})
    const email = body.email.toLowerCase()
    const ip = env.MODE === 'local' ? 'local' : request.headers.get('CF-Connecting-IP')
    if (!ip) return response(503)
    if (sending) {
      const notice = publicNotice(env,body.language)
      if (!notice || notice.version !== body.version) return response(409,{code:'NOTICE_CHANGED'})
      const start = Date.now()
      try {
        if (await allowed(env.AUTH_LIMIT,'code:'+ip) && await allowed(env.CODE_LIMIT,'mail:'+email)) {
          await upstream(env,'/auth/v1/otp',{email,create_user:false})
        }
      } catch {}
      // Identical status and body for absent accounts, throttling and mail
      // failures. The public response never passes upstream error messages.
      await new Promise(resolve => setTimeout(resolve,Math.max(0,900-(Date.now()-start))))
      return neutral()
    }
    if (typeof body.token!=='string' || !/^\d{6}$/.test(body.token) ||
      !await allowed(env.AUTH_LIMIT,'verify:'+ip) || !await allowed(env.AUTH_LIMIT,'email:'+email)) {
      return response(400,{code:'BAD_CODE'})
    }
    const result = await upstream(env,'/auth/v1/verify',{email,token:body.token,type:'email'})
    if (!result.ok) return response(400,{code:'BAD_CODE'})
    const verified = await result.json()
    const token = verified.access_token
    if (!tokenShape.test(token)) return response(400,{code:'BAD_CODE'})
    try {
      if (verified.user?.email?.toLowerCase() !== email) throw new Error()
      const check = await upstream(env,'/rest/v1/rpc/uskoci_rights',{op:'status',body:{},request_id:null},token)
      if (!check.ok) throw new Error()
      const state = (await check.json()).status
      if (state === 'AVAILABLE') return response(200,{token})
      if (state === 'CLOSING') { await revoke(env,token); return response(200,{closing:true}) }
    } catch {}
    await revoke(env,token)
    return response(403,{code:'UNAVAILABLE'})
  }

  const auth = request.headers.get('Authorization') ?? ''
  if (!auth.startsWith('Bearer ') || !tokenShape.test(auth.slice(7))) return response(401,{code:'SESSION_EXPIRED'})
  const token = auth.slice(7)
  if (path === 'logout') { await revoke(env,token); return response(200,{ok:true}) }
  if (!fields(body,['op','body','request_id']) ||
    !['inbox','read','create','reply','appeal','close','status'].includes(body.op)) return response(400,{code:'INVALID_INPUT'})
  const raw = await upstream(env,'/rest/v1/rpc/uskoci_rights',body,token)
  const data = await raw.json()
  if (!raw.ok) {
    const known = data?.code === 'P0001' && messageCodes.has(data?.message)
    const code = raw.status === 401 ? 'SESSION_EXPIRED' : known ? data.message : 'UNAVAILABLE'
    return response(raw.status >= 500 ? 503 : 400,{code})
  }
  return response(200,data)
}

export default {
  async fetch(request,env) {
    try { return await handle(request,env) }
    catch { return response(503,{code:'UNAVAILABLE'}) }
  },
}
