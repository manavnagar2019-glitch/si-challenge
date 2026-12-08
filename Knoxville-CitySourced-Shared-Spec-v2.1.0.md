# Knoxville App Challenge — Shared Specification

**Version: 2.1.0 — graffiti-only scope**
**Status: implementation baseline; mock-first; production integration not approved or end-to-end verified.**

## 1. Purpose and scope

Build a student demonstration that helps a person describe and report graffiti within the **City of Knoxville**. The only supported request type is **Graffiti Complaint**. The VLM produces an editable description; the user confirms location, answers, and any media before a submission decision. The backend integration component is called REA in the project discussions; this specification does not assume its framework or expand that name.

The reporting system is **CitySourced**. Entry point: https://www.knoxvilletn.gov/284/_311 . This document is the single replacement specification for the scope established in the captured research. The frontend is SwiftUI; students develop module contracts in Codespaces, and Manav performs Xcode/device builds. This scope revision does not mandate a new model, library, or student-code rewrite.

### Active scope and captured reference data

Only **Graffiti Complaint**, request type `1046187`, is enabled for this app. Do not expose other categories in the UI or accept them at the mock submission boundary. Non-graffiti images must lead to correction, a new photo, or cancellation—not another reporting flow.

The companion `knoxville-citysourced-mapping-v1.0.0.json` remains an unchanged captured reference inventory. Its additional categories are historical evidence, **not enabled app features**. Do not populate the app's category UI by iterating every entry in that inventory. Resolve the active Graffiti Complaint entry through shared configuration and keep its CitySourced IDs and labels out of individual module code.

The specification governs product scope and daily implementation. If a captured field ID, label, option, or required flag conflicts with the specification, **the captured mapping wins**: flag the discrepancy and correct the specification deliberately. Do not silently edit captured data. The inventory's broader coverage does not override the graffiti-only product scope.

Do not infer property ownership, exact address, or offender identity from a photograph alone. Services are limited by official guidance to City limits, not all of Knox County.[1][2]

## 2. Evidence and implementation status

- **Browser-observed:** category screens through actual steps 1–4, field schemas, required markers, category configuration, load/navigation requests, and blank first-name validation.[1]
- **Source-derived:** final payload construction, full guest-contact validation, contact creation, and media upload behavior in the downloaded classic/non-Dynamics widget. Source snippets were checked against the downloaded bundle.[4]
- **Project policy:** mock-first behavior, explicit anonymous contact clearing, mandatory human review, and preservation of upload failures for the user's decision.
- **Unverified:** final review screen, successful submission, server-side validation, independent application authentication, CORS, sandbox, official integration authorization, rate limits, idempotency, actual uploads, and exhaustive conditional-field behavior.

No contact record, media upload, or service request was created during the captured inspection. Observing endpoint names is not permission or a complete supported API integration.

## 3. User flow and ownership

1. **Capture or select media.** Media is optional in the captured graffiti form; a photo is the input to the app’s image-assisted workflow, not a requirement to upload media to the City. Use permitted demonstration material without unnecessary faces, plates, or student personal details.
2. **Draft description.** The VLM returns `vlm.description`, an editable string containing observable facts and explicit uncertainty. The live field label is exactly **`Description:`**; its captured hint text is empty.[1]
3. **Confirm location.** The user supplies or confirms coordinates/address. The app must check City jurisdiction before a live submission. An authoritative boundary dataset and its integration have not yet been verified.
4. **Confirm the graffiti location type and description.** The request category is fixed to Graffiti Complaint; no category picker is needed. Let the user select or correct the seven-option location-type answer. Keep exact source labels separate from any friendly UI aliases. Automatic selection is not required for the demo.
5. **Choose privacy/contact behavior.** Graffiti supports anonymous reporting; preserve that option without requiring it as the default. For non-anonymous submissions, use the contact rules in Section 5.
6. **Review.** Show category, location, description, selected answers, privacy choice, contact disclosure, and media. This is required project UI, not a claim that the captured final City screen was inspected.
7. **Submit to local mock.** Production writes remain disabled unless an approved integration/test process is explicitly configured. A user-mediated handoff to the official reporting UI is an alternative, not an already implemented feature.

The City's captured flow is category selection → Select a Location → Request Details → Add Photos or Video → Contact Details → uninspected final stage. The location input label/placeholder is `Search for an address`; location selection gates Continue without an asterisk. Media displays `Drag a file or click to upload` and was skippable. Contact inputs appear in this order: First Name, Last Name, Email, Phone Number.[1]

## 4. Canonical graffiti category

IDs are numeric. Labels below are exact English source labels, including punctuation. Fields appear in captured rendered order. A required flag comes from the captured schema and visible markers, not proof of backend enforcement. Do not blindly reorder fields using API SortOrder.[1]

Graffiti Complaint has `requiresLocation: true`, `requiresMedia: false`, and `locationType: 20` (coordinates mode).

### Graffiti Complaint

- Request type ID: `1046187`
- `allowsAnonymous`: `true`

Notice: **The City doesn't remove graffiti on private property.** Notice ID `1048864` is display-only and is not emitted as an answer.

1. **Where is the graffiti located?** — field ID `1048866`; `DropDownList`; required: `true`.
   - `City Property` → option ID `1048867`
   - `City Signs/Meters` → option ID `1048868`
   - `City Traffic Lights/Poles/Boxes` → option ID `1048869`
   - `TDOT State Property/Interstate` → option ID `1048870`
   - `Railroad/Trestle` → option ID `1048871`
   - `US Post Office` → option ID `1048872`
   - `Unknown` → option ID `1048873`
2. **Description:** — field ID `1046129`; `TextArea`; required: `true`.

## 5. Contact and anonymous behavior

### App-to-wire mapping

- `citizen.firstName` → `NameFirst`
- `citizen.lastName` → `NameLast`
- `citizen.email` → `Email`
- `citizen.phone` → `Telephone`

### Non-anonymous guest validation — source-derived

1. Trim all four strings.
2. Require a nonempty first name.
3. Require a nonempty last name.
4. Require **at least one of email or telephone**. Neither is individually mandatory if the other is supplied and valid.
5. Validate every supplied email and every supplied telephone. Supplying a valid phone does not excuse an invalid email, or vice versa.
6. Represent the unused email or telephone as an empty string.[4]

The captured client does not add a name length/pattern requirement beyond trimmed nonempty. Server validation may differ. Captured client regexes:

```text
Email: ^[^\s@]+@[^\s@]+\.[^\s@]+$
Telephone: ^\s*(?:\+?(\d{1,3}))?[-. (]*(\d{3})[-. )]*(\d{3})[-. ]*(\d{4})(?: *x(\d+))?\s*$
```

These are client compatibility checks, not email/phone ownership verification.[4]

### Anonymous behavior — source plus explicit project privacy rule

Anonymous mode is allowed for **Graffiti Complaint**, the only active category. It skips guest contact validation and the contact POST. The student implementation must additionally clear prior contact state and set final `Contact` to JSON `null`. Explicit clearing is a project privacy rule: the captured widget can retain previously saved contact data, so `IsAnonymous: true` alone is not proof of no contact disclosure.[1][4]

**Side-effect boundary:** advancing non-anonymous Contact Details can POST `/contact` before final Submit. Do not test this with invented contact data on production. Keep the demo flow local, and disclose any authorized contact creation before it occurs.[4]

## 6. Endpoint contract

Base URL: `https://api.citysourced.com/2_0/widget`

### Browser-observed read/setup requests

- **POST `/launch`** — JSON body keys: `DeviceType`, `DeviceModel`, `DeviceUniqueId`, `DeviceOsVersion`. Do not reuse captured device identifiers or tokens.
- **GET `/reporting/items/{requestTypeId}`** — category definitions. Fields include `Id`, `Label`, `HintText`, `IsRequired`, `UiElementTypeAsString`, `SortOrder`, `ReportItems`.
- **GET `/reverse-geocode?json=...`** — URL-encoded JSON query object containing `Location.X` and `Location.Y`.
- **GET `/reporting/items/{requestTypeId}/validate?json=...`** — same location query structure.[1]

Coordinates use **X = longitude**, **Y = latitude**. The query object shape is:

```json
{"Location":{"X":"<confirmed longitude number>","Y":"<confirmed latitude number>"}}
```

The quoted values above are explanatory placeholders, not a valid production payload. Coordinates must be actual numbers from confirmed location state.

### Source-derived write requests — not end-to-end tested

- **POST `/contact`** — JSON-serialized object with `NameFirst`, `NameLast`, `Email`, `Telephone`.
- **POST `/servicerequests/media`** — native multipart form data with exactly `json` and `file`. The `json` part is the string `{"ObjectType": "ServiceRequest"}`; `file` is the selected File. Let the browser generate the multipart boundary. Successful uploaded URL is read from `Results.Url`.
- **POST `/servicerequests`** — JSON-serialized object using Section 7.[4]

Source transport header names include `X-WidgetKey`, `X-ApiToken`, and optional `Authorization`. No credential values belong in this specification. The captured ordinary-object wrapper sets `content-type: text/plain`, so JSON-shaped content must not be assumed to use `application/json`. The native FormData browser path removes that content-type override. These are static observations, not verified independent-app wire behavior.[4]

## 7. Final service-request payload

The classic widget constructs these exact top-level keys. Keep their case. Properties with undefined JS values may disappear in JSON serialization; the student app must validate state rather than depend on omission.[4]

- **`AppVersion`** — captured literal number `3654`. This is a widget compatibility value, not this specification's version or a permanent API guarantee.
- **`Location`** — `{X: longitude, Y: latitude}` using confirmed numeric coordinates.
- **`HasLocation`** — selected category's `requiresLocation` flag.
- **`IsPrivate`** — reviewed privacy choice; initial fallback is `false`, not an unconditional constant.
- **`Locale`** — configured/current locale. No unverified locale literal is prescribed here.
- **`ReportItems`** — category, active answers, and nonempty text entries as described below.
- **`IsAnonymous`** — user's explicit choice, constrained by category permission.
- **`Contact`** — saved contact object for the guest path, or `null` when absent; always `null` in the student app's anonymous path.
- **`Geocoding`** — the selected geocode's `.Geocoding` object, **not the entire reverse-geocode response envelope**. Its full nested server schema remains unverified.
- **`KeyValuePairs`** — metadata array; empty when no applicable metadata exists. The source supports `{Key, Value}` entries such as `UserEnteredAddress`, `AssetLayerId`, and `AssetLayerInfo` in applicable address/asset configurations. Do not synthesize these for coordinates-only cases.
- **`MediaFilePaths`** — successful upload URL strings from `Results.Url`, or an empty array when there are no attachments. Never raw image data, local filenames, or local object URLs.[4]

### ReportItems serialization

1. Emit the category entry: `{Id: requestTypeId, Value: exactCategoryLabel}`.
2. Emit dropdown choices using the **selected option's ID and exact localized label**, not the parent question ID.
3. Emit text using the **text field ID** and its entered string. Whitespace-only text is omitted; the source preserves original nonempty text rather than substituting its trimmed copy.
4. Exclude display-only notice panels and inactive/removed dependent nodes.[4]

**Description:** `vlm.description` maps to required field ID `1046129` for Graffiti Complaint. Reject an empty or whitespace-only description before translation; manual edits are allowed. Do not create a top-level description property.

Illustrative **fragment only**, not an observed request or a ready-to-send body:

```json
{
  "ReportItems": [
    {"Id": 1046187, "Value": "Graffiti Complaint"},
    {"Id": 1048867, "Value": "City Property"},
    {"Id": 1046129, "Value": "<human-reviewed description>"}
  ]
}
```

The City Property option is an illustration of serialization, not an ownership inference to apply to an arbitrary photo. The app must not emit an answer that the user has not confirmed.

### Attachment failures

The inspected widget may continue with successful attachment URLs when some uploads fail. The student app must **not silently lose media**: preserve the failure, explain it to the user, and require a decision to retry, remove the failed item, or cancel. This is a stricter project policy, not a claim of tested City backend behavior.[4]

## 8. Graffiti validation and module boundaries

- Fix the app request type to Graffiti Complaint through shared configuration. The backend must reject a supplied request type other than `1046187`; it must not silently convert an out-of-scope report into graffiti.
- Keep the required location-type dropdown separate from geographic coordinates. An object’s visible appearance does not prove its ownership. Preserve the private-property notice and the `Unknown` option.
- A missing match in a City-property dataset is unknown ownership, not proof of private ownership. GPS may locate the photographer rather than the graffiti: ask the user to confirm the graffiti location. Do not bypass review after a positive property match.
- Validate required answers, numeric coordinates, City jurisdiction, contact rules when applicable, and completed human review. Do not treat absence of an asterisk as proof that a workflow step is optional.

### Module handoff

- **GPS:** provide `latitude`, `longitude`, `accuracy`, and `source` from EXIF/device location, with nulls on failure. Do not invent EXIF accuracy or silently use current device location for an old imported photo. Missing location needs correction before submission.
- **Vision:** provide one editable `vlm.description` or an explicit unavailable/uncertain result. Visible color, surface, and legible writing may inform the description. Object counts, generic tags, physical dimensions, and graffiti-versus-trash classification are not required for this milestone. Do not fabricate text, confidence scores, or ownership. Keep the model behind a replaceable interface; no hosted API, specific model migration, or training is required by this scope PR. Manual description entry remains a fallback and must still satisfy the required field.
- **Frontend:** retain the SwiftUI splash, camera button, and citizen-sheet flow; merge module outputs and generate `reportId` (UUID) and `capturedAt`. A model-processing timestamp is not a photo capture timestamp. Provide user review and correction, including the location-type answer and contact/anonymous choice. Do not create a reporting path for non-graffiti images.
- **Backend:** own local mock `POST /api/submit`, validation, and deterministic translation using the mapping. The model does not click through the City website or invent payload IDs. Produce clearly labeled mock receipts; no production contact, media, or request writes.
- **Shared-contract owner:** synchronize the specification and Copilot instructions with the captured mapping. Agree on any additional internal field names and fixtures before changing another student’s interface.

## 9. Acceptance criteria

### Local/mock implementation

- Category labels, field IDs, option IDs, required flags, and rendered field order match Section 4.
- Only Graffiti Complaint is enabled in the UI and accepted by the mock backend; reject other supplied request types, including entries retained in the captured inventory.
- Graffiti requires location and allows skipping media uploads. Anonymous reporting remains available.
- Anonymous drafts clear prior contact and produce `Contact: null`.
- Non-anonymous validation accepts first name + last name + valid email alone, or first name + last name + valid phone alone; rejects missing names, missing both channels, and any invalid supplied channel.
- Dropdown serialization emits option IDs/labels, not question IDs.
- The required description uses field ID `1046129`; empty and whitespace-only descriptions are rejected.
- Every selected location-type option is one of the seven captured options; unknown IDs are rejected.
- Non-graffiti or uncertain images offer correction, replacement, or cancellation rather than opening another category.
- A failed model call does not create fake output or a fake success; the user can enter a description manually.
- `Locale` is present in the completed body; coordinates have correct axes; geocoding is not the response envelope.
- No failed media is silently discarded; privacy state is reflected accurately.
- No production contact, upload, or submission write occurs by default. Test this at the network boundary, not only by disabling the final button.
- Demo success is clearly labeled mock success and never invents a City request number.

### Before any production integration

Obtain an approved integration/test process; establish auth, CORS, sandbox/test identities, upload rules, cleanup, rate limits, and duplicate handling. Recheck captured schemas for drift. Exercise conditional branches and an authorized final submission, compare the actual wire contract, and verify the returned request identifier against the exact City record. The preceding research has not satisfied these gates.

## 10. Provenance and maintenance

This specification consolidates the captured CitySourced baseline and project safety rules. The supporting research includes per-category UI snapshots, JSON schemas, sanitized network inventory, and a static source report. It is self-contained for the scoped student implementation; raw credentials are deliberately excluded.

This v2.1.0 file replaces the v2.0.0 specification; use only this file as the current product contract. The captured mapping is intentionally unchanged, including its version and historical categories.

Version this document when changing the captured contract or project policies. Distinguish a schema-drift correction from a newly verified server behavior. Reuse unchanged evidence rather than repeatedly re-auditing every page.

## Sources

[1] https://www.knoxvilletn.gov/284/_311
[2] https://www.knoxvilletn.gov/291/Service-Request-Tips
[4] https://d2p5liwq1c5kwh.cloudfront.net/Widget/widget.prod.js
