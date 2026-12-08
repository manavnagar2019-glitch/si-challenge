# Knoxville App Challenge — Shared Specification v2.2.0

## Status and precedence

Active additive scope: **Graffiti Complaint + Litter only**, City of Knoxville limits, not Knox County. Mock-first; no production integration authorized. This v2.2.0 document is the active scope overlay on [v2.1.0](Knoxville-CitySourced-Shared-Spec-v2.1.0.md). The old file is preserved byte-for-byte as historical specification, not a competing active scope. Its graffiti contract, contact validation, privacy policy, GPS/VLM interfaces, mapped payload, transport and safety requirements remain in force except where explicitly expanded below. All old graffiti-only exclusions in sections 1, 3, 5, 7, 8 and 9 are superseded by this two-category scope. Dated student handoffs remain historical instructions; this overlay controls scope disagreements.

Implemented here: backend mock extension and synthetic fixtures. **Frontend remains unchanged**: the existing macOS graffiti prototype does not yet offer a Litter flow. This document is not evidence of an integrated iPhone app, a classifier, City submission, or deployment. Coordinate student interface/UI work separately; do not rewrite student modules as part of the mock extension.

## Evidence boundary

Based on the captured mapping `knoxville-citysourced-mapping-v1.0.0.json`, unchanged SHA-256 `cb85871c03781c306720fcde8b2fc351e6f9f87bea808115449bc4094376e7ac`, from historical tenant inspection on 2026-11-17. **Current tenant freshness unverified**: the December 2 audit's authenticated schema GET returned 401, and browser navigation stopped at Cloudflare. The current generic widget bundle matched the captured source; that does not verify current tenant fields/flags, server acceptance or conditional behavior. The public City guidance still lists Litter. Mapping wins captured-ID/label/required-flag conflicts; do not silently edit evidence or enable other inventory categories.

Audit handoff (outside repository): `knoxville-app-challenge/litter-extension/evidence/REPORT.md`, `litter-contract.json`, `mapping-delta.json`. These are provenance, not runtime dependencies. Both local runtime subsets identify the captured source hash. No current successful City write was observed or attempted.

## Category contracts

### Graffiti Complaint — preserved

Request type `1046187`, exact label `Graffiti Complaint`. Keep the complete seven-option required dropdown `1048866` and Description `1046129` from v2.1 section 4 / `mock-backend/graffiti-schema.json`. Exactly three distinct answers. Preserve the private-property notice (display-only `1048864`), `Unknown`, coordinates, optional media and anonymous `Contact:null` clearing policy. Ownership and privacy are separate; selected labels do not prove ownership.

### Litter — newly enabled mock category

Request type **1063426**, exact label **Litter**. Captured flags: `allowsAnonymous:false`, `requiresLocation:true`, `requiresMedia:false`, `locationType:20`. No notices. Use `mock-backend/litter-schema.json`, not module-hardcoded IDs. Captured rendered field order:

1. **Where is the litter located?** — `1063429`, optional single-select DropDownList:
   - `1063430` — Along the Street
   - `1063431` — City Park
   - `1063432` — Interstate
   - `1063433` — Other
2. **If park, is the trash barrel damaged, missing, or overflowing?** — `1063434`, optional single-select DropDownList:
   - `1063435` — Damaged
   - `1063436` — Just litter, barrel status unknown
   - `1063437` — Overflowing
   - `1063438` — Missing
3. **Description:** — `1046129`, required nonblank TextArea, editable `vlm.description`.

Both optional dropdowns are supported in full. Omit unanswered fields; never invent defaults. Captured rendering showed both concurrently. The wording “If park” is not evidence of a dependency: the mock accepts a barrel choice alone or with any location choice. No conditional activation/clearing rule is invented. Current live branching/server validation remains unverified.

Emit category and description plus zero, one or two optional **selected-option** `{Id,Value}` entries, 2–4 distinct objects in any order. Values must match exact labels, IDs must be numeric; at most one selected option per optional field. Parent question IDs are not answers. No top-level description or internal report fields. Duplicate IDs, two choices from the same dropdown, label spoofing, cross-category options/categories, unknown and unsupported categories are rejected. Lot Complaint and Trash Pickup Missed remain disabled.

## Contact, privacy and common mapped contract

Litter always requires `IsAnonymous:false` and valid nonanonymous Contact. Reject anonymous Litter even with populated contact. Require exactly string `NameFirst`, `NameLast`, `Email`, `Telephone`; trimmed nonempty names plus at least one valid email or phone. Validate every supplied channel; unused channel is an empty string. Preserve v2.1 source-derived regex normalization and validation-only trimming. This is format checking, not contact ownership/deliverability verification. Graffiti anonymity is unchanged and must never retain/disclose earlier contact.

Common requirements remain: numeric captured `AppVersion:3654` (not spec version), `HasLocation:true`, finite numeric `Location:{X:longitude,Y:latitude}`, boolean reviewed `IsPrivate`, nonblank configured `Locale`, optional opaque object/null Geocoding, string Key/Value metadata, HTTPS media URL strings. No media fetch/upload occurs. See [mock CONTRACT](mock-backend/CONTRACT.md) for exact accepted shape and body limits.

Manual category selection/review may distinguish the two enabled categories; do not derive a picker from every mapping entry. A classifier/model migration is not required. Description generation remains optional/replaceable with manual correction. GPS/vision interfaces and reportId/capturedAt semantics are unchanged. Before Litter frontend work ships, coordinate category-specific answer state and disable anonymous mode for Litter; retain graffiti anonymous clearing, all seven choices and human review. Unknown/out-of-scope images require correction, replacement or cancellation, not silent category conversion.

## Safety and acceptance

Synthetic-only local mock. No outgoing City calls, contact creation, media fetching, persistence, application payload/contact logs, credentials or database. Hosting access logs may exist. Protect **all** production write paths, including Contact Continue `/contact`, upload and final submit. A received response is exactly HTTP 200 `{"status":"received"}`, never a City request number or jurisdiction/ownership/review proof. Rejections remain fixed-safe HTTP 400 envelopes. Body/transport/timeouts/routing/CORS remain as documented; no new health endpoint.

Acceptance: preserve the existing 139-test graffiti/transport/privacy regression suite; real HTTP tests cover minimal Litter, every optional combination/order, both single-field variants, synthetic fixtures, required description, no anonymity, channel rules, spoof/duplicate/null/mixed-category rejection. Run `npm test` on Node 22.12+. Docker must explicitly copy both schemas and retain a nonroot user. Public deployment and iPhone/frontend integration require separate verification; committing or pushing does not redeploy the hosted CLI-uploaded mock.

Production integration remains gated by authorization, current schema refresh, approved test identities, auth/CORS/sandbox, rate limits/idempotency, upload/cleanup rules, authoritative jurisdiction checks and an authorized wire/City-record comparison. Historical source-derived endpoints are not permission to write.
