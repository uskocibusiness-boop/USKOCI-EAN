import assert from 'node:assert/strict'

// Fixtures describe business changes. Send the complete, schema-checked
// provider envelope to runInterview, including explicit unknowns only for
// the parts the draft does not have yet.
export function checkedDecision(schema:unknown, value:object) {
  const properties=(schema as {properties:{task?:{properties?:{copy?:unknown};required?:string[];items?:unknown};profile?:{required?:string[]}}}).properties
  const spec=properties.task
  const wire:Record<string,unknown>={...value}
  // Place an edit on the selected tool, not on a prose answer. Fixtures
  // using a change list are checked exactly as supplied.
  if (spec && wire.changedStops && wire.reply && typeof wire.reply==='object' &&
      'action' in wire.reply && wire.reply.action!=='RESUME' && !('changedStops' in wire.reply)) {
    wire.reply={...wire.reply,changedStops:wire.changedStops}
    delete wire.changedStops
  }
  if (spec && !('task' in wire)) {
    const changes:Record<string,unknown>={}
    for (const key of ['people','time','payment','duration','scope','title','description','services']) {
      if (!Object.hasOwn(wire,key)) continue
      changes[key]=wire[key]
      delete wire[key]
    }
    if (typeof changes.description==='string') changes.description=[changes.description]
    wire.task=Object.keys(changes).length?changes:null
    if (wire.task) for (const key of spec.required??[]) {
      if (!(key in changes)) changes[key]=key==='services'?[]:null
    }
  }
  if (spec?.properties?.copy && wire.task && typeof wire.task==='object' && !Array.isArray(wire.task) &&
      ('title' in wire.task || 'description' in wire.task) && !('copy' in wire.task)) {
    const {description,title,...rest}=wire.task as Record<string,unknown>
    wire.task={...rest,copy:{...(description!==undefined && {description}),title}}
  }
  if (spec?.items && wire.task && typeof wire.task==='object' && !Array.isArray(wire.task)) {
    wire.task=Object.entries(wire.task).map(([field,next])=>({[field]:next}))
  }
  if (properties.profile && !('profile' in wire)) {
    const changes:Record<string,unknown>={}
    for(const key of ['services','places','replaceAllPlaces','clear','bio','excludedRefs','radiusKm','removeIndices']) {
      if (!Object.hasOwn(wire,key)) continue
      changes[key]=wire[key]
      delete wire[key]
    }
    wire.profile=Object.keys(changes).length?changes:null
  }
  // As for task fields above, fill only the explicit empty choice in the
  // fixture builder. Raw assertSchema calls still check the full wire contract.
  if (properties.profile?.required?.includes('removeIndices') && wire.profile &&
      typeof wire.profile==='object' && !Array.isArray(wire.profile) && !('removeIndices' in wire.profile))
    wire.profile={removeIndices:[],...wire.profile}
  assertSchema(schema,wire)
  return wire
}

// Explicitly replay older provider fixtures to verify that stored decisions
// remain readable. A fresh response with an exchange city must fail today's
// schema. Validate the previous wire shape independently before replay.
export function replayDecision(schema:unknown,value:object) {
  if (!JSON.stringify(value).includes('"exchangeCity":')) return checkedDecision(schema,value)
  assert.throws(()=>checkedDecision(schema,value),/unexpected exchangeCity/)
  const old=JSON.parse(JSON.stringify(schema),(key,node)=>{
    if (key!=='handoff' || !node?.properties?.ship) return node
    node.properties.exchangeCity={type:['string','null']}
    node.required=['ship','exchangeCity']
    return node
  })
  return checkedDecision(old,value)
}

// Replay a response sent with the previous contract. Legacy summaries
// still have to be handled by the decoder even though a split profile no
// longer offers the ambiguous field to the provider.
export function previousAreaDecision(schema:unknown,data:Record<string,unknown>) {
  assert.throws(()=>checkedDecision(schema,data),/unexpected places/)
  const {places,...delta}=data
  const wire=checkedDecision(schema,delta)
  return {...wire,profile:{...(wire.profile as object|null),places}}
}

// Validate simulated provider output against the actual contract for this
// turn. Refuse unknown keywords rather than silently accepting a new rule.
export function assertSchema(schema:unknown,value:unknown,path='$'):void {
  assert.ok(schema && typeof schema==='object',path)
  const s=schema as Record<string,any>
  for (const name of Object.keys(s)) assert.ok([
    'type','enum','description','anyOf','properties','required','additionalProperties',
    'items','minItems','maxItems','minimum','maximum',
  ].includes(name),'unsupported schema keyword '+name)
  if (s.anyOf) {
    const errors:string[]=[]
    for (const option of s.anyOf) {
      try { assertSchema(option,value,path); return }
      catch (error) {
        if (!(error instanceof assert.AssertionError) || error.message.includes('unsupported schema')) throw error
        errors.push(error.message)
      }
    }
    assert.fail(path+' no matching branch: '+errors.join(', '))
  }
  const type=value===null?'null':Array.isArray(value)?'array':Number.isInteger(value)?'integer':typeof value
  assert.ok([s.type].flat().includes(type),path+' type '+type)
  if (s.enum) assert.ok(s.enum.includes(value),path+' enum')
  if (typeof value==='number') {
    assert.ok(Number.isSafeInteger(value) && value >= (s.minimum??-Infinity) && value <= (s.maximum??Infinity),path+' range')
  } else if (Array.isArray(value)) {
    assert.ok(value.length >= (s.minItems??0) && value.length <= (s.maxItems??Infinity),path+' size')
    value.forEach((item,i)=>assertSchema(s.items,item,path+'['+i+']'))
  } else if (value && typeof value==='object') {
    for (const key of s.required??[]) assert.ok(Object.hasOwn(value,key),path+' missing '+key)
    for (const [key,child] of Object.entries(value)) {
      if (Object.hasOwn(s.properties,key)) assertSchema(s.properties[key],child,path+'.'+key)
      else assert.notEqual(s.additionalProperties,false,path+' unexpected '+key)
    }
  }
}
