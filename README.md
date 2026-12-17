<div align="center">

<h1><img src="docs/design/social-preview.png" alt="Bastide. Your finances stay at home." width="830"></h1>

**A local-first personal finance manager for the desktop.**
Import your bank statements, see where your money goes, and keep your data on your machine.

[![CI](https://github.com/opierre/Bastide/actions/workflows/ci.yml/badge.svg)](https://github.com/opierre/Bastide/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Flutter-desktop-02569B?logo=flutter&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.14-3776AB?logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-sidecar-009688?logo=fastapi&logoColor=white)
![SQLite](https://img.shields.io/badge/SQLite-WAL-003B57?logo=sqlite&logoColor=white)

🇫🇷 French first · 🇬🇧 English

</div>

> [!IMPORTANT]
> **Your data never leaves your computer.** There are no bank connections, no cloud account and
> no telemetry. The backend listens on `127.0.0.1` only, and the optional AI runs on a local
> model.

## ✨ Features

| | |
|---|---|
| 📥 **Imports** | OFX/QFX statements, routed to the right account by its bank id, with deduplication and an import history that flags balance mismatches. |
| 📊 **Dashboard** | Monthly income and expenses, month-over-month trend, savings rate, and a breakdown by category. |
| 🏷️ **Categorisation** | Deterministic rules first, then an optional local model for the rest. Uncertain guesses go to a review queue, and a correction can become a rule. |
| 🔁 **Subscriptions** | Recurring charges detected automatically, including price changes and missed payments. |
| 🎯 **Goals** | Virtual savings envelopes that track progress without moving any money. |
| 🏠 **Patrimoine** | Mortgages with derived amortisation schedules and the debt ratio, a new-loan simulator against the HCSF limits, and a net-worth view across accounts, properties and loans. |
| 💾 **Backup** | Export everything to one `.bastide` file and restore it anywhere. |

## 🚀 Quick start

> [!TIP]
> **Just want to use Bastide?** Download it from the [Releases page](https://github.com/opierre/Bastide/releases)
> and follow the [install guide](docs/install.md) ([en français](docs/install.fr.md)). The steps
> below are for working on the code.

> [!NOTE]
> You need [uv](https://docs.astral.sh/uv/) and the [Flutter SDK](https://docs.flutter.dev/get-started/install)
> with desktop support enabled for your OS.

```bash
# 1 · backend — the local API sidecar
cd backend
uv sync
uv run alembic upgrade head
uv run uvicorn app.main:app --host 127.0.0.1 --port 8765 --reload

# 2 · frontend — in a second terminal
cd frontend
flutter pub get
flutter run -d windows   # or macos / linux
```

`uv run python -m app` (or `bastide-backend`) starts the backend the way the desktop app will:
it backs up and migrates the database itself, then prints `READY <port> <version>`. It takes
`--port 0` for a free port, `--data-dir` for another data folder, and `--exit-on-stdin-close`.
Logs go to stderr and to `logs/backend.log` in the data folder. Use the `uvicorn` command above
when you want `--reload`.

> [!TIP]
> **AI categorisation is optional.** Run [Ollama](https://ollama.com) or `llama-server` with a
> small model (Gemma 4 E4B by default), then switch it on under **Paramètres → Données → IA
> locale**; an Ollama on its default port is detected and offered there. Without a model, the rules still categorise everything they match, and the rest goes
> to the review queue.

With the backend running, interactive API docs are served at <http://127.0.0.1:8765/docs>.

## 🧱 How it works

```mermaid
flowchart LR
    UI["Flutter desktop app<br/>Riverpod · fr/en"] -- "REST · loopback only" --> API["FastAPI sidecar<br/>Python 3.14"]
    API --> DB[("SQLite · WAL<br/>SQLAlchemy + Alembic")]
    API -. optional .-> LLM["Local LLM runtime<br/>Ollama / llama-server"]
```

- **Money is integer minor units**, and rates are integer basis points. Floats are never used.
- **Derived figures are not stored.** Amortisation schedules, simulations and net worth are
  computed from what you declared, so they can't go out of sync with it.
- **Feature-first** on both sides: each feature owns its routes, models and services in the
  backend, and its screens and state in the frontend.

## 📚 Documentation

| Document | What's inside |
|----------|---------------|
| [`docs/database.md`](docs/database.md) | ER diagram and constraints, **generated** from the migrated database |
| [`docs/api.md`](docs/api.md) | Every endpoint, **generated** from the OpenAPI schema |
| [`docs/install.md`](docs/install.md) | Installing, updating and uninstalling the app, where the data lives ([fr](docs/install.fr.md)) |
| [`docs/development.md`](docs/development.md) | Setup, running, CI checks, and working with coding agents |
| [`docs/logo-packs.md`](docs/logo-packs.md) | Building and sharing a rule pack with logos, and adding logo links to `fr-common` |
| [`docs/design/`](docs/design/) | The binding design system and one spec per panel |
| [`.claude/skills/`](.claude/skills/) | Area-by-area rules for coding agents (database, testing, i18n, …) |

> [!NOTE]
> The schema and API references are checked by the test suite and fail CI when they go stale.
> After changing a migration or a route, regenerate them from `backend/` with
> `uv run python -m scripts.schema_doc` and `uv run python -m scripts.api_doc`.

## 🗂️ Repository layout

```
Bastide/
├── backend/            FastAPI sidecar · app/features/<feature>/ · Alembic migrations · pytest
├── frontend/           Flutter desktop app · lib/features/<feature>/ · ARB l10n (fr, en)
├── docs/               generated references, design specs, JSON schemas, dev guide
├── .claude/skills/     conventions for coding agents
└── CLAUDE.md           global agent conventions (backend/ and frontend/ extend it)
```

## 🤝 Conventions

- **Commits** follow [Conventional Commits](https://www.conventionalcommits.org/):
  `type(scope): subject`, one logical change each.
- **i18n from day one.** User-facing text is never hard-coded, and French and English stay in
  parity.
- **Tests ship with every change**, with external dependencies (model, network, clock,
  filesystem) mocked. CI runs `ruff`, `ty` and `pytest` on the backend, and `analyze`, `format`,
  `gen-l10n` and `test` on the frontend, plus dependency-vulnerability and secret scanners.
- **Fixed chrome.** The sidebar and top bar are identical on every panel.

Want to help? Read [`CONTRIBUTING.md`](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md).

## 📄 License

Bastide is licensed under the [GNU Affero General Public License v3.0](LICENSE). You may use,
modify and share it, but if you distribute a modified version or offer it as a network service,
you must release its source under the same license.

The bundled Geist and Geist Mono fonts keep their own SIL Open Font License. The Bastide name
and logo are not covered by the AGPL.
