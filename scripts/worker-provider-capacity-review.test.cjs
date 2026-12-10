'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),ts=require('typescript');
const file=path.join(__dirname,'../src/contracts/workerProviderCapacityReview.ts');
const compiled=ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
const loadTs=rel=>{const m={exports:{}};new Function('require','module','exports',ts.transpileModule(fs.readFileSync(path.join(__dirname,rel),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(()=>{throw Error('unexpected import')},m,m.exports);return m.exports;};
const workerRegions=loadTs('../src/contracts/workerRegions.ts');
const mod={exports:{}};new Function('require','module','exports',compiled)(name=>{if(name==='./workerRegions')return workerRegions;throw Error(name)},mod,mod.exports);
const {decodeReviewedProviderCapacities,workerProviderCapacityLabel}=mod.exports;
const cases=[
  [
    "BOTH shares a single declaration",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "PRIVATE",
        "previousRevision": 3
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "mode": "REMOTE"
      },
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "mode": "ON_SITE"
      }
    ],
    true
  ],
  [
    "different service independent status",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "PRIVATE",
        "previousRevision": 3
      },
      {
        "service": "Krečenje",
        "categoryId": "00000000-0000-4000-8000-000000000002",
        "capacity": "BUSINESS",
        "previousRevision": 0
      }
    ],
    [
      "Časovi engleskog",
      "Krečenje"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      },
      {
        "service": "Krečenje",
        "categoryId": "00000000-0000-4000-8000-000000000002",
        "action": "REUSE_EXISTING"
      }
    ],
    true
  ],
  [
    "missing service",
    [],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      }
    ],
    false
  ],
  [
    "duplicate declaration",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "PRIVATE",
        "previousRevision": 3
      },
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "PRIVATE",
        "previousRevision": 3
      }
    ],
    [
      "Časovi engleskog",
      "Krečenje"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      }
    ],
    false
  ],
  [
    "wrong canonical ID",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000002",
        "capacity": "PRIVATE",
        "previousRevision": 3
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      }
    ],
    false
  ],
  [
    "divergent BOTH canonical IDs",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "PRIVATE",
        "previousRevision": 3
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      },
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000002"
      }
    ],
    false
  ],
  [
    "invalid capacity",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "COMPANY",
        "previousRevision": 3
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      }
    ],
    false
  ],
  [
    "unknown cannot carry a confirmed revision",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "UNKNOWN",
        "previousRevision": 3
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      }
    ],
    false
  ],
  [
    "unresolved is explicitly projected",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "UNKNOWN",
        "previousRevision": 0
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      }
    ],
    true
  ],
  [
    "new category has no invented ID",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": null,
        "capacity": "PRIVATE",
        "previousRevision": 0
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "CREATE_NEW_BRANCH",
        "parentId": null,
        "path": [
          "Časovi engleskog"
        ]
      }
    ],
    true
  ],
  [
    "new category cannot claim existing ID",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "PRIVATE",
        "previousRevision": 3
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "CREATE_NEW_BRANCH",
        "parentId": null,
        "path": [
          "Časovi engleskog"
        ]
      }
    ],
    false
  ],
  [
    "new category cannot claim previous revision",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": null,
        "capacity": "PRIVATE",
        "previousRevision": 3
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "CREATE_NEW_BRANCH",
        "parentId": null,
        "path": [
          "Časovi engleskog"
        ]
      }
    ],
    false
  ],
  [
    "new modes cannot bind distinct proposed paths",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": null,
        "capacity": "PRIVATE",
        "previousRevision": 0
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "CREATE_NEW_BRANCH",
        "parentId": null,
        "path": [
          "A",
          "Časovi engleskog"
        ]
      },
      {
        "service": "Časovi engleskog",
        "action": "CREATE_NEW_BRANCH",
        "parentId": null,
        "path": [
          "B",
          "Časovi engleskog"
        ]
      }
    ],
    false
  ],
  [
    "one canonical service cannot have two labels",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "PRIVATE",
        "previousRevision": 3
      },
      {
        "service": "Engleski",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "PRIVATE",
        "previousRevision": 3
      }
    ],
    [
      "Časovi engleskog",
      "Engleski"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      },
      {
        "service": "Engleski",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      }
    ],
    false
  ],
  [
    "reject extra unsigned data",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "PRIVATE",
        "previousRevision": 3,
        "extra": true
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      }
    ],
    false
  ],
  [
    "negative previous revision",
    [
      {
        "service": "Časovi engleskog",
        "categoryId": "00000000-0000-4000-8000-000000000001",
        "capacity": "PRIVATE",
        "previousRevision": -1
      }
    ],
    [
      "Časovi engleskog"
    ],
    [
      {
        "service": "Časovi engleskog",
        "action": "REUSE_EXISTING",
        "categoryId": "00000000-0000-4000-8000-000000000001"
      }
    ],
    false
  ]
];
for(const [name,raw,skills,plans,ok] of cases)test(name,()=>assert.equal(!!decodeReviewedProviderCapacities(raw,skills,plans),ok));
test('display uses explicit declaration, never infers it',()=>{
 assert.equal(workerProviderCapacityLabel('PRIVATE'),'Privatno lice');
 assert.equal(workerProviderCapacityLabel('BUSINESS'),'Trgovac');
 assert.equal(workerProviderCapacityLabel('UNKNOWN'),'Svojstvo nije potvrđeno');
 assert.equal(workerProviderCapacityLabel(undefined),null);
});
