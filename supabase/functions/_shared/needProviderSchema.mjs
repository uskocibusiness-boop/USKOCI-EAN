// Provider contract only. SQL still owns the typed fact registry and all writes.
// A value is real JSON; it is never JSON hidden inside a second string.
export function needProviderFactsSchema(keys, maxItems, mixedExecution = false) {
  const text = { type: 'STRING' };
  const point = { type: 'OBJECT', properties: { city: text, area: text, label: text },
    description: 'Public city, optional area and street/landmark. City alone is enough for the map. No house number or coordinates.' };
  const handoff = { type: 'OBJECT', properties: {
    required: { type: 'BOOLEAN' }, shippingCountries: { type: 'ARRAY', items: text },
    localExchange: { type: 'OBJECT', properties: { countryCode: text, city: text }, required: ['countryCode', 'city'] },
  }, required: ['required'], description: 'REMOTE: digital work has required=false; physical result needs stated shippingCountries or localExchange. No private address.' };
  const geography = { type: 'OBJECT', properties: {
    mode: { type: 'STRING', enum: ['STATIONARY', 'POINT_TO_POINT', 'MULTI_STOP', 'AREA_BASED', 'REMOTE'] },
    start: point, end: point, serviceArea: point, waypoints: { type: 'ARRAY', items: point },
    ...(mixedExecution ? { acceptsRemote: { type: 'BOOLEAN' } } : {}),
  }, required: ['mode'], description: 'STATIONARY=start; POINT_TO_POINT=start+end; MULTI_STOP=ordered waypoints; AREA_BASED=start or serviceArea; REMOTE=no points. acceptsRemote=true only for explicitly interchangeable on-site/remote work. Preserve the current choice on unrelated corrections.' };
  const definitions = {
    'need.title': { ...text, description: 'Short natural task title, without price, people count, dates, place or contact details.' },
    'need.description': { ...text, description: 'Professional public description of the real work and relevant scope. Preserve user facts and corrections. The requester is naručilac; do not infer ownership (vlasnik) from requesting work or providing materials. Do not repeat separately displayed price/time/place or include private/contact data.' },
    'need.category': { ...text, description: 'Human competence needed for this job. May differ from the task title and catalog label; never an ID.' },
    'need.people_needed': { type: 'INTEGER', minimum: 1, maximum: 50, description: 'People needed. Set 1 without asking when one person clearly does this kind of work (a repair, a lesson, waiting in line, one delivery); ask only when the work may need several (moving, loading, larger jobs). Never infer it from the number of items.' },
    'need.price_mode': { type: 'STRING', enum: ['MY_PRICE', 'OFFERS'] },
    'need.price_rsd': { type: 'INTEGER', minimum: 1, description: 'User-confirmed unit amount in whole RSD. No conversion from another currency; ask for RSD or OFFERS. A price correction preserves the current basis.' },
    'need.price_basis': { type: 'STRING', enum: ['TOTAL', 'PER_PERSON', 'HOURLY'], description: 'TOTAL=whole job; PER_PERSON=each person; HOURLY=each person/hour. Daily and whole-team hourly rates need clarification, never silent division/conversion.' },
    'need.schedule_kind': { type: 'STRING', enum: ['FIXED_WINDOW', 'FLEXIBLE', 'REMOTE_ANYTIME'], description: 'FIXED_WINDOW=stated appointment start, optional stated end. FLEXIBLE=by agreement or a choice/deadline with zero, one or two bounds. REMOTE_ANYTIME=explicitly no deadline. Today, tomorrow, this or next week are FLEXIBLE with explicit bounds from the server date and weekday. Preferred weekdays are prose preferences, not recurring bookings.' },
    'need.starts_at': { ...text, description: 'ISO instant with the date-specific timezone offset; only a stated earliest start or appointment. A day without an hour is a flexible day window, not an invented appointment.' },
    'need.ends_at': { ...text, description: 'ISO instant for a stated end/deadline. Whole-day deadline is exclusive next midnight. Never invent the other bound.' },
    'need.task_country_code': { ...text, description: 'ISO2 country; the currently supported market is RS.' },
    'need.task_geography': geography,
    'need.handoff': handoff,
    'need.exact_address': { ...text, description: 'Private lookup address or landmark, kept out of public title/description. The user confirms the map pin.' },
    'need.access_notes': { ...text, description: 'Private access instructions; never include in public copy.' },
    'need.minimum_experience_years': { type: 'INTEGER', minimum: 0 },
    'need.required_skills': { type: 'ARRAY', items: text },
    'need.required_tools': { type: 'ARRAY', items: text },
    'need.required_vehicles': { type: 'ARRAY', items: text },
    'need.critical_conditions': { type: 'ARRAY', items: text },
  };
  // A closed key registry plus one typed JSON union avoids twenty copies of
  // the same fact metadata. The existing per-key contract validates the value
  // before SQL; the union cannot name an operation or a privileged field.
  const meanings = keys.map(key => {
    const definition = definitions[key];
    if (!definition) throw new Error('NEED_PROVIDER_FACT_SCHEMA_MISSING');
    return key + ': ' + definition.type + (definition.enum ? ' ' + definition.enum.join('|') : '')
      + (definition.minimum !== undefined ? ' min=' + definition.minimum : '')
      + (definition.maximum !== undefined ? ' max=' + definition.maximum : '')
      + (definition.type === 'OBJECT' ? '' : ' ' + (definition.description ?? ''));
  }).join('\n');
  return { type: 'ARRAY', maxItems, description: 'Only new or corrected facts; [] when nothing changes. Omission preserves existing data. Do not regenerate unchanged title/description. Independent clear facts survive a separate uncertainty.', items: {
    type: 'OBJECT', additionalProperties: false, properties: {
      key: { type: 'STRING', enum: keys, description: meanings },
      value: { anyOf: [text, { type: 'INTEGER', minimum: 0 }, { type: 'ARRAY', items: text }, geography, handoff] },
      evidence: { ...text, description: 'Short user quote for this fact; synthesized title/description may cite the saved facts. For money quote the complete monetary phrase.' },
    }, required: ['key', 'value', 'evidence'],
  } };
}
