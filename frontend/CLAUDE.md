# CLAUDE.md — Frontend (Flutter / Dart)

> Stack-specific conventions for `frontend/`. Inherits the root `CLAUDE.md`.

## Load before working

- **flutter-frontend** — all Flutter/Dart work: building screens, widgets, Riverpod controllers/providers, API client, DTO mapping, navigation, state wiring.
- **design-system** — visual work: building screens, styling, theming, layout, icons, brand logos.
- **i18n-l10n** — user-facing text, date/number/currency formatting, locale handling.
- **testing** — flutter_test + mocktail conventions; tests are user stories only.
- **git-conventional-commits** — when committing.

## Tools

- **Flutter** (latest stable) · **Dart** with full type hints.
- **Riverpod** — state management. Controllers, providers, immutable state.
- **intl** · **flutter_localizations** — i18n/l10n with ARB files (`l10n/app_fr.arb`, `l10n/app_en.arb`).
- **flutter_test** · **mocktail** — testing. User-story widget tests only.

## Structure

- `lib/core/` — theme, route table, session, API client, l10n, utilities. Imports no feature.
- `lib/app/` — the composition root: the router, which wires features into the shell.
- `lib/features/` — one folder per feature (accounts, imports, transactions, rules, recurring, goals, mortgages, simulator, networth, …). Each feature owns its screens, controllers, providers, and widgets, and publishes what others may use in `features/<feature>/<feature>.dart`.
- `l10n/` — ARB files for translations (French and English).
- `test/` — flutter_test, mocktail.
- `main.dart` — entry point.
- `pubspec.yaml` — dependencies.

## Key rules

- **No logic in widgets.** Widgets are presentation only. All state and business logic live in Riverpod controllers/providers.
- **Feature-first folder shape.** A feature owns its screens, controllers, and widgets; another feature imports only its entry point (`test/core/feature_boundaries_spec.dart` checks it — see the architecture skill).
- **Immutable models.** Use `@immutable` or freezed.
- **No hard-coded strings.** All user-facing text comes from ARB files and localizations.
- **Format at the edge.** Money, dates, numbers are formatted using `intl` and the current locale at the point of display.
- **Fixed chrome invariant.** The sidebar and top bar keep the same position and behaviour on every screen. There is no bottom bar. A panel reaches the chrome only through the top bar's contextual-controls slot (`AppShell.actionsBuilder`); the collapsible sidebar is chrome state, not panel state.
- **`docs/design/00-design-system.md` is binding** for every visual value, and `docs/design/NN-*.md` for each panel (`01-index.md` lists them). Never invent a color, font, radius, or spacing value — add it to the design system first, then to `core/theme/tokens.dart`.

## Backend modes

The app reaches the backend one of two ways; `core/backend/` decides which at launch.

- **Supervised** (packaged builds): the app starts `bastide-backend` from `backend/` beside its
  executable (`Contents/Resources/backend/` on macOS) with `--port 0`, a fresh session token in
  `BASTIDE_SESSION_TOKEN`, and waits for its `READY <port> <version>` line.
  `--dart-define=BASTIDE_BACKEND_EXECUTABLE=<path>` points a dev build at a locally frozen
  backend to exercise this path.
- **External** (dev): the app uses a backend that is already running and starts nothing.
  - `--dart-define=BASTIDE_BACKEND_URL=http://127.0.0.1:8765` forces it, in any build.
  - Add `--dart-define=BASTIDE_SESSION_TOKEN=<token>` if the backend was started with one.
  - A **debug** build with no packaged backend falls back to `http://127.0.0.1:8765` on its
    own, so `uv run python -m app` + `flutter run` work with no flags. Release builds never
    fall back.

## See also

- Root `CLAUDE.md` for global conventions.
- `docs/api.md` for the generated endpoint reference; `docs/design/` for the binding design specs.
