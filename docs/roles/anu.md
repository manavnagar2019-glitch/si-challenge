# anu: report JSON and the mock backend

Owner: Ani. Folders: `schemas/`, `tests/`, `mock-backend/`.

## What's there now

- `schemas/`: internal report JSON schemas (draft, submit-ready, vision fragment). Currently graffiti only.
- `tests/test_internal_contract.py` + `tests/fixtures/`: contract tests for those schemas.
- `mock-backend/`: synthetic Node mock of the City endpoint. **Already accepts Graffiti (1046187) and Litter (1063426)**, with `graffiti-schema.json`, `litter-schema.json`, fixtures and 301 tests.

## Next work

1. Extend the schemas for litter: a `category` field (`graffiti` | `litter`), litter's two optional dropdowns (location `1063429`, barrel `1063434`), and the rule that litter cannot be anonymous.
2. Add litter fixtures and tests next to the graffiti ones.
3. Write the translator (or spec it with Jihun) from the internal report JSON to the CitySourced-shaped payload the mock checks. IDs and labels come from the schema files, never hardcoded.
4. Keep the mock synthetic: no City URLs, no real personal data.

Read `Knoxville-CitySourced-Shared-Spec-v2.2.0.md` (litter section) and `mock-backend/CONTRACT.md` first.

Tests: `cd mock-backend && npm test`, `python3 tests/test_internal_contract.py`
