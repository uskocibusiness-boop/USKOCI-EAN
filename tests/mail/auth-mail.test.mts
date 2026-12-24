import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { authMailActions, isAuthMailAction, renderAuthMail, nativeMail } from '../../scripts/mail/templates.ts'
import { languages } from '../../supabase/functions/_shared/region/markets.ts'

// Deliberately synthetic, including a leading zero. No account or email service.
const token = '012345'
const input = { language:'sr-Latn', action:'signup' as const, token }
const mark = 'https://uskoci.rs/brand/apple_touch_icon_180.png'
const read = (name:string) => readFileSync(new URL('../../'+name, import.meta.url),'utf8').replaceAll('\r\n','\n')

function visible(html:string) {
  // A text-only reader or blocked image must not lose any instruction.
  return html.replace(/<head>[\s\S]*?<\/head>|<div aria-hidden="true"[^>]*>[\s\S]*?<\/div>/g,'')
    .replace(/<!--[\s\S]*?-->|<[^>]+>/g,' ').replace(/\s+/g,' ').trim()
}

test('each language covers all six actions with one copyable code, including leading zeroes', () => {
  assert.deepEqual([...authMailActions].sort(),['email_change','invite','magiclink','reauthentication','recovery','signup'])
  assert.equal(languages.length,8)
  for (const language of languages) {
    const subjects = new Set<string>()
    for (const action of authMailActions) {
      assert.equal(isAuthMailAction(action),true)
      const { subject,html,text } = renderAuthMail({ action,language,token })
      const label = language+' '+action
      const content = visible(html)
      subjects.add(subject)
      assert.ok(subject.includes('USKOČI') && !subject.includes(token),label)
      assert.doesNotMatch(subject,/[\r\n<>]/)
      assert.ok(html.includes('<html lang="'+language+'" dir="ltr">'),label)
      assert.equal(html.match(/<h1\b/g)?.length,1,label)
      assert.ok(html.includes('<strong>'+token+'</strong>'),label)
      assert.equal(html.split(token).length,2,label)
      assert.equal(text.split(token).length,2,label)
      assert.equal(text.match(/^([0-9]{6})$/m)?.[1],token,label)
      assert.equal(content.match(/\b([0-9]{6})\b/u)?.[1],token,label)
      assert.ok(content.includes('10 ') && text.includes('10 '),label)
      assert.ok(text.startsWith(subject+'\n\n'),label)
      for (const line of text.split('\n').slice(1).filter(Boolean)) assert.ok(content.includes(line),label+' '+line)
      assert.ok(content.includes('USKOČI'),label)
      assert.ok(html.split('<body')[0]!.indexOf(token)<0,label)
      assert.ok(!html.split('</div>')[0]!.includes(token),label)
      if (action==='recovery') assert.match(subject,/lozink|лозинк|gesla|fjalëkalim|password/iu)
      if (language==='sr-Cyrl' || language==='mk') assert.match(subject,/[а-я]/iu)
    }
    assert.equal(subjects.size,6,language)
  }
})

test('only Auth can set the signup link, with no personalized assets or untrusted destinations', () => {
  for (const action of authMailActions) {
    const untrusted = { ...input, action, language:'"><img src=broken>', email:'private-address',
      name:'recipient-name', redirect_to:'untrusted-redirect', token_hash:'sensitive-hash' }
    const message = renderAuthMail(untrusted)
    const combined = [message.subject,message.html,message.text].join('\n')
    assert.doesNotMatch(combined,/broken|private-address|recipient-name|untrusted-redirect|sensitive-hash/)
    assert.deepEqual(message,renderAuthMail({ ...input,action }))
    assert.deepEqual(message.html.match(/https?:\/\/[^"'\s]+/g),[mark])
    assert.equal(message.html.match(/<img\b/g)?.length,1)
    assert.match(message.html,/<img [^>]*alt="" role="presentation" referrerpolicy="no-referrer"/)
    assert.deepEqual(message.html.match(/href="[^"]*"/g) ?? [], action === 'signup' ? ['href="{{ .ConfirmationURL }}"'] : [])
    assert.doesNotMatch(message.html,/<(?:script|form|input|link|iframe|svg|object|video)\b|\bon\w+=|url\(|@import|data:|mailto:|javascript:/i)
    assert.doesNotMatch(message.text,/<[^>]*>|https?:|@/)
    assert.match(message.html,/prefers-color-scheme:dark/)
    assert.equal(message.html.match(/<table /g)?.length,message.html.match(/<table role="presentation"/g)?.length)
  }
})

test('the language resolver honors regional tags and the content of a code is never interpolated on failure', () => {
  for (const [tag,language] of [['sr_Cyrl_RS','sr-Cyrl'],['HR-hr','hr'],['mk-MK','mk'],['sq-AL','sq'],['unsupported','sr-Latn']] as const) {
    assert.deepEqual(renderAuthMail({ ...input, language:tag }),renderAuthMail({ ...input,language }))
  }
  const fail = (value:unknown) => assert.throws(() => renderAuthMail(value as typeof input),{ message:'INVALID_AUTH_MAIL' })
  for (const bad of ['12345','1234567','00000\n','123456\n',' 12345','123 45','١٢٣٤٥٦','１２３４５６','<b>123456</b>','{{ .Token }}',123456,null,undefined,{}])
    fail({ ...input,token:bad })
  for (const action of ['email','password_changed','__proto__','constructor',null,undefined,{}]) {
    assert.equal(isAuthMailAction(action),false)
    fail({ ...input,action })
  }
  fail(null)
})

test('local Supabase templates and client-compatible code length and expiry stay aligned with the renderer', () => {
  const config = read('supabase/config.toml')
  assert.match(config,/^otp_length\s*=\s*6$/m)
  assert.match(config,/^otp_expiry\s*=\s*600$/m)
  const templates = nativeMail()
  assert.deepEqual(Object.keys(templates).sort(),['confirmation','email_change','email_changed_notification',
    'invite','magic_link','password_changed_notification','reauthentication','recovery'])
  for (const [name, values] of Object.entries(templates)) {
    const isNotice = name.endsWith('_notification')
    const addresses = visible(values.html).match(/[a-z]+@uskoci\.rs/g) ?? []
    assert.deepEqual(addresses, isNotice ? languages.map(() => 'podrska@uskoci.rs') : [], name)
    assert.doesNotMatch(values.html, /mailto:/i)
    assert.equal(values.html.match(/{{ \.Token }}/g)?.length??0, isNotice ? 0 : 1)
    assert.equal(values.html.includes('class="digits ink"'), !isNotice)
    assert.ok(values.html.includes(mark))
    assert.doesNotMatch(values.subject, /\.Token|\r|\n/)
    assert.deepEqual(values.html.match(/href="[^"]*"/g) ?? [], name === 'confirmation' ? ['href="{{ .ConfirmationURL }}"'] : [])
    for (const content of [values.html.replace('href="{{ .ConfirmationURL }}"',''), values.subject]) {
      assert.doesNotMatch(content, /ConfirmationURL|\.TokenHash|\.Email|\.User\b|\.RedirectTo|\.SiteURL/)
      assert.doesNotMatch(content, /{{\s*\.(?:Data|Language)/)
      assert.equal(content.match(/{{ if /g)?.length,content.match(/{{ end }}/g)?.length)
    }
  }
})
