---
name: testing
description: Use whenever writing or changing tests, or deciding what to mock, in Bastide. Defines what gets tested (backend public HTTP API only, frontend user stories only), the pytest and flutter_test + mocktail conventions, the mock-everything-external rule, the money/dedup/i18n assertions every feature needs, and the per-slice definition of done. Consult before finishing any feature slice.
---

# Testing

Every feature slice ships with tests; external dependencies are mocked. Tests are part of the
Definition of Done, not an afterthought.

## What gets tested — and what does not

**Test behaviour through the public surface, never the internals.** A test must survive any
refactor that keeps the behaviour. That keeps the suite small and stops it from freezing the
code's shape.

- **Backend: the HTTP API only.** Tests call endpoints (`TestClient`, WebSocket) and assert the
  response, or what a later call returns. No test imports a service, an engine, a parser, a
  repository or a model to call it directly. An algorithm (OFX parsing, recurring detection,
  amortization, rule matching) is tested through the endpoint that runs it: import a fixture file
  and read the transactions back; run detection and read the series.
- **Frontend: user stories only.** A test pumps a screen (or the app shell), plays what a user does
  — tap, type, pick, navigate — and asserts what the user sees, with the api client mocked. No
  test of a controller, a provider, a formatter, a core widget or a design token on its own.
  No assertions on colours, motion timings, pixel heights or theme tokens.
- **Few tests per use case.** One happy path, plus one test per business rule a user could hit.
  Edge cases of the same rule go in one parametrized test, not one test each.
- **Allowed exceptions**, kept minimal: repo guards (migration chain round-trip, `docs/api.md`
  and `docs/database.md` freshness, ARB fr↔en parity) and a small smoke set for the desktop
  packaging (the sidecar starts and prints `READY`, the CLI runs, the version agrees, the app
  launches its backend). Nothing else outside the two surfaces above.

## Principles

- **Mock everything external and non-deterministic**: the inference runtime, network, the system
  clock, and randomness where assertions need determinism.
- **Use real where it's cheap and central**: the DB schema (temp SQLite built from Alembic) behind
  the API. Don't mock the thing under test.
- Tests are fast, isolated, and order-independent. No shared mutable global state between tests.

## Backend (pytest)

- Layout mirrors `app/`: `backend/tests/features/<feature>/test_<feature>.py`, plus
  `tests/fixtures/`. One file per feature unless it grows past readability.
- `TestClient` against a temp, migrated SQLite. Assert status codes, the **error envelope**
  shape, and the data a follow-up read returns.
- Auth gating and user-scoping are checked once, across every route, not per feature.
- Use fixtures/factories for data; **no float money in any fixture**.
- **Invented data only.** A bug found on the user's statements is reproduced with made-up values
  (`CARTE X4821`, `400000XXXXXX4821`, `-512.40`, `CAFE DU PORT`), never their card digits,
  amounts, merchants or dates.
- Tooling: `uv run pytest -n 2`; `ruff` + `ty` must pass on test code too.

## Frontend (flutter_test + mocktail)

- One test file per screen or flow under `test/features/<feature>/`. Each `testWidgets` is
  named after the story ("an OFX file imports in one step and confirms with a toast").
- Mock at the edge of the feature: the api client with `mocktail`, or a fake controller from
  `test/support/`. Assert what the user sees and what reaches that edge.
- Cover the error path a user sees (error state + retry) once per screen.
- Run each screen once under **en** (fr is the default) to catch hard-coded strings.
- No widget test hits a real network or sidecar. `flutter test --concurrency=1`.

## Assertions every feature should cover

- **Money**: integer minor units end-to-end; signs correct (expense negative); display
  formatting matches locale.
- **Imports**: re-importing an identical file inserts zero rows; encodings/decimal/date variants
  parse (real fixture files, through the import endpoint).
- **Categorization**: rule priority + first-match-wins; `source=user` never overridden;
  confidence threshold routes to assign vs review; runtime-absent path still succeeds.
- **Security**: every route rejects anonymous requests and never shows another user's rows.
- **i18n**: ARB key parity (fr ↔ en).

## CI

CI runs: backend `ruff` + `ty` + `pytest`; frontend `flutter analyze` + `flutter test`; the ARB
parity check; migrations apply on an empty DB. A red CI blocks merge.

## Commit hygiene

Test-only changes commit as `test(scope): ...`. A feature commit may include its tests; a slice
is not "done" (and shouldn't be committed as `feat`) without them.
