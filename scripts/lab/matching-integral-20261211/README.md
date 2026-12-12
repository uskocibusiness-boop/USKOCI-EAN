# SQL-M01 — authoritative CITY boundary, 11.12.2026

This is the continuation of the existing SQL-M01 item. It replaces the two
captured geographic helpers, retains their existing callers, V2 service matcher,
RADIUS/REGION/COUNTRY/REMOTE rules and all subsequent eligibility checks. It does
not implement SQL-M02 or change distribution scheduling, limits or ordering.

## One geographic owner

The Worker resolver already binds a CITY to an OSM object. The new server helper
obtains that **exact object's unsimplified Polygon/MultiPolygon** with LocationIQ
Lookup (`osm_ids`, `polygon_geojson=1`, `polygon_threshold=0`). It never constructs
a boundary from a label, centroid, bounding box or radius. Service-only RPCs store
the public reference geometry and a hash once; a later changed object cannot
silently widen an existing work area. The existing eight-field WorkerArea wire
contract and signed review remain unchanged.

The geographic matcher reads the Need's current, confirmed private point, already
bound by `materialize_resolved_location` and its deferred constraints. CITY
membership is `ST_Covers` against the selected OSM boundary. A public rounded
coordinate is insufficient near a boundary. No private coordinate is returned by
the matcher or included in the reference cache. The cache contains no account,
Need, user query, exact address, provider credential or model response.

This is the sole current M01 path. The older source-only
`sql_m01_city_identity_match_20261211` candidate and its test were retired:
they compared OSM object IDs directly, kept a city-name compatibility fallback
and required a new Need column that no confirmed-pin writer populated. Applying
that candidate after this package would replace the working boundary predicate.

The anchor is the same one owned by existing location materialization: `start`
for STATIONARY/POINT_TO_POINT/MULTI_STOP, `serviceArea` when that slot exists for
AREA_BASED, otherwise its `start`. A missing serviceArea point cannot fall back to
a different start point. Existing handling of route endpoints is unchanged.

## Missing geometry and upgrades

A provider result can legitimately be a point-only OSM node. That is **not** a
city boundary. The Edge guard preserves the previous area and biography and asks
the person to clarify a municipality or explicitly choose a distance. Choosing a
larger administrative area remains the person's decision. No automatic node→way
alias, municipality expansion, guessed radius or nearest-object substitution is
introduced. A missing Need point must be confirmed through the existing location
review/pin flow. Neither case can become a same-name match.

For the empty approved LAB, run the read-only preflight and full native rollback
rehearsal first, then `forward.sql`, then `readback.sql`. Root owns all remote
operations. Deploy the paired Worker Edge after the SQL APIs exist and before
opening user tests.

For an existing populated environment, the same transaction intentionally refuses
cutover until all saved/draft CITY IDs have reference geometry, existing active
legacy territories with saved services have a real point/radius, and every published physical Need
has its confirmed anchor. The staged path is:

1. `prepare-reference.sql` installs only the public reference cache and service
   APIs. Existing matching behavior stays unchanged.
2. `backfill-needed.sql` returns the exact missing OSM IDs, without account IDs or
   addresses. Save its `backfill_input` object as JSON.
3. `node scripts/lab/matching-integral-20261211/backfill-reference.mjs --input INPUT.json`
   validates that object without network calls. The authorized operator may then
   use `--apply --receipt RECEIPT.json` with `USKOCI_M01_LAB_URL` set to the exact LAB
   URL, `USKOCI_M01_LAB_SERVICE_KEY` and `LOCATIONIQ_ACCESS_TOKEN`. This command is
   LAB-only. An unresolved point-only object is recorded as an owner clarification
   dependency; the activation guard continues to reject an incomplete upgrade.
4. `activate-after-backfill.sql` rechecks old function hashes, reference RPC
   hashes/owner/grants, table access, data readiness and installs both helpers.
   `readback.sql` repeats the checks after commit.

No backfill or live provider request is performed by building this package or by
its tests. On the empty LAB, `rollback.sql` restores the exact captured native
function bodies and removes the empty reference cache. Once real references or
accounts exist it explicitly requires a data-aware rollback; it never deletes
them automatically. An export for the next reproducible baseline is provided in
`export-reference.sql`, using exact EWKB plus its SHA-256. Reference replacement
after an OSM boundary changes requires a reviewed reference migration.

## Evidence and limits

`build.cjs` is deterministic and offline. `lab-preimages.json` came from the
approved LAB read-only capture. The native probe is one transaction ending in
ROLLBACK and verifies function restoration. It includes real PostGIS polygons,
holes/boundary inclusion, two same-name objects, immutable store/replay/conflict,
service-only ACLs and existing geographic modes. `owned-flow-probe.sql` then runs
authenticated signed Worker review/save/replay, owned location review/save,
AI04 durable confirmed-pin completion, canonical Need draft save and nine real
private-point matching cases. Its model/provider inputs and geometries are
explicitly synthetic; it is not evidence of a live LocationIQ or Gemini call,
physical-device behavior, full dispatch delivery, R10 activation or production
readiness. Record the actual native result and Edge rollout separately.

Local tests exercise exact provider identity, geometry shape, missing polygons,
cache reuse, failures, cancellation, deadlines, rate limiting and unchanged
regions/radius behavior. The existing full AI stream harness still loads the
actual paired Edge module.

`local-verification.json` records the exact 71/71 local test result, complete
TypeScript check and offline backfill-input check with source hashes. Native SQL,
live Edge, provider and device results are separate evidence. The empty manual
Worker allowed by P01 is not treated as a legacy automatic-matching territory.

Provider contract: <https://docs.locationiq.com/reference/lookup-1> and
<https://docs.locationiq.com/reference/search>. Lookup returns a real OSM object;
it does not guarantee a polygon for every city/town/village. Provider keys and
quotas remain external configuration. Geometry is bounded at 2 MiB/100,000
vertices; an unavailable/oversized boundary preserves the previous territory.

## SQL-M02 remains separate in the existing plan

The current dispatch reads current eligibility. An original publication audience
must be reconstructed from authoritative versioned inputs or captured at the
same publication boundary, then revalidated now. A `created_at <= published_at`
guard on one Worker table does not cover saved modes, scope/exclusions, areas,
account worlds, identity, blocking and calendars. It can both admit later
eligibility and reject an originally eligible worker who edited an independent
field. A delayed asynchronous snapshot has the same race. This package adds no
such shortcut, second matcher, retroactive push, daily/global quota or unmeasured
synchronous fanout. Closing M02 needs a coherent original-audience contract over
those existing owners and race/load evidence before activation.

The checked-in current owners make these dependencies concrete:

| Existing owner | Available authority | Missing M02 qualification |
| --- | --- | --- |
| `worker_saved_areas_v1` | `worker_ai_saves` joined to its signed `worker_ai_reviews` preserves historical area documents; the reader selects the latest save. | Selecting an earlier document alone does not reconstruct every other eligibility input or a concurrent publication boundary. |
| `taxonomy_scope_fit_v2` | Saved review, committed V2 batch and binding receipts establish confirmed services/modes/handoff. | It also joins current `taxonomy_confirmed_worker_modes_v1.active`, capability/exclusion state, execution-mode choice, active profile and live directional category path. A complete historical interpretation of these transitions has not been qualified. |
| `worker_need_fit_v1` | The single current predicate owns scope, area, active profile, own-task exclusion, account world, blocking and identity. | Publication membership must use the same semantics at its authoritative boundary; current delivery must still revalidate these gates. |
| `worker_need_time_tier_v1` | Confirmed calendar conflicts and Need time limits remain current authority; retired weekly availability is absent. | Its `statement_timestamp()` and current calendar rows are not a publication-time witness. |
| `dispatch_cheap_candidate_admitted` | Existing `worker_dispatch_eligible_since`, opt-in, withdrawn/active application suppression, exact revision deduplication and the shared matcher. | The existing clock prevents pre-enrollment pushes but does not prove publication membership after later changes of services or area. |
| `enqueue_on_need_change` | Publication queues durable `dispatch_schedule` work outside the publication transaction. | A later read of mutable state cannot be relabeled as a snapshot taken at publication. |

These are dependencies of the existing SQL-M02 finding, not another master plan
or a claim that historical storage is wholly absent. No M02 runtime behavior was
changed by this package.
