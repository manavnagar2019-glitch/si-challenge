# Knoxville graffiti + litter mock

**Existing hosted URL (Litter requires separate authorized redeployment):** `https://graffiti-mock-production.up.railway.app/api/submit`

A tiny dependency-free Node.js service, isolated from Barnoulli and CitySourced. **Synthetic test data only.** No real City requests, contact creation, media fetching, database, or application payload logging. Hosting-provider access logs can still exist.

## Use it

Send **POST** with the **mapped CitySourced shape**, not an invented internal app schema. UTF-8 `application/json` and JSON serialized as `text/plain` are accepted.

```sh
curl -i https://graffiti-mock-production.up.railway.app/api/submit \
  -H 'Content-Type: application/json' \
  --data-binary @fixtures/valid-anonymous.json
```

- Success: **200** `{"status":"received"}`
- Validation failure: **400** `{"status":"rejected","error":"..."}`
- GET returns **405**; there is no homepage/health endpoint. Browser CORS preflight is supported.
- Only Graffiti **1046187** and Litter **1063426** are enabled locally. Graffiti retains exactly three answers and anonymity. Litter requires category + Description **1046129**, supports both optional single-select dropdowns in full (2–4 answers), and forbids anonymity. Coordinates, `AppVersion:3654`, exact ID/label pairs and contact rules are checked.
- `received` does **not** prove City jurisdiction, ownership, review completion, or actual submission.

## Run locally

Node 22.12+; no package installation needed:

```sh
npm test
PORT=3000 npm start
```

## Redeploy

From this directory, after editing tests, implementation, and the agreed contract:

```sh
npm test
npx @railway/cli@5.75.0 login
npx @railway/cli@5.75.0 up . --path-as-root \
  --project c89093b2-ce47-40b5-8e60-bb8e93b9fdcd \
  --service 84983920-6763-47b2-b29c-e4f75fa79b22 \
  --environment 98b26ede-71e3-42de-bbbd-9c9081bd42e2
```

Wait for deployment SUCCESS and repeat the curl test. An empty `{}` body must return 400. Git pushes alone do **not** redeploy this CLI-uploaded service. Never put hosting tokens in the repository or students' app config.

**Hosting:** one replica, sleeping disabled, 125 MB RAM / 0.1 vCPU. Uses the existing Railway Hobby workspace's $5 monthly included usage; **not a guaranteed free tier**, and overages remain possible. No subscription upgrade was made. Render free sleeps, so is not an always-on substitute.

See [CONTRACT.md](CONTRACT.md) for exact fields, limits, and captured-schema provenance; [DEPLOYMENT.txt](DEPLOYMENT.txt) for deployment/rollback details. Do not edit captured IDs silently. The active shared scope is the additive `../Knoxville-CitySourced-Shared-Spec-v2.2.0.md`; the historical v2.1 file and captured mapping are unchanged. The frontend remains graffiti-only and unchanged.

Litter fixtures: `valid-litter-minimal.json`, `valid-litter-location.json`, `valid-litter-barrel.json` (phone-only), `valid-litter-both.json`. Both dropdowns may be omitted independently; barrel support is not gated on City Park. All fixtures are synthetic.

Evidence: historical 2026-11-17 tenant mapping; current tenant freshness unverified (schema GET 401/browser Cloudflare). Generic bundle parity is not current tenant/server validation. This change does not deploy, push or enable production writes.
