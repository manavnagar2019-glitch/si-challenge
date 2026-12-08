# Project: Knoxville 311 Graffiti + Litter Reporting App

This is a STEM academy student project: **four modules, one shared contract**.

## Scope and jurisdiction

- Scope is **Graffiti Complaint + Litter only**, within **City of Knoxville limits—not Knox County**.
- Only **Graffiti Complaint** and **Litter** are enabled. Reject every other category; do not silently relabel unknown images.
- The captured mapping retains historical categories as reference data. Their presence does not enable them in the app. Do not build a category picker from every mapping entry.

## Single source of truth

- The **Knoxville App Challenge Shared Specification, version 2.2.0**, is the daily implementation contract at the repository root: [`Knoxville-CitySourced-Shared-Spec-v2.2.0.md`](../Knoxville-CitySourced-Shared-Spec-v2.2.0.md).
- It is the active additive scope overlay; v2.1.0 is preserved as historical graffiti-contract evidence, not a competing active scope.
- `knoxville-citysourced-mapping-v1.0.0.json` is the unchanged captured inventory supporting the spec, with annotated policies and source-derived notes.
- For captured IDs, labels, options, and required flags, **the mapping wins conflicts**. Flag discrepancies and correct the specification deliberately; never silently edit captured IDs. The specification governs which captured category is in app scope.

## CitySourced integration rules

- Never hardcode CitySourced IDs or labels into module code. Resolve the two enabled entries through shared contract/configuration.
- Active request types are Graffiti `1046187` and Litter `1063426` only; reject other request types and mixed-category answers, never silently relabel.
- The required description field is `1046129`, labeled exactly `Description:`. The vision output is `vlm.description` and remains user-editable.
- For graffiti the required location-type dropdown is `1048866`. Emit the selected option's ID and exact label in `ReportItems`, not the question ID. Keep all seven captured options, including `Unknown`.
- The dropdown is separate from geographic coordinates. A photo or a City-property map match does not prove ownership of the photographed object. Preserve the private-property notice and require user review.
- `AppVersion` in the submission payload is the literal number `3654`: a captured widget compatibility value, not this specification's version. Re-verify it when the City's widget changes.
- Translation and submission are deterministic code, not browser-clicking automation or model-generated IDs.

## Litter-specific captured contract

Resolve both optional single-select dropdowns from `mock-backend/litter-schema.json`: location question `1063429` and barrel question `1063434`. Support all captured options with exact selected IDs/labels, at most one per field; omit unanswered fields. Description `1046129` is mandatory. Barrel may be supplied alone or with any location: the wording “If park” does not prove conditional activation. Do not invent a City Park dependency. No anonymous Litter path.

Historical tenant capture: 2026-11-17. Current tenant freshness unverified (schema GET 401, browser Cloudflare); byte-identical generic widget source is not fresh tenant/server validation. Frontend category integration is follow-up work; this change leaves student modules unchanged.

## Contact mapping and validation

- `firstName` → `NameFirst`
- `lastName` → `NameLast`
- `email` → `Email`
- `phone` → `Telephone`

For non-anonymous submissions, trim inputs and require first and last name plus **at least one of email or phone**. Validate every supplied contact channel.

Litter forbids anonymous reporting: require `IsAnonymous:false` and valid nonanonymous contact. Graffiti permits anonymous reporting. When selected, clear prior contact information, skip contact creation, and emit `Contact: null`. This does not require anonymous mode to be the default.

## Mock-first development

**No production writes by default.** Use the hosted mock below or run the same mock locally. Contact Continue can itself POST `/contact`; protect all City write paths, not just final Submit. Production integration requires human review and City authorization. Source-derived endpoints are not successful production test evidence.

### Hosted mock: student integration target

- **Full submission URL:** `https://graffiti-mock-production.up.railway.app/api/submit`
- **Method:** `POST`. Prefer `Content-Type: application/json`; UTF-8 JSON serialized as `text/plain` is also accepted.
- If configuration expects a base URL, use `https://graffiti-mock-production.up.railway.app` and append `/api/submit` **once**. Keep the endpoint in shared app configuration, not scattered throughout modules. Never fall back to a real City endpoint when the mock is unavailable.
- Send the **mapped CitySourced-shaped object**, not the internal student report directly. Translate through the shared mapping in deterministic code. Internal `reportId`, `capturedAt`, and `vlm` fields are not accepted as top-level mock fields; retain them in app state and map the description into `ReportItems`.
- Required fields: numeric `AppVersion: 3654`, `HasLocation: true`, `Location: {X: longitude, Y: latitude}`, boolean `IsAnonymous` and `IsPrivate`, nonblank `Locale`, `Contact`, and `ReportItems`. Graffiti requires exactly three report entries: category, one exact graffiti location option, nonblank Description. Litter requires 2–4 entries: category + Description + at most one option from each of its two optional dropdowns. Anonymous contact must be `null`; non-anonymous contact uses `NameFirst`, `NameLast`, `Email`, and `Telephone` strings, with an empty string for the unused contact channel.
- Success is exactly **HTTP 200** with `{"status":"received"}`. Validation failure is **HTTP 400** with `{"status":"rejected","error":"..."}`. Inspect both HTTP status and body; never show a City submission confirmation or invent a City request number. Handle network failures separately and preserve the user's editable draft.
- Opening the URL in a browser sends GET and returns **405**, which is expected. `OPTIONS /api/submit` supports browser CORS; there is no homepage or `/health` endpoint.
- Use **synthetic data only**. The mock does not contact CitySourced, create contacts, fetch/upload media, persist reports, or log application payloads. Hosting-provider access logs can still exist. A successful response does not verify City limits, property ownership, photo contents, or human review.

### Mock source, testing, and redeployment

The `mock-backend/` source and fixtures are supplied by [PR #3](https://github.com/landnstemacademy/team_2/pull/3). If that folder is absent, check whether the PR has been merged and update your branch; do not invent a replacement backend. The existing hosted endpoint is a prior graffiti deployment; this branch does not deploy or establish hosted Litter support. Verify the exact approved revision after authorized redeployment.

Once the folder is available:

1. Read `mock-backend/README.md` and `mock-backend/CONTRACT.md` for the complete accepted shape, optional metadata, exact labels, and 64 KiB body limit.
2. From `mock-backend/`, run `npm test` with Node 22.12 or newer. No dependency installation is required.
3. Send `fixtures/valid-anonymous.json` to the hosted endpoint and expect 200/received; send `{}` and expect 400/rejected. Use the contact fixture to test non-anonymous handling.
4. Follow `mock-backend/DEPLOYMENT.txt` for authorized redeployment after contract changes. GitHub merges/pushes alone do **not** redeploy this CLI-uploaded service. Never put Railway credentials into the repository or student app.

The Railway service runs separately from Codespaces with sleeping disabled. It uses the mentor's existing Hobby allowance, **not guaranteed free hosting**. Students should not change hosting, billing, or deployment settings as part of ordinary app integration.

## Module responsibilities

- **GPS:** fills `latitude`, `longitude`, `accuracy`, and `source` from EXIF/device location, with nulls on failure. Do not fabricate accuracy or silently substitute current location for an old photo.
- **Vision:** returns an editable `vlm.description` or an explicit failure/uncertain result. Focus on visible graffiti or litter and observable details, without inventing ownership or quantities. Generic object counts, physical-size estimates, and graffiti/trash classification are not required. Keep the model replaceable; this scope change does not mandate a library rewrite. Manual description entry is a fallback.
- **Frontend:** owns the SwiftUI splash, camera button, citizen sheet, output merge, `reportId` UUID, and `capturedAt`. A model-processing timestamp is not photo capture time. Provide review/correction and category-specific answers/contact handling in coordinated follow-up work. The existing graffiti frontend is unchanged by the mock extension.
- **Backend:** owns the mock endpoint, scope validation, and mapping-driven translation. Reject unsupported categories/options and empty required descriptions. Return clearly labeled mock receipts, never invented City request numbers.
- **JSON/spec owner:** keeps the shared contract and Copilot guide aligned with captured evidence; coordinate interface changes across modules.

Manav handles merges and Xcode/device builds. Other students develop through Codespaces. Do not rewrite another student's code without an explicit request.
