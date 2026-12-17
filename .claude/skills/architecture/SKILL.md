---
name: architecture
description: Use whenever creating or moving files, adding a feature, wiring the Flutter frontend to the Python backend, or making any structural/layering decision in the Bastide monorepo. Defines the monorepo layout, feature-first boundaries, the localhost sidecar coupling, and the dependency rules every other skill assumes. Consult before scaffolding anything new.
---

# Architecture

Authoritative source for *where code goes* and *what may depend on what* in this monorepo.
This skill is the enforceable rule set.

## Non-negotiables

- **Monorepo, two packages.** `backend/` (Python/FastAPI) and `frontend/` (Flutter). Shared
  docs/skills live at the root. Never create a third top-level code package without asking
  the user first.
- **Local sidecar coupling.** The Flutter app launches and supervises the FastAPI process,
  which listens on `127.0.0.1` only. **Never bind `0.0.0.0`.** No code assumes a remote server.
- **Feature-first, vertical slices.** A feature owns everything it needs. Cross-feature reach-in
  is forbidden — features talk through well-defined service interfaces or the API, never by
  importing each other's internals. On the frontend, a feature's published interface is its entry
  point, `lib/features/<name>/<name>.dart`; `frontend/test/architecture_spec.dart` enforces it.
- **Local-first.** No network calls except the opt-in local inference runtime on loopback,
  the opt-in update check (`features/updates`: GitHub's latest-release API, at most once a
  day, carrying nothing about the user), the opt-in download of a rule pack's linked logos
  (`features/rules/packs/download.py`: `https://upload.wikimedia.org/wikipedia/commons/` only, redirects
  included, nothing about the user), and the picture at an address the user pastes
  (`frontend/lib/core/pictures/picture_download.dart`, fetched by the app, never the backend).
  No telemetry, no cloud calls.

## Backend layering (strict, one direction)

```
routes  →  services  →  repositories  →  models (SQLAlchemy)
  │           │              │
schemas    (pure logic)   (all DB access)
(Pydantic)
```

- **routes/** — thin. Parse/validate via Pydantic schemas, call one service, map result to a
  response schema. No business logic, no direct DB/session access.
- **services/** — business logic. Dependencies (repos, clock, inference client)
  are injected so API tests can replace the external ones. Services never touch FastAPI request objects.
- **repositories/** — the *only* place that touches the SQLAlchemy session/queries. Return
  domain objects, not ORM rows leaking upward where avoidable.
- **models/** — SQLAlchemy ORM. No business logic.
- **schemas/** — Pydantic v2 I/O models. Distinct from ORM models. Never expose ORM models
  directly over the API.

A layer may depend only on the layer to its right. Routes never import repositories; services
never import FastAPI. Violations are bugs.

### Backend feature folder shape

```
backend/app/features/<feature>/
├── router.py        # APIRouter, thin endpoints
├── schemas.py       # Pydantic request/response
├── service.py       # business logic
├── repository.py    # DB access
├── models.py        # SQLAlchemy models for this feature
└── __init__.py
```

`core/` holds cross-cutting infrastructure only: `config.py`, `db.py` (engine/session), 
`security.py`, `errors.py`, `deps.py` (FastAPI dependencies). Feature code imports from `core`,
never the reverse.

## Frontend layering (Flutter, Riverpod)

```
UI (screens/widgets)  →  controllers/providers (Riverpod)  →  repositories  →  api client
```

- **Widgets contain no business logic.** They read state from providers and call controller
  methods. No HTTP, no parsing, no formatting logic inline.
- **controllers/providers** — state + orchestration (Riverpod `Notifier`/`AsyncNotifier`).
- **repositories** — call the API client, map JSON ↔ immutable Dart models.
- **api client** — single typed HTTP client (base URL = the sidecar). One place owns
  auth-header injection and error mapping.

### Frontend feature folder shape

```
frontend/lib/features/<feature>/
├── presentation/    # screens + widgets
├── application/     # Riverpod controllers/providers
├── data/            # repository + DTO mapping
└── domain/          # immutable models for this feature
```

`core/` holds `theme/`, `router/` (route names), `api/` (client), `l10n/` and shared widgets. The
fixed sidebar and top bar (see design-system skill) live there because they are app-wide
invariants, not feature-owned. `lib/app/` is the composition root: it holds the router and may
import features; `core/` may not.

## API contract is the boundary

The backend's Pydantic schemas are the single source of truth for the REST contract shared by
both packages (listed in the generated `docs/api.md`). When it changes: backend schema first, then frontend DTO — ideally in
one commit (`feat(api): ...`) so the two sides never drift. Generate the frontend client from
the backend's OpenAPI where practical rather than hand-maintaining two copies.

## When you (the agent) are unsure

- New cross-cutting concern? It goes in `core/`, not a feature.
- Logic needed by two features? Extract a service; do not import one feature from another.
- Tempted to call the DB from a route or an HTTP client from a widget? Stop — that violates
  layering. Route the call through the proper layer.
- A decision not covered by the skills? Surface it to the user instead of guessing.
