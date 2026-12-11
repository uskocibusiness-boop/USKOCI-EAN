# LAB runtime reference restoration — 11 December 2026

This package restores exactly **24 `private.need_fact_registry` rows** copied from current read-only DEV to the empty LAB registry. These are typed schema definitions, not user facts. They match all keys, types, privacy classes and eight required fields in `src/contracts/needFactsV2.ts`.

The source capture is `captured-reference.json` → `dev.need_facts`. It records source/target counts and the current SQL consumers of the reference registries. `target-seal.json` pins the actual LAB table security, columns, constraints and nine existing routine definitions/ACLs. `catalog-audit.json` records the table-name inventory and candidate reference-table columns; no user-row contents or secrets were collected.

## Apply sequence and scope

Root applies `preflight.sql`, `forward.sql`, then `readback.sql` to project `fvyqqudqvizjrxaflhex`. It may run before CORE, which needs these definitions for its authentic signed Need probe. CORE still precedes the separate runtime CONFIG package. Apply the reference package before creating test users and before activating runtime jobs.

The forward and rollback lock the two inspected reference tables, verify the exact preimage/postimage, and compare all three R10 digest outputs and legal/retention/erasure-binding counts before and after the transaction. They change no function, table schema, catalog node, policy document, readiness claim, schedule, secret, budget or user data. All existing marketplace settings remain byte-equivalent as JSON values and timestamps; historical DEV profile visibility and platform-price rows are deliberately not seeded.

Rollback refuses any changed registry row, nonempty Auth/storage, active Cron, queued HTTP request, changed existing reference/security/routine metadata, or an erasure source binding. It removes only the exact 24 inserted keys; it does not try to roll back later user activity. There is no automatic rollback after user tests.

## Reference audit

| Surface | LAB at capture | DEV at capture | Decision |
| --- | ---: | ---: | --- |
| Need typed fact registry | 0 | 24 | Restore exact 24 current definitions. |
| Separate Worker fact registry | No such table | No such table | Worker input authority is in reviewed SQL routines and client/model contracts. No registry is invented. |
| RS location market | 1 | 1 | Already identical `BUILDING`, RSD, sr-Latn-RS, Europe/Belgrade. Preserve. |
| Free requester connection policy | 1 | 1 | Same logical `REQUESTER_SELECTION_V1`, `PROMOTIONAL_FREE`, zero platform cost. Preserve LAB provenance timestamp. |
| Marketplace configuration | 1 | 7 | Existing MATCH V1 row matches DEV. Keep all other historical rows absent; current source defaults govern. |
| Taxonomy control | Version 2 | Version 43 | Preserve target V2 version and IDs. Do not transplant the DEV version counter. |
| Taxonomy nodes / modes | 369 / 392 | 610 / 649 | Existing reviewed V2 seed is authoritative for LAB. Do not clone DEV test/legacy taxonomy. |
| Taxonomy aliases / old kind map / relations / standard coverage | 0 / 0 / 0 / 0 | 72 / 11 / 4 / 56 | Legacy references require different category identities; not transferred into V2. Current V2 matching authority is signed binding and explicit mode/ancestor rules. |
| Taxonomy risk rules | 2 | 2 | Already exact; preserve. |
| Taxonomy risk action words | 0 | 19 | No current SQL consumer; do not revive a retired lexical authority. |
| Sentence prefixes / service meanings / service scopes / service verbs | 0 / 0 / 0 / 0 | 0 / 0 / 0 / 0 | Empty on both; no missing reference rows to restore. |
| Publication bundles / rule references | 0 / 0 | 2 / 21 | Owned by the separate frozen runtime CONFIG package, with executable-document validation. |
| Three taxonomy controls | 0 each | 1 each | Owned by the separate runtime CONFIG package. |
| Closure dataset catalog | 15 | 15 | Existing catalog is handled with CORE's substantive pin-event privacy update, not copied here. |
| Retention data classes | 0 | 15 | Privacy execution dependency; not inferred to be ready from a row count or seeded by this package. |
| Processor provider inventory / map sets / entries | 0 / 0 / 0 | 4 / 2 / 6 | Legal/processor readiness is project-specific; historical records are not authority to publish a new map. |
| Push runtime readiness | 0 | 1 | Operational observation. Must come from an actual LAB worker observation; never copy a DEV success. |
| PostgreSQL enum types in public/private | 0 | 0 | Current enums are validated by constraints/functions; no enum rows are missing. |

Counts are capture-time observations, not a claim that all runtime prerequisites are now complete. Cron dispatch, worker credentials/configuration, Auth/device integration, legal/retention/export/closure readiness remain separate work.

## Retired-field reconciliation

The registry is a readable Need document schema. It includes `need.required_licenses` and `need.verified_identity_required` for historical compatibility; that does not certify identity or licenses. The current interview excludes required licenses, manual-only identity, photo and resolved-location inputs. The captured identity write guard still blocks unsupported new true verification requirements.

`need.required_tools` and `need.required_vehicles` are **not completely inert in the current Need contract**: the current interview key list accepts them and task review renders them as task conditions. They are distinct from permanent Worker inventory. AI-12's Worker mutation rules independently reject retired Worker `tools`, `vehicles`, `licenses`, `teamCapacity` and `availability` changes. This data-only package does not modify either behavior. Removing these two Need registry keys alone would break the current typed reader/writer contract.

There are no deadline/urgency/team-capacity/availability keys in these 24 Need definitions. The real current validator continues to reject `FASTEST` pricing and unknown retired fact keys. The generated readback checks those failures as well as the 11 facts needed by a remote technical-drawing review. These validation calls do not create a user fact or publish a task.

## Validation and limitations

Run `node scripts/lab/runtime-reference-20261211/build.cjs` to regenerate offline and `node --test scripts/lab/runtime-reference-20261211/test.cjs` for the focused executable checks.

Seven tests passed: full client-contract equality; exact preflight; wrong-target and occupied-registry refusal; exact forward/readback through real validators; retired-mode/key/timestamp rejection; drift/nonempty-Auth rollback refusal; rollback/replay with existing settings unchanged. The fixture uses the actual captured table constraints and the nine actual routine bodies, owners and ACLs. R10 output functions are clearly scoped sentinels in that local fixture; these tests do not qualify erasure, Auth or publication. Native LAB read-only preflight also passed on the final generated bytes at 18:50:36 UTC, 11 December 2026.

PostgreSQL 18 represents column `NOT NULL` twice (column metadata and a constraint row); the portable schema query excludes only that redundant constraint type and pins each actual `attnotnull` flag independently. Routine sorting uses explicit C collation so host locale cannot create a false drift result. Native LAB is PostgreSQL 17.

No remote mutation was performed by the package author. Root owns application and records the native forward/readback result separately.
