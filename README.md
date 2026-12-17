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
> **Your financial data stays on your computer.** There are no bank connections, no cloud account
> and no telemetry. The backend listens on `127.0.0.1` only, and the optional AI runs on a local
> model.

## ✨ Features

| | |
|---|---|
| 📥 **Imports** | OFX/QFX statements, routed to the right account and deduplicated. |
| 📊 **Dashboard** | Income, expenses, savings rate and spending by category, month by month. |
| 🏷️ **Categorisation** | Your rules first, then an optional local model. Uncertain guesses go to a review queue. |
| 🔁 **Subscriptions** | Recurring charges detected automatically, with price changes and missed payments. |
| 🎯 **Goals** | Virtual savings envelopes that track progress without moving any money. |
| 🏠 **Patrimoine** | Loans, a new-loan simulator, investments you value yourself, and your net worth. |
| 💾 **Backup** | Export everything to one `.bastide` file and restore it anywhere. |

## 📦 Install

Download Bastide for Windows, macOS or Linux from the
[Releases page](https://github.com/opierre/Bastide/releases) and follow the
[install guide](docs/install.md) ([en français](docs/install.fr.md)).

## 🚀 Quick start

To run Bastide from source, you need [uv](https://docs.astral.sh/uv/) and the
[Flutter SDK](https://docs.flutter.dev/get-started/install) with desktop support for your OS.

```bash
# 1 · backend
cd backend
uv sync
uv run alembic upgrade head
uv run uvicorn app.main:app --host 127.0.0.1 --port 8765 --reload

# 2 · frontend, in a second terminal
cd frontend
flutter pub get
flutter run -d windows   # or macos / linux
```

The [development guide](docs/development.md) covers the rest: local AI, checks, packaging and
releases.

## 🧱 How it works

```mermaid
flowchart LR
    UI["Flutter desktop app<br/>Riverpod · fr/en"] -- "REST · loopback only" --> API["FastAPI sidecar<br/>Python 3.14"]
    API --> DB[("SQLite · WAL<br/>SQLAlchemy + Alembic")]
    API -. optional .-> LLM["Local LLM runtime<br/>Ollama / llama-server"]
```

## 📚 Documentation

| Document | What's inside |
|----------|---------------|
| [Install guide](docs/install.md) ([fr](docs/install.fr.md)) | Installing, updating, backing up, and where your data lives |
| [Contributing](CONTRIBUTING.md) | Reporting issues, project rules, commits and pull requests |
| [Development guide](docs/development.md) | Setup, repository layout, checks, packaging and releases |
| [API](docs/api.md) · [Database](docs/database.md) | References generated from the code |
| [Design system](docs/design/01-index.md) | The binding design specs, one per panel |
| [Logo packs](docs/logo-packs.md) | Building and sharing a rule pack with logos |

## 📄 License

Bastide is licensed under the [GNU Affero General Public License v3.0](LICENSE). You may use,
modify and share it, but if you distribute a modified version or offer it as a network service,
you must release its source under the same license.

The bundled Geist and Geist Mono fonts keep their own SIL Open Font License. The Bastide name
and logo are not covered by the AGPL.
