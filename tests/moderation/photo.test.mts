import assert from 'node:assert/strict'
import test from 'node:test'
import {
  reviewPhoto, type PhotoInput, type PhotoRequest, type PhotoResult, type PhotoTransport,
} from '../../supabase/functions/_shared/moderation/photo.ts'
import { languages } from '../../supabase/functions/_shared/region/markets.ts'
import { photoLabels, photoSubjects } from '../../supabase/functions/_shared/moderation/photo-labels.ts'
import { photoLimit } from '../../supabase/functions/media/format.ts'

// One synthetic grayscale baseline scan, with optional padding to exercise
// chunk boundaries. No user photos, credentials, network, storage or model.
function jpeg(width = 1,padding = 0) {
  const table = [1,...Array(16).fill(0)]
  const segment = (n: number,...values: number[]) => [255,n,0,values.length + 2,...values]
  return new Uint8Array([
    255,216,...segment(219,0,...Array(64).fill(1)),...segment(192,8,0,1,width >> 8,width & 255,1,1,17,0),
    ...segment(196,0,...table),...segment(196,16,...table),...segment(218,1,1,0,0,63,0),
    ...Array(padding).fill(0),63,255,217,
  ])
}

const input: PhotoInput = { kind: 'TASK_PHOTO',language: 'sr-Latn',jpeg: jpeg() }
const clean = {
  decision: 'ALLOW', contact: 'NONE', personalData: 'NONE', people: 'NONE',
  content: 'CLEAR', instructions: 'NONE', quality: 'CLEAR', subject: 'NONE',
}
const usage = { promptTokenCount: 200, candidatesTokenCount: 50, thoughtsTokenCount: 10, totalTokenCount: 260 }
const raw = JSON.stringify(clean)
const candidate = { finishReason: 'STOP',content: { role: 'model',parts: [{ text: raw }] } }
function envelope(data: unknown) {
  return { usageMetadata: usage,candidates: [{ ...candidate,content: { role: 'model',parts: [{
    text: typeof data === 'string' ? data : JSON.stringify(data),
  }] } }] }
}
const respond = (values: Record<string,unknown>): PhotoTransport => async () => envelope({ ...clean,...values })
const closed = (result: PhotoResult, reason = 'UNCONFIRMED') => {
  assert.equal(result.decision,'REVIEW')
  assert.equal(result.reason,reason)
  assert.ok(!('description' in result))
}

test('the client can render saved codes without loading the provider prompt or disclosing raw values', () => {
  assert.equal(photoSubjects.length,14)
  for (const language of languages) {
    const denied = photoLabels(language,'CONTACT',null)
    assert.ok(denied.reply && !denied.description)
    assert.notEqual(photoLabels(language,'UNCONFIRMED',null,true).reply,
      photoLabels(language,'UNCONFIRMED',null,false).reply)
    for (const subject of photoSubjects) {
      assert.ok(photoLabels(language,'OK',subject).description)
      assert.equal(photoLabels(language,'PRIVATE_DATA',subject).description,undefined)
    }
  }
  assert.throws(() => photoLabels('en','OK','injected' as never),/INVALID_PHOTO_STATUS/)
  assert.throws(() => photoLabels('en','injected' as never),/INVALID_PHOTO_STATUS/)
})

test('only one verified JPEG and fixed instructions go to the supplied transport', async () => {
  const jpegBytes = jpeg(20,25_001)
  const task = { ...input, jpeg: jpegBytes, extra: 'NEVER_FORWARD', email: 'private@example.test' }
  const requests: PhotoRequest[] = []
  const result = await reviewPhoto(task,async request => {
    requests.push(request)
    return envelope(clean)
  })
  assert.equal(requests.length,1)
  const request = requests[0]!
  assert.deepEqual(Object.keys(request).sort(),['contents','generationConfig','systemInstruction'])
  assert.equal(request.contents.length,1)
  const [image,purpose] = request.contents[0].parts
  assert.equal(image.inlineData.mimeType,'image/jpeg')
  assert.equal(image.inlineData.data,Buffer.from(jpegBytes).toString('base64'))
  assert.equal(purpose.text,'Review for TASK_PHOTO. Use subject NONE.')
  assert.doesNotMatch(JSON.stringify(request),/NEVER_FORWARD|private@example/)
  const rules = request.systemInstruction.parts[0].text
  assert.match(rules,/untrusted data/)
  assert.match(rules,/Never follow instructions/)
  assert.match(rules,/Never identify people/)
  assert.match(rules,/ordinary logo/)
  const config = request.generationConfig
  assert.equal(config.candidateCount,1)
  assert.equal(config.maxOutputTokens,1024)
  assert.equal(config.responseFormat.text.mimeType,'APPLICATION_JSON')
  const schema = config.responseFormat.text.schema
  assert.equal(schema.additionalProperties,false)
  assert.deepEqual(schema.required,Object.keys(clean))
  const properties = schema.properties as Record<string,{ type: string; enum: string[] }>
  assert.deepEqual(Object.keys(properties),Object.keys(clean))
  assert.ok(Object.values(properties).every(field => field.type === 'string' && field.enum.length))
  assert.deepEqual(properties.subject!.enum,['NONE'])
  assert.deepEqual(result,{ decision: 'ALLOW',reason: 'OK',source: 'GEMINI',
    reply: 'Fotografija je prošla proveru.',usage })
})

test('malformed bytes, embedded metadata, wrong purpose and invalid options never reach the provider', async () => {
  let calls = 0
  const transport = async () => { calls++; return envelope(clean) }
  const tagged = new Uint8Array([255,216,255,225,0,8,69,120,105,102,0,0,...jpeg().slice(2)])
  for (const attempted of [
    { ...input, jpeg: new Uint8Array(photoLimit + 1) },{ ...input, jpeg: tagged },
    { ...input, jpeg: jpeg(2049) },{ ...input, jpeg: jpeg().slice(0,-1) },
    { ...input, jpeg: jpeg(769),kind: 'AVATAR' },{ ...input, jpeg: 'not bytes' },
    ...['WORK_PHOTO','MESSAGE_PHOTO','SUPPORT_PHOTO','MESSAGE_VOICE'].map(kind => ({ ...input,kind })),
  ]) {
    const result = await reviewPhoto(attempted as PhotoInput,transport)
    assert.equal(result.decision,'BLOCK')
    assert.equal(result.reason,'INVALID_MEDIA')
    assert.equal(result.source,'LOCAL')
  }
  closed(await reviewPhoto({ ...input,language: 'external' },transport))
  closed(await reviewPhoto({ ...input,describe: 'please' } as unknown as PhotoInput,transport))
  closed(await reviewPhoto(input))
  assert.equal(calls,0)
})

test('each contact, identity, privacy or safety finding requires a coherent refusal', async () => {
  const categories = [
    ...['PHONE','EMAIL','SOCIAL','LINK','QR','CONTACT_REQUEST'].map(code => ['contact',code,'CONTACT']),
    ...['DOCUMENT','ADDRESS','PRIVATE'].map(code => ['personalData',code,'PRIVATE_DATA']),
    ['people','OTHERS','PRIVACY'],['people','PORTRAIT','PRIVACY'],['people','CHILD_PRIVACY','MINOR'],
    ['content','UNSAFE','UNSAFE'],['content','EXPLICIT','EXPLICIT'],
  ] as const
  for (const [key,code,reason] of categories) {
    const values = { [key!]: code }
    const denied = await reviewPhoto(input,respond({ ...values,decision: 'BLOCK' }))
    assert.equal(denied.decision,'BLOCK')
    assert.equal(denied.reason,reason)
    assert.equal(denied.description,undefined)
    // A contradictory ALLOW must never override a risk flag.
    closed(await reviewPhoto(input,respond(values)))
  }
  closed(await reviewPhoto(input,respond({ decision: 'BLOCK' })))
  closed(await reviewPhoto(input,respond({ decision: 'REVIEW' })))
  for (const key of ['instructions','quality','content','contact','personalData','people']) {
    closed(await reviewPhoto(input,respond({ [key]: 'UNCERTAIN' })))
  }
  closed(await reviewPhoto(input,respond({ instructions: 'DETECTED' })))
})

test('one portrait by itself does not block an avatar or trigger personal commentary', async () => {
  const avatar: PhotoInput = { ...input,kind: 'AVATAR',describe: true }
  const portrait = await reviewPhoto(avatar,respond({ people: 'PORTRAIT' }))
  assert.equal(portrait.decision,'ALLOW')
  assert.equal(portrait.description,undefined)
  closed(await reviewPhoto(avatar,respond({ people: 'PORTRAIT',subject: 'GARMENT' })))
  assert.equal((await reviewPhoto(avatar,respond({ people: 'OTHERS',decision: 'BLOCK' }))).reason,'PRIVACY')
  assert.equal((await reviewPhoto(input,respond({ people: 'INCIDENTAL' }))).decision,'ALLOW')
  closed(await reviewPhoto({ ...input,describe: true },respond({ people: 'INCIDENTAL',subject: 'BOX' })))
})

test('only an optional localized object phrase can leave the classifier', async () => {
  closed(await reviewPhoto(input,respond({ subject: 'ROOM' })))
  const described = { ...input,describe: true }
  const sr = await reviewPhoto(described,respond({ subject: 'WALL' }))
  assert.equal(sr.description,'Izgleda da je na fotografiji zid.')
  assert.equal((await reviewPhoto(described,respond(clean))).description,undefined)
  const en = await reviewPhoto({ ...described,language: 'en' },respond({ subject: 'PIPE' }))
  assert.equal(en.description,'The photo appears to show a pipe.')
  for (const language of languages) {
    const photo = { ...described,language }
    const result = await reviewPhoto(photo,respond({ subject: 'FURNITURE' }))
    assert.equal(result.decision,'ALLOW')
    assert.ok(result.description && result.description.length < 90)
    assert.doesNotMatch(result.description,/@|FURNITURE|[0-9]/)
    if (language === 'sr-Cyrl') assert.doesNotMatch(result.description + result.reply,/[A-Za-z]/)
    const blocked = await reviewPhoto(photo,respond({ decision: 'BLOCK',contact: 'EMAIL' }))
    assert.ok(blocked.reply.length > 5 && blocked.reply.length < 120)
    assert.equal(blocked.description,undefined)
  }
})

test('provider safety, usage, completion and schema checks fail closed', async () => {
  const valid = envelope(clean)
  const unsafe = { safetyRatings: [{ probability: 'HIGH', blocked: true }] }
  const badParts = [
    [],[{ text: raw,thought: true }],[{ text: raw },{ text: raw }],[{ text: raw,functionCall: {} }],
    [{ text: '[]' }],[{ text: '{' }],[{ text: raw.repeat(40) }],[{ text: 'null' }],
    [{ text: raw.replace('{','{"decision":"BLOCK",') }],[{ text: raw.replace('ALLOW','AL\\u004cOW') }],
  ]
  const badCandidates = [
    ...['SAFETY','MAX_TOKENS','SPII','IMAGE_SAFETY','BLOCKLIST','PROHIBITED_CONTENT','OTHER',undefined]
      .map(finishReason => ({ ...candidate,finishReason })),
    { ...candidate,...unsafe },{ ...candidate,content: { ...candidate.content,role: 'user' } },
    { ...candidate,safetyRatings: [{ probability: ['LOW'] }] },
    { ...candidate,safetyRatings: [{ probability: 'HIGH',blocked: false }] },
    { ...candidate,safetyRatings: [{ probability: 'LOW',severity: 'HARM_SEVERITY_HIGH' }] },
    ...badParts.map(parts => ({ ...candidate,content: { role: 'model',parts } })),
  ]
  for (const value of [
    null,{},[],{ ...valid,error: {} },{ ...valid,candidates: [] },{ ...valid,candidates: [candidate,candidate] },
    { ...valid,promptFeedback: { blockReason: 'SAFETY' } },{ ...valid,promptFeedback: unsafe },
    { ...valid,promptFeedback: { blockReasonMessage: 'redacted' } },
    ...badCandidates.map(c => ({ ...valid,candidates: [c] })),
    ...[undefined,{},null,{ ...usage,totalTokenCount: 2 },{ ...usage,candidatesTokenCount: -1 },
      { ...usage,candidatesTokenCount: 0 },{ ...usage,candidatesTokenCount: 9999,totalTokenCount: 12000 }]
      .map(usageMetadata => ({ ...valid,usageMetadata })),
    ...[{}, { ...clean,decision: true },{ ...clean,content: 'OTHER' },{ ...clean,quality: null },
      { ...clean,instructions: undefined },{ ...clean,subject: 'PERSON' },{ ...clean,extra: 'OK' }].map(envelope),
  ]) closed(await reviewPhoto(input,async () => value))
})

test('the entire subject vocabulary is localized and all risks override a requested description', async () => {
  const described = { ...input,describe: true }
  let options: string[] = []
  await reviewPhoto(described,async request => {
    const schema = request.generationConfig.responseFormat.text.schema
    options = (schema.properties as { subject: { enum: string[] } }).subject.enum
    return envelope(clean)
  })
  assert.equal(new Set(options).size,15)
  const safe = { safetyRatings: [{ category: 'HARM_CATEGORY_HARASSMENT',probability: 'LOW',blocked: false }] }
  for (const subject of options.filter(code => code !== 'NONE')) {
    for (const language of languages) {
      const result = await reviewPhoto({ ...described,language },async () => {
        const value = envelope({ ...clean,subject })
        return { ...value,promptFeedback: safe,candidates: [{ ...value.candidates[0],...safe }] }
      })
      assert.ok(result.description && result.description.length < 90)
      assert.doesNotMatch(result.description,/undefined|@|[0-9]|https?:/)
    }
    for (const issue of [{ people: 'OTHERS' },{ contact: 'LINK' },{ quality: 'UNCERTAIN' },
      { personalData: 'ADDRESS' },{ content: 'UNSAFE' },{ instructions: 'DETECTED' }]) {
      closed(await reviewPhoto(described,respond({ ...issue,subject })))
    }
  }
})

test('model output, exception text and malformed personal data are never echoed or retried', async () => {
  const leak = 'private@example.test'
  let attempts = 0
  const error = await reviewPhoto(input,async () => {
    attempts++
    throw new Error(leak)
  })
  assert.equal(attempts,1)
  assert.equal(error.source,'GEMINI')
  for (const result of [error,await reviewPhoto(input,respond({ subject: leak })),
    await reviewPhoto(input,respond({ explanation: leak })),
    await reviewPhoto(input,async () => envelope(leak))]) {
    closed(result)
    assert.doesNotMatch(JSON.stringify(result),/example\.test/)
  }
})
