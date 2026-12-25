import { caseStatus,decisionLines,eventTitle,labels,languages,replyTitle } from './labels.mjs'

const root = '/prava/'
const topics = { podrska:'SERVICE',prigovor:'SAFETY',privatnost:'PRIVACY' }
const page = location.pathname.slice(root.length)
const byId = id => document.getElementById(id)
const panel = byId('panel')
const banner = byId('status')
const context = byId('context')
const language = byId('language')
const node = (tag,text,style) => {
  const el = document.createElement(tag)
  if (text !== undefined) el.textContent = text
  if (style) el.className = style
  return el
}
const button = (text,action,style = 'link') => {
  const b = node('button',text,style)
  b.type = 'button'
  b.onclick = () => { if (!busy) action() }
  return b
}
const link = (text,href) => {
  const a = node('a',text)
  a.href = href.startsWith(root) ? href+'#'+lang : href
  return a
}
const line = (...children) => {
  const el = node('div',undefined,'actions')
  el.append(...children)
  return el
}
const choice = (label,description,path,action) => {
  const el = path ? link('',root+path) : button('',action)
  el.className = 'choice'
  const text = node('span')
  text.append(node('strong',label))
  if (description) text.append(node('small',description))
  const arrow = node('span','→')
  arrow.setAttribute('aria-hidden','true')
  el.append(text,arrow)
  return el
}
const field = (form,id,label,type,value='',required=true) => {
  const name = node('label',label)
  name.htmlFor = id
  const input = node(type === 'textarea' ? type : 'input')
  if (type !== 'textarea') input.type = type
  input.id = id
  input.required = required
  input.autocomplete = 'off'
  input.maxLength = type === 'textarea' ? 3000 : 254
  input.value = value
  if (type === 'checkbox') {
    name.className = 'check'
    name.prepend(input)
    form.append(name)
  } else form.append(name,input)
  return input
}
const formFor = submit => {
  const form = node('form')
  form.autocomplete = 'off'
  form.onsubmit = event => {
    event.preventDefault()
    if (!busy) void run(submit)
  }
  return form
}
const submit = (title,id,danger=false) => {
  const b = node('button',title,danger?'danger':null)
  b.type = 'submit'
  b.id = id
  return b
}
function pickLanguage() {
  const chosen = location.hash.slice(1)
  if (Object.hasOwn(languages,chosen)) return chosen
  const locale = navigator.language
  if (locale.startsWith('sr-Cyrl')) return 'sr-Cyrl'
  const short = locale.split('-')[0]
  return Object.hasOwn(languages,short) ? short : 'sr-Latn'
}
let lang = pickLanguage(), t = labels(lang), info
let selected = page, email = '', token = '', awaiting = false, checking = false, done = false
let timer, againTick, againAt = 0, generation = 0, busy = false
let message = '', listing, current, delivered, writeKey, lastPayload, contactTopic = topics[page]
const describe = {
  INVALID_INPUT:'invalid', BAD_CODE:'badCode', ACTIVE_AGREEMENTS:'active', STALE:'stale',
  REQUEST_REUSED:'stale', NOTICE_CHANGED:'stale', TOO_FAST:'slow', SESSION_EXPIRED:'expired',
}
const show = (key,style='error') => {
  banner.textContent = key ? t[key] ?? t.unavailable : ''
  banner.className = style
}
const stamp = at => new Date(at).toLocaleString(lang,{dateStyle:'medium',timeStyle:'short'})
const rpc = (op,body={},request_id=null) => call('rpc',{op,body,request_id})

async function call(endpoint,body) {
  const id = generation
  const headers = { 'Content-Type':'application/json' }
  if (token) headers.Authorization = 'Bearer '+token
  const response = await fetch(root+endpoint,{
    method:body?'POST':'GET',headers,body:body?JSON.stringify(body):undefined,
    signal:AbortSignal.timeout(17000),cache:'no-store',credentials:'omit',redirect:'error',
  })
  const value = await response.json()
  if (id !== generation) throw new Error('SESSION_EXPIRED')
  if (!response.ok) {
    const error = new Error(value.code ?? 'UNAVAILABLE')
    error.known = response.status < 500
    throw error
  }
  return value
}

function reset(reason) {
  const old = token
  clearTimeout(timer)
  clearInterval(againTick)
  generation++
  email = token = message = ''
  awaiting = checking = false
  current = listing = writeKey = lastPayload = delivered = undefined
  selected = page
  contactTopic = topics[page]
  if (old) void fetch(root+'logout',{method:'POST',keepalive:true,credentials:'omit',redirect:'error',
    headers:{Authorization:'Bearer '+old,'Content-Type':'application/json'},body:'{}'}).catch(()=>{})
  render()
  if (reason) show(reason)
}
function finish() {
  done = true
  reset()
}
function updateLocks() {
  language.disabled = !info || busy
  for (const el of document.querySelectorAll('main button, main input, main textarea, main select')) {
    el.disabled = busy || (el.id === 'resend' && Date.now() < againAt)
  }
  panel.setAttribute('aria-busy',String(busy))
}
async function run(action) {
  if (busy) return
  busy = true
  const id = generation
  updateLocks()
  show('loading','success')
  try {
    await action()
    if (id===generation && banner.textContent === t.loading) show()
  } catch(error) {
    if (id !== generation) return
    if (error.message === 'SESSION_EXPIRED') reset('expired')
    else show(describe[error.message] ?? 'unavailable')
  } finally {
    busy = false
    updateLocks()
  }
}
async function requestCode() {
  const notice = info.languages[lang]
  if (!notice) return
  const entered = awaiting ? email : byId('email').value.trim().toLowerCase()
  await call('code',{email:entered,language:lang,version:notice.version})
  email = entered
  awaiting = true
  againAt = Date.now()+60000
  render()
  byId('code')?.focus()
}
async function verify() {
  const code = byId('code')
  const value = code.value.trim()
  code.value = ''
  const answer = await call('verify',{email,token:value})
  if (answer.closing) return finish()
  if (!answer.token) throw new Error('UNAVAILABLE')
  token = answer.token
  awaiting = false
  timer = setTimeout(()=>reset('expired'), 590000)
  render()
  if (selected === 'predmeti') await inbox()
}
async function remove() {
  if (!byId('confirm').checked || byId('repeat').value.trim().toLowerCase() !== email) {
    show('mismatch')
    return
  }
  writeKey ??= crypto.randomUUID()
  try {
    const confirmation = await rpc('close',{confirm:true},writeKey)
    if (confirmation.status !== 'CLOSING' || !confirmation.id) throw new Error('UNAVAILABLE')
    finish()
  } catch (error) {
    if (error.known) {
      writeKey = undefined
      render()
      throw error
    }
    // An interrupted response can still mean success. Read first and never
    // repeat the destructive operation in a background task.
    checking = true
    render()
  }
}
async function status() {
  const result = await rpc('status')
  if (result.status==='CLOSING') return finish()
  if (result.status!=='AVAILABLE') throw new Error('UNAVAILABLE')
  checking = false
  render()
}
async function inbox(before) {
  const result = await rpc('inbox',before?{before}:{})
  listing = [...(before ? listing : []),...result.items]
  listing.more = result.items.length === 20
  current = undefined
  selected = 'predmeti'
  message = ''
  render()
}
function caseAction(item) {
  return item.appealable ? 'appeal' : item.canReply ? 'reply' : undefined
}
function clearUnavailableCase() {
  current = listing = writeKey = lastPayload = undefined
  selected = 'predmeti'
  message = ''
  render()
}
function requireReview(item,next) {
  const action = caseAction(item)
  const draft = action && (!next || action===caseAction(next)) ? message : ''
  current = {id:item.id,review:{action,draft}}
  writeKey = lastPayload = undefined
  message = ''
  render()
}
async function openCase(caseId,before) {
  const prior = current
  if (before && (prior?.id !== caseId || prior.events?.[0]?.position !== before)) throw new Error('STALE')
  let result
  try {
    result = await rpc('read',before?{caseId,before}:{caseId})
  } catch (error) {
    if (current===prior && error.known && error.message==='UNAVAILABLE') clearUnavailableCase()
    throw error
  }
  if (current!==prior) return
  if (result?.id!==caseId || !Number.isSafeInteger(result.version) || result.version<1) {
    clearUnavailableCase()
    throw new Error('UNAVAILABLE')
  }
  // An older page carries the latest permissions but omits the newest events.
  // Require a fresh, explicit read before offering any write on changed data.
  if (before && (result.version!==prior.version || result.status!==prior.status ||
    result.appealable!==prior.appealable || result.canReply!==prior.canReply)) {
    requireReview(prior,result)
    return
  }
  const older = result.events.length===25
  if (before) result.events = [...result.events,...prior.events]
  else {
    const review = prior?.id===caseId && prior.review
    message = review && review.action===caseAction(result) ? review.draft : ''
    writeKey = lastPayload = undefined
  }
  current = {...result,older}
  selected = 'predmeti'
  render()
}
async function send() {
  const op = current ? caseAction(current) : 'create'
  if (!op || (!current && selected==='predmeti')) return
  const text = message.trim()
  if (!text || (op!=='reply' && [...text].length<5)) { show('invalid'); return }
  const body = current ? {caseId:current.id,version:current.version,text} : {topic:contactTopic,text}
  const fingerprint = JSON.stringify([op,body])
  if (!writeKey || lastPayload !== fingerprint) writeKey = crypto.randomUUID()
  lastPayload = fingerprint
  const prior = current
  let accepted
  try {
    accepted = await rpc(op,body,writeKey)
  } catch (error) {
    if (prior && current===prior && error.known) {
      if (error.message==='STALE') requireReview(prior)
      else if (error.message==='UNAVAILABLE') clearUnavailableCase()
    }
    throw error
  }
  if (current!==prior) return
  writeKey = lastPayload = undefined
  message = ''
  delivered = accepted
  render()
}

function selectTopic(next) {
  if (next===selected && next!=='predmeti') return
  selected = next
  contactTopic = topics[next]
  writeKey = lastPayload = current = delivered = undefined
  message = ''
  if (next==='predmeti') void run(()=>inbox())
  render()
}

function intro() {
  panel.append(node('p',t.verify))
  const notice = info.languages[lang]
  if (!notice) { show('unavailable'); return }
  panel.append(node('p',notice.summary,'subtle'),link(t.policy+' · '+notice.version,notice.path))
  const form = formFor(requestCode)
  const input = field(form,'email',t.address,'email',email)
  input.autocomplete = 'email'
  input.autocapitalize = 'none'
  input.spellcheck = false
  form.append(line(submit(t.send,'send')))
  panel.append(form)
}
function codeForm() {
  panel.append(node('p',t.sent),node('p',email,'subtle'))
  const form = formFor(verify)
  const code = field(form,'code',t.code,'text')
  code.maxLength = 6
  code.pattern = '[0-9]{6}'
  code.inputMode = 'numeric'
  code.autocomplete = 'one-time-code'
  const resend = button(t.again,()=>void run(requestCode))
  resend.id = 'resend'
  const refresh = () => {
    const remaining = Math.max(0,Math.ceil((againAt-Date.now())/1000))
    resend.textContent = t.again + (remaining?' · '+remaining+' s':'')
    resend.disabled = busy || remaining>0
    if (!remaining) clearInterval(againTick)
  }
  refresh()
  againTick = setInterval(refresh,1000)
  form.append(line(submit(t.continue,'verify'),resend),
    line(button(t.change,()=>{awaiting=false;email='';render()})))
  panel.append(form)
}

function deletion() {
  if (checking) {
    panel.append(node('p',t.uncertain,'notice'),button(t.check,()=>void run(status),'primary'))
    return
  }
  const form = formFor(remove)
  const repeated = field(form,'repeat',t.match,'email')
  repeated.spellcheck = false
  repeated.autocapitalize = 'none'
  field(form,'confirm',t.consent,'checkbox')
  form.append(line(submit(t.delete,'remove',true),button(t.cancel,()=>reset())))
  panel.append(form,line(button(t.podrska,()=>selectTopic('podrska'))))
}
function compose() {
  const form = formFor(send)
  const action = current ? caseAction(current) : 'sendRequest'
  if (!current) {
    panel.append(node('p',t[selected==='privatnost'?'personal':selected==='prigovor'?'report':'help']))
    if (selected==='podrska') {
      const name = node('label',t.topic)
      name.htmlFor = 'topic'
      const select = node('select')
      select.id = name.htmlFor
      for (const key of ['SERVICE','TECHNICAL','SAFETY','PRIVACY']) select.add(new Option(t[key],key))
      select.value = contactTopic
      select.onchange = () => {contactTopic=select.value}
      form.append(name,select)
    }
  }
  const area = field(form,'text',action==='appeal'?t.reason:t.message,'textarea',message)
  area.minLength = action==='reply'?1:5
  area.oninput = () => {message=area.value}
  form.append(line(submit(action==='reply'?replyTitle(current,t):t[action],'submit-message')))
  panel.append(form)
}
function cases() {
  if (!listing) {
    panel.append(button(t.retry,()=>void run(()=>inbox())))
    return
  }
  panel.append(node('p',listing.length?t.letter:t.empty))
  for (const item of listing) {
    panel.append(choice(t[item.topic]??t.podrska,item.number+' · '+caseStatus(item,t)+' · '+stamp(item.at),
      null,()=>void run(()=>openCase(item.id))))
  }
  if (listing.more) {
    panel.append(button(t.older,()=>void run(()=>inbox(listing.at(-1).id))))
  }
}
function detail() {
  if (current.review) {
    const id = current.id
    panel.append(node('p',t.stale,'notice'),button(t.retry,()=>void run(()=>openCase(id))))
    return
  }
  panel.append(node('p',t[current.topic]??t.podrska),node('p',caseStatus(current,t),'subtle'))
  for (const text of decisionLines(current.notice,t)) panel.append(node('p',text))
  if (current.older) {
    panel.append(button(t.older,()=>void run(()=>openCase(current.id,current.events[0].position))))
  }
  for (const entry of current.events) {
    const event = node('article',undefined,entry.role==='AGENT'?'agent':undefined)
    const title=eventTitle(current,entry,t)
    event.append(node('small',t[entry.role]+' · '+stamp(entry.at)))
    if (title) event.append(node('strong',title))
    if (entry.text) event.append(node('p',entry.text))
    panel.append(event)
  }
  if (current.canReply || current.appealable) compose()
}

function contacts() {
  const box = byId('contact')
  box.hidden = !info
  if (!info) return
  const contact = node('p')
  contact.append(t.write+' ',link(info.contact,'mailto:'+info.contact))
  box.replaceChildren(node('h2',t.contact),contact,node('p',t.safe,'subtle'))
}
function render() {
  clearInterval(againTick)
  t = labels(lang)
  language.value = lang
  language.setAttribute('aria-label',t.language)
  document.documentElement.lang = lang
  byId('home').href = root+'#'+lang
  const title = current?.number && !delivered ? current.number : t[selected]??t.ask
  document.title = (t[selected]??t.home)+' · USKOČI'
  byId('title').textContent = title
  byId('title').focus({preventScroll:true})
  panel.replaceChildren()
  context.replaceChildren()
  context.hidden = !selected
  show()
  if (selected) context.append(link('← '+t.choose,root))
  if (token) context.append(button(t.logout,()=>reset()))
  contacts()
  const trial = byId('trial')
  trial.hidden = !info?.trial
  trial.textContent = t.local
  const notice = info?.languages[lang]
  const footer = byId('footer')
  footer.replaceChildren(node('span','USKOČI'))
  if (notice) footer.append(link(t.policy,notice.path))
  if (!info) {show('unavailable');panel.append(button(t.retry,()=>location.reload()));return}
  if (done) {
    panel.append(node('p',t.received,'notice'),node('p',t.hold))
  } else if (!selected) {
    for (const path of ['brisanje','privatnost','prigovor','podrska','predmeti']) panel.append(choice(t[path],null,path))
  } else {
    if (selected==='brisanje' && !awaiting) {
      panel.append(node('h2',t.info),node('p',t.effect),node('p',t.hold,'subtle'))
    }
    if (!token) {
      if (awaiting) codeForm()
      else intro()
    } else {
      panel.append(node('p',t.signed+' · '+email,'subtle'),node('p',t.session,'subtle'))
      if (delivered) {
        panel.append(node('p',t.requested,'notice'))
        const id = delivered.id
        panel.append(line(button(delivered.number,()=>{delivered=undefined;void run(()=>openCase(id))})))
      } else if (selected==='brisanje') deletion()
      else if (current) detail()
      else if (selected==='predmeti') cases()
      else compose()
      if (!checking && (selected!=='predmeti'||current||delivered)) {
        panel.append(line(button(t.predmeti,()=>selectTopic('predmeti'))))
      }
    }
  }
  updateLocks()
  window.scrollTo(0,0)
}

language.replaceChildren()
for (const [code,name] of Object.entries(languages)) {
  language.add(new Option(name,code))
}
language.onchange = () => {
  lang = language.value
  history.replaceState(null,'','#'+lang)
  if (!token && awaiting && !info.languages[lang]) {awaiting=false;email=''}
  render()
}
window.addEventListener('pagehide',()=>reset())
window.addEventListener('pageshow',ev=>{if(ev.persisted) reset()})
void run(async()=>{
  try { info = await call('info') }
  finally {render()}
})
