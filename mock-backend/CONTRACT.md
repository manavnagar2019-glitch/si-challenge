# Knoxville 311 graffiti + litter mock

**Synthetic demonstration data only. Not the City of Knoxville or CitySourced.** A received response means only that this mock accepted the mapped JSON shape. It does not create, forward, retain, or verify any City request. There is no request number, contact creation, media upload, persistence, outbound network call, authentication, or application request/body/contact logging. The hosting platform may independently collect access/IP/transport logs: review its settings before public use. Never send real personal details, sensitive coordinates, or private media URLs.

## Run and test

Node >=22.12 (JSON import attributes), no dependencies and no install step:

```sh
npm test
PORT=3000 npm start
```

The executable binds `0.0.0.0`, honors `PORT` (default 3000; invalid values exit 1), and shuts down on SIGTERM/SIGINT. Successful startup intentionally emits no logs. The runtime has only the built-in HTTP/URL modules and two local JSON schema imports. No database, worker, scheduled task, credential, or City environment setting is needed.

```sh
curl -i http://localhost:3000/api/submit \
  -H 'Content-Type: application/json' \
  --data-binary @fixtures/valid-anonymous.json

curl -i http://localhost:3000/api/submit \
  -H 'Content-Type: application/json' \
  --data-binary @fixtures/valid-contact.json
```

Full inline synthetic example:

```sh
curl -i http://localhost:3000/api/submit \
  -H 'Content-Type: application/json' \
  --data-binary '{"AppVersion":3654,"HasLocation":true,"Location":{"X":-83.92,"Y":35.96},"IsAnonymous":true,"IsPrivate":false,"Locale":"en-US","ReportItems":[{"Id":1046187,"Value":"Graffiti Complaint"},{"Id":1048873,"Value":"Unknown"},{"Id":1046129,"Value":"Synthetic demonstration only; not a real report."}],"Contact":null}'
```

Success is exactly HTTP 200 and `{"status":"received"}`. Every JSON/payload validation rejection is HTTP 400 and `{"status":"rejected","error":"<fixed safe message>"}`. No submitted value or stack is reflected. A response has `Cache-Control: no-store`.

## Public HTTP contract

Only `POST /api/submit` performs work. `OPTIONS /api/submit` is a 204 browser preflight. Unsupported methods at that path return 405, other paths 404. Query strings do not change the route. **There is no health endpoint.** Configure TCP readiness checks; a GET of `/api/submit` is expected to return 405, not healthy-HTTP 200.

This mock accepts UTF-8 JSON bodies with `application/json` or `text/plain` (each with optional `charset=utf-8`). The `text/plain` option supports the captured widget's transport without changing payload validation or response fields. Compressed, multipart, form, and non-UTF-8 charset bodies are rejected with 400. Invalid UTF-8, malformed JSON, non-object roots, and bodies over **65,536 bytes (64 KiB)** are rejected. Both streamed bodies and Content-Length are bounded; exactly 65,536 bytes is allowed if otherwise valid.

CORS permits any origin, POST/OPTIONS and Content-Type, without credentials. No cookies or authentication are required. This makes public synthetic browser demonstrations easy; **CORS is not abuse protection or authentication**. This tiny service has no app-level rate limiter or concurrency quota. Use platform traffic controls and spending limits; do not claim it is hardened for hostile/high-volume traffic. Managed HTTPS termination belongs at the hosting platform; this process speaks HTTP behind that proxy.

## Mapped payload, not an invented internal schema

Clients must translate their agreed internal data into this **mapped CitySourced-shaped object** before sending it. This service does not establish or change students' internal shared JSON contract. Top-level unknown fields (including internal `description`, `fields`, `reportId`, or `capturedAt`) are rejected rather than silently ignored. Do not point the client at live City endpoints.

Required properties:

- `AppVersion`: exact numeric `3654`.
- `HasLocation`: `true`.
- `Location`: exactly `{X,Y}`; finite numeric X longitude in [-180,180], Y latitude in [-90,90]. No string, bool, or null conversion.
- `IsAnonymous`, `IsPrivate`: booleans; no automatic privacy defaulting.
- `Locale`: nonblank string. `en-US` in fixtures is illustrative, not a prescribed City locale.
- For Graffiti, `ReportItems`: exactly three distinct `{Id,Value}` objects, in any order: category `1046187` / `Graffiti Complaint`, one exact selected option from `graffiti-schema.json`, and description `1046129` / nonblank string. Dropdown question `1048866` and notice `1048864` must not be emitted. Labels and numeric IDs are exact. Litter follows the separate rules below; unsupported categories, duplicate entries, extra answers/properties, missing answers, and wrong types are rejected. No silent category conversion.
- `Contact`: explicitly `null` when anonymous, even if the user previously entered contact. Populated anonymous contact is rejected to expose client privacy bugs. When nonanonymous, exactly `{NameFirst,NameLast,Email,Telephone}`, all strings, with names nonempty after trimming and at least one valid contact channel. The unused channel is an empty string. Every supplied channel is checked, not just the first valid one. Trimming is used for validation only; nothing is saved. These are format compatibility checks, not ownership/deliverability checks.

Optional properties:

- `Geocoding`: object or null, opaque; nested City geocoding schema is unverified and is **not** claimed to be validated.
- `KeyValuePairs`: array of exactly `{Key,Value}` entries with string Key and string Value.
- `MediaFilePaths`: array of strings parseable as HTTPS URLs. No URL is resolved or fetched and no media content is verified. Use example.org synthetic URLs only in demos.

**Limits are mock resource/format policy, not City policy:** the overall 64 KiB body is the sole metadata/string/array size limit, besides the category-specific two-to-four-item answer list and exact object shapes described above. No independent metadata item count or string length is invented. Opaque Geocoding accepts any JSON object within that body limit. Headers are capped at 8 KiB; header timeout 10s, request deadline 15s, socket inactivity timeout 10s, keep-alive timeout 1s, one request per socket. Node/proxy HTTP framing and transport errors may be handled before application JSON validation (for example malformed headers). Disconnected clients may not receive a response. These bounds are not a global memory/concurrency ceiling.

Coordinates are only range/type checked: **jurisdiction, City limits, ownership, photograph content, review completion, live server validation, integration authorization, and media upload success are not verified**. A selected label never proves ownership. Production use requires a separate approved integration and authoritative checks.

## Litter answers and required contact

Litter is exact numeric category `1063426` / `Litter`; Description `1046129` is mandatory and nonblank. Accept 2–4 distinct exact `{Id,Value}` objects in any order: category, description, and at most one option per optional dropdown in `litter-schema.json`:

- Optional `1063429`, Where is the litter located?: `1063430` Along the Street; `1063431` City Park; `1063432` Interstate; `1063433` Other.
- Optional `1063434`, If park, is the trash barrel damaged, missing, or overflowing?: `1063435` Damaged; `1063436` Just litter, barrel status unknown; `1063437` Overflowing; `1063438` Missing.

Emit selected option IDs/exact labels, not either question ID. Omit empty answers, no defaults. Both dropdowns were concurrently rendered in historical evidence; barrel-only and all location/barrel combinations are accepted. No current conditional activation or dependency is asserted. Reject duplicate IDs, two choices from one dropdown, foreign options, mixed categories, wrong labels/types and notices. Only Graffiti and Litter are enabled.

Litter must have `IsAnonymous:false` with the same nonanonymous contact validation above; anonymous Litter is rejected with null or populated Contact. Graffiti anonymity and explicit null-contact privacy rule remain unchanged. Four synthetic fixtures cover minimal, location-only, barrel-only (phone-only), and both; no real contact data is permitted.

## Local captured-source provenance

`graffiti-schema.json` is a local, checked-in subset derived from the unchanged `../knoxville-citysourced-mapping-v1.0.0.json`. It includes the complete captured graffiti category, source-derived contact rules, AppVersion, mapping version, and source SHA-256. `litter-schema.json` adds the complete captured Litter category, source hash and freshness caveats. The active scope overlay is `Knoxville-CitySourced-Shared-Spec-v2.2.0.md`; v2.1 remains unchanged historical evidence. Only Graffiti and Litter are enabled. Current tenant freshness unverified: schema GET 401 and browser Cloudflare; current generic-source parity does not prove tenant flags/server acceptance. No source file was edited and neither reference directory is needed at runtime.

The captured JSON regex strings decode to an extra backslash layer. Runtime compilation removes one such layer, matching the single-backslash regex intent in shared spec section 5. Tests include valid example.org email, ordinary US phone formats, phone-only reporting, whitespace trimming, and invalid supplied channels to guard against blindly compiling the double-escaped pattern.

## Container and hosting

See [DEPLOYMENT.txt](DEPLOYMENT.txt) for the configured Railway service, public endpoint, cost caveat, and exact redeployment command.

```sh
npm test
docker build -t knoxville-311-mock .
docker run --rm -p 3000:3000 -e PORT=3000 knoxville-311-mock
```

The slim Node 22 image runs as the unprivileged `node` user. Docker context is allowlisted to Dockerfile plus the four runtime files; fixtures, tests, personal files, credentials, node_modules, and evidence are excluded. No install or internet access is required by the running app; pulling/building the base image is separate.

For Railway or another Docker-capable host: deploy **this directory only**, choose its Dockerfile, let the platform supply PORT, attach its public HTTPS domain, and use TCP readiness (disable any default HTTP `/health` check). No volumes, database, secrets, API keys, or outbound permissions are needed. Keep one replica for the small demo; configure restart policy, resource/spend limits and platform access logging explicitly. Do not rely on a free tier being always-on: confirm current credits, sleep behavior, and billing with the hosting owner before enabling it. This code does not keep a sleeping host awake or guarantee hosting availability.

Redeploy: run `npm test`, build a new image/revision, deploy the exact approved directory/revision, then POST both graffiti fixtures and all four Litter fixtures to the public HTTPS URL and verify exact HTTP 200/body. Verify anonymous Litter and unsupported categories return 400; verify an empty object returns 400, `/health` returns 404 and GET `/api/submit` returns 405. Roll back to the prior known-good image if checks fail. Stop/delete a demo deployment when no longer needed. Deployment status is recorded in the accompanying handoff; changes to these files alone do not deploy anything.

## Verification scope

`node:test` exercises real loopback HTTP, all seven graffiti choices, every Litter optional combination and reverse order, anonymous/email-only/phone-only fixtures, category restrictions, required fields, coordinate types/ranges, contact privacy, metadata/media types, malformed input, exact and excessive body sizes (chunked and declared), CORS/routing, timeout configuration, and silent CLI startup/contact/error requests. An import/source architecture guard checks the runtime has no network-client/logging/file-write APIs. There is no City/mock upstream to call and no outbound client dependency. Tests and fixtures contain only synthetic identities (`example.org`) and reserved fictional phone numbers.
