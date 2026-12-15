import { test } from 'node:test';
import assert from 'node:assert/strict';
import { workerProviderCapacitySchema, workerServiceModeSchema, inspectWorkerProviderCapacityChanges } from '../supabase/functions/_shared/workerServiceModeContext.mjs';

import { interviewSchemaDescriptions, interviewInstruction } from '../supabase/functions/_shared/interviewInstructions.mjs';
import { withConversationIntentSchema } from '../supabase/functions/_shared/conversationIntent.mjs';

const cases=[
  {
    "name": "explicit shared declaration for two offered services",
    "raw": [
      {
        "service": "Krečenje",
        "capacity": "PRIVATE",
        "evidence": "Obe usluge nudim privatno."
      },
      {
        "service": "Časovi",
        "capacity": "PRIVATE",
        "evidence": "Obe usluge nudim privatno."
      }
    ],
    "messages": [
      {
        "role": "USER",
        "body": "Obe usluge nudim privatno."
      }
    ],
    "skills": [
      "Krečenje",
      "Časovi"
    ],
    "owned": [],
    "count": 2,
    "valid": true
  },
  {
    "name": "explicit change uses current evidence",
    "raw": [
      {
        "service": "Krečenje",
        "capacity": "BUSINESS",
        "evidence": "Krečenje sada nudim kao trgovac."
      }
    ],
    "messages": [
      {
        "role": "USER",
        "body": "Krečenje sada nudim kao trgovac."
      }
    ],
    "skills": [
      "Krečenje",
      "Časovi"
    ],
    "owned": [
      {
        "service": "Krečenje",
        "capacity": "PRIVATE"
      },
      {
        "service": "Časovi",
        "capacity": "PRIVATE"
      }
    ],
    "count": 1,
    "valid": true
  },
  {
    "name": "unrelated edit cannot revert a newer owned declaration",
    "raw": [
      {
        "service": "Krečenje",
        "capacity": "PRIVATE",
        "evidence": "Krečenje nudim privatno."
      }
    ],
    "messages": [
      {
        "role": "USER",
        "body": "Krečenje nudim privatno."
      },
      {
        "role": "USER",
        "body": "Radim u Novom Sadu."
      }
    ],
    "skills": [
      "Krečenje"
    ],
    "owned": [
      {
        "service": "Krečenje",
        "capacity": "BUSINESS"
      }
    ],
    "count": 0,
    "valid": false
  },
  {
    "name": "assistant prose is not user evidence",
    "raw": [
      {
        "service": "Krečenje",
        "capacity": "BUSINESS",
        "evidence": "Vi ste trgovac."
      }
    ],
    "messages": [
      {
        "role": "ASSISTANT",
        "body": "Vi ste trgovac."
      },
      {
        "role": "USER",
        "body": "Radim u Novom Sadu."
      }
    ],
    "skills": [
      "Krečenje"
    ],
    "owned": [],
    "count": 0,
    "valid": false
  },
  {
    "name": "unknown cannot become a declaration",
    "raw": [
      {
        "service": "Krečenje",
        "capacity": "UNKNOWN",
        "evidence": "Ne znam."
      }
    ],
    "messages": [
      {
        "role": "USER",
        "body": "Ne znam."
      }
    ],
    "skills": [
      "Krečenje"
    ],
    "owned": [],
    "count": 0,
    "valid": false
  },
  {
    "name": "duplicate same service poisons declaration",
    "raw": [
      {
        "service": "Krečenje",
        "capacity": "PRIVATE",
        "evidence": "Privatno."
      },
      {
        "service": "Krečenje",
        "capacity": "BUSINESS",
        "evidence": "Privatno."
      }
    ],
    "messages": [
      {
        "role": "USER",
        "body": "Privatno."
      }
    ],
    "skills": [
      "Krečenje"
    ],
    "owned": [],
    "count": 0,
    "valid": false
  },
  {
    "name": "removed service cannot be restored by declaration",
    "raw": [
      {
        "service": "Krečenje",
        "capacity": "PRIVATE",
        "evidence": "Privatno."
      }
    ],
    "messages": [
      {
        "role": "USER",
        "body": "Privatno."
      }
    ],
    "skills": [
      "Časovi"
    ],
    "owned": [],
    "count": 0,
    "valid": false
  },
  {
    "name": "no change does not create or erase a declaration",
    "raw": [],
    "messages": [
      {
        "role": "USER",
        "body": "Samo promenite opis."
      }
    ],
    "skills": [
      "Krečenje"
    ],
    "owned": [
      {
        "service": "Krečenje",
        "capacity": "PRIVATE"
      }
    ],
    "count": 0,
    "valid": true
  },
  {
    "name": "missing evidence for one service does not discard independent valid change",
    "raw": [
      {
        "service": "Krečenje",
        "capacity": "PRIVATE",
        "evidence": "Krečenje privatno."
      },
      {
        "service": "Časovi",
        "capacity": "BUSINESS",
        "evidence": "Časovi poslovno."
      }
    ],
    "messages": [
      {
        "role": "USER",
        "body": "Krečenje privatno."
      }
    ],
    "skills": [
      "Krečenje",
      "Časovi"
    ],
    "owned": [],
    "count": 1,
    "valid": false
  },
  {
    "name": "Cyrillic original evidence preserved",
    "raw": [
      {
        "service": "Krečenje",
        "capacity": "PRIVATE",
        "evidence": "Кречење нудим приватно."
      }
    ],
    "messages": [
      {
        "role": "USER",
        "body": "Кречење нудим приватно."
      }
    ],
    "skills": [
      "Krečenje"
    ],
    "owned": [],
    "count": 1,
    "valid": true
  },
  {
    "name": "no implicit status inferred from professional activity",
    "raw": [],
    "messages": [
      {
        "role": "USER",
        "body": "Krečim 15 godina."
      }
    ],
    "skills": [
      "Krečenje"
    ],
    "owned": [],
    "count": 0,
    "valid": true
  }
];

for (const c of cases) test(c.name, () => {
  const result=inspectWorkerProviderCapacityChanges(JSON.stringify(c.raw),{messages:c.messages},c.skills,c.owned);
  assert.equal(result.valid,c.valid);
  assert.equal(result.changes.length,c.count);
});

test('provider schema preserves existing fields and requires per-service evidence', () => {
  const base={required:['patch'],properties:{patch:{type:'OBJECT'}}};
  const schema=workerProviderCapacitySchema(base);
  assert.deepEqual(schema.required,['patch','providerCapacityChanges']);
  assert.deepEqual(schema.properties.patch,base.properties.patch);
  const changes=schema.properties.providerCapacityChanges;
  assert.equal(changes.type,'ARRAY');
  assert.deepEqual(changes.items.required,['service','capacity','evidence']);
  assert.deepEqual(changes.items.properties.capacity.enum,['PRIVATE','BUSINESS']);
  assert.match(changes.items.properties.evidence.description,/Verbatim current USER/);
  assert.deepEqual(base.required,['patch']);
});

test('typed declarations distinguish user choice from registration and preserve earlier answers', () => {
  const base=withConversationIntentSchema({properties:{assistantMessage:{},safety:{},
    patch:{properties:{displayName:{},bio:{},areaRequests:{items:{properties:{radiusKm:{}}}}}},serviceChanges:{}}},true);
  const schema=workerProviderCapacitySchema(workerServiceModeSchema(base));
  const fields=interviewSchemaDescriptions(schema,'WORKER_CAPABILITY').properties;
  const changes=fields.providerCapacityChanges;
  assert.match(changes.description,/preserves existing declarations/);
  assert.match(changes.description,/New.replaced services need their own answer/);
  assert.match(changes.description,/Required before Save/);
  assert.match(changes.items.properties.capacity.description,/PRIVATE=.*BUSINESS=.*not registration verification.*Never infer/);
  assert.match(fields.serviceModeChanges.description,/never apply it to another service or later additions/);
});

test('AI-7 asks without repeating known answers and reserves Save for the user', () => {
  const instruction=interviewInstruction('WORKER_CAPABILITY');
  assert.match(instruction,/izričito pravno svojstvo po usluzi/);
  assert.match(instruction,/bez formulara, izmišljanja činjenica ili ponavljanja poznatih pitanja/);
  assert.match(instruction,/Objavu i Save izričito potvrđuje korisnik/);
});
