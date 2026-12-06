import { test } from 'node:test';
import assert from 'node:assert/strict';
import { workerProviderCapacitySchema, workerProviderCapacityInstruction, inspectWorkerProviderCapacityChanges } from '../supabase/functions/_shared/workerServiceModeContext.mjs';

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

test('provider schema preserves existing fields', () => {
  const base={required:['patch'],properties:{patch:{type:'OBJECT'}}};
  const schema=workerProviderCapacitySchema(base);
  assert.deepEqual(schema.required,['patch','providerCapacityChangesJson']);
  assert.deepEqual(schema.properties.patch,base.properties.patch);
  assert.equal(schema.properties.providerCapacityChangesJson.type,'STRING');
  assert.deepEqual(base.required,['patch']);
});

test('instruction distinguishes declaration from activation and registration', () => {
  const instruction=workerProviderCapacityInstruction();
  for(const word of ['PRIVATE','BUSINESS','UNKNOWN','verbatim quote from the CURRENT USER message','signed review','No automatic activation']) assert.ok(instruction.includes(word));
});

test('AI-7 (owner, 06.12.2026): the declaration stays required, but it is not appended to every reply', () => {
  const instruction=workerProviderCapacityInstruction();
  assert.ok(instruction.includes('do not append the same question again'));
  assert.ok(instruction.includes('when they want to finish or review, when nothing else is missing'));
  assert.ok(instruction.includes('It stays required before the profile can be saved.'));
  assert.ok(instruction.includes('only confirm that change in this reply, without the question'));
  assert.ok(instruction.includes('ask one useful question instead of claiming readiness'));
});
