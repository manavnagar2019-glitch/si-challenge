# Spot-it: `ani` branch (report JSON and mock backend)

**Owner:** Ani · **Folders:** `schemas/`, `tests/`, `mock-backend/`

This branch is where Ani works on what a report looks like and the fake City server that receives it. Right now this branch is the same as `main`.

## What's here

- `schemas/`: JSON Schemas for a report draft, a submit-ready report and the vision result.
- `tests/`: Python tests that check the example reports in `tests/fixtures/` against the schemas.
- `mock-backend/`: a tiny Node server (no dependencies) that checks graffiti and litter reports at `POST /api/submit` and answers like the City would. It's also hosted on Railway for the iPhone app.

## Test it

```sh
python3 -m venv .venv && .venv/bin/pip install -r schemas/requirements.txt
.venv/bin/python tests/test_internal_contract.py

cd mock-backend        # needs Node 22.12+
npm test               # expect "# fail 0"
npm start              # http://127.0.0.1:3000, stop with Control-C
```

From a second Terminal window:

```sh
cd mock-backend
curl -s -X POST http://127.0.0.1:3000/api/submit -H 'Content-Type: application/json' --data @fixtures/valid-litter-minimal.json
```

It answers `{"status":"received"}`. Only synthetic data, never real City endpoints. Litter reports can't be anonymous.

## Next up

Test the form for the new features (roadmap item 1), for example the new categories on the title page.


## Merging into main

This README is only for this branch. When you merge into `main`, keep `main`'s README (the overall one) and drop this file's changes.

See [the main README](https://github.com/manavnagar2019-glitch/si-challenge/blob/main/README.md) for the whole app, one-time setup and the team roadmap.
