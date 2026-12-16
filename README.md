# AI Coding Agent Chatbot (Flutter + Django)

A ChatGPT-style programming assistant: register/login with JWT, chat about **any** programming
language, stream AI answers over SSE, view syntax-highlighted code, copy/download files, and
download multi-file projects as ZIP. AI calls go through an OpenAI-compatible API
(OpenRouter by default) with automatic fallback across up to 5 env-configured providers.

## Architecture

```
Flutter (Riverpod, Dio, secure storage)
  │  REST + SSE (text/event-stream), JWT access/refresh
  ▼
Django + DRF ── apps/accounts       custom user, register/login/logout/refresh, profile,
  │                                 change password, password reset
  ├─ apps/conversations  Conversation/Message (owner-scoped, indexed)
  ├─ apps/ai_engine      prompts, context window, provider chain + fallback,
  │                      exact-context caching, token tracking, chat + SSE streaming
  ├─ apps/providers      AIProvider metadata (NO keys in DB; keys are env-only)
  └─ apps/code_agent     fenced-code extraction, single-file + project-ZIP download,
                         code execution endpoint (disabled, see Remaining issues)
PostgreSQL + Redis (Docker Compose) — or SQLite/LocMem fallback locally when
DATABASE_URL / REDIS_URL are empty.
```

Provider fallback (`backend/apps/ai_engine/client.py`): providers are tried in priority order
(primary → fallback-2 … 5). HTTP 401/402/404/429/5xx, timeouts and connection errors move to the
next attempt (capped by `AI_MAX_PROVIDER_ATTEMPTS`); other 4xx errors fail fast. Once streaming
has emitted a token, the provider is never switched. Failures are logged by provider name/model
only — never keys. The system prompt (`prompts.py`) is language-agnostic and instructs the model
to emit one fenced block per file with a leading `# file: path` (or `// file:`, …) comment, which
the app uses for filenames and ZIP packaging. Conversation context is bounded
(`AI_CONTEXT_WINDOW` messages / `AI_MAX_INPUT_CHARS`), so follow-ups like “now convert it to
JavaScript” operate on the previous code.

## Project structure

```
compose.yaml  Makefile (the only Makefile — all backend/frontend/docker targets)  .env.example  README.md
backend/  config/  apps/{accounts,conversations,ai_engine,providers,code_agent,image_rag}/
          manage.py  requirements.txt  Dockerfile
frontend/ lib/{core,models,services,providers,features/{auth,chat,images,profile,settings},main.dart}
          pubspec.yaml  Dockerfile(Flutter web → nginx, /api + /media reverse-proxy)
```

## Quick start — Docker (Postgres + Redis + backend + Flutter web)

```bash
cp .env.example .env        # fill real OPENAI_API_KEY* values + DJANGO_SECRET_KEY
docker compose up --build   # frontend http://localhost:5001  backend http://localhost:8000
# first boot runs migrations + sync_providers, then gunicorn serves the API
```

**Phone/native clients:** the Compose frontend is a same-origin web app (nginx proxies `/api`
and `/media` to the backend), so any phone on the same Wi-Fi can use it at
`http://<your-PC-LAN-IP>:5001` — no code change needed. For a native app build on a physical
phone, run `flutter run --dart-define=API_BASE_URL=http://<your-PC-LAN-IP>:8000` (backend port
8000 is published by Compose).

## Quick start — local (SQLite fallback, no Postgres/Redis needed)

```bash
cp .env.example .env        # set real keys; leave DATABASE_URL/REDIS_URL empty for SQLite/LocMem,
                            # or set them to use your own Postgres/Redis
make backend-setup          # venv + pip install + migrate + sync_providers
make backend-run            # http://localhost:8000  (health: /api/health/)
make frontend-web           # Flutter on Chrome against http://localhost:8000
# Android emulator instead:  cd frontend && flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
# Physical device:           --dart-define=API_BASE_URL=http://<LAN-IP>:8000
```

Postgres locally: `DATABASE_URL=postgresql://user:pass@localhost:5432/coding_agent` ·
Redis locally: `REDIS_URL=redis://127.0.0.1:6379/0` (both already wired in Compose).

## Environment variables (`.env.example` is the template)

| Group | Variables |
|---|---|
| Providers 1–5 | `OPENAI_API_KEY[_2.._5]`, `OPENAI_BASE_URL[_2.._5]`, `OPENAI_MODEL[_2.._5]`, `OPENAI_STRONG_MODEL_2..5` |
| External data API | `DATA_API_KEY`, `DATA_API_KEY_HEADER`, `DATA_API_KEY_PREFIX` (loaded server-side, never exposed via API) |
| Django | `DJANGO_SECRET_KEY`, `DEBUG`, `ALLOWED_HOSTS`, `CORS_ALLOWED_ORIGINS` |
| DB / Redis | `DATABASE_URL`, `REDIS_URL` (empty → SQLite / in-process cache) |
| AI tuning | `AI_CONTEXT_WINDOW=20`, `AI_MAX_INPUT_CHARS`, `AI_MAX_OUTPUT_TOKENS`, `AI_CACHE_ENABLED/TTL`, `AI_PROVIDER_TIMEOUT`, `AI_MAX_PROVIDER_ATTEMPTS`, `AI_THROTTLE=30/min` |
| JWT | `JWT_ACCESS_MINUTES=60`, `JWT_REFRESH_DAYS=7` (rotation + blacklist on) |
| Optional execution | `CODE_EXECUTION_ENABLED=False` (keep off — see below) |

## API

Auth: `POST /api/auth/register/` · `POST /api/auth/login/` ({identifier, password} — email **or**
username) · `POST /api/auth/logout/` · `POST /api/auth/token/refresh/` ·
`POST /api/auth/password-reset/` (+ `.../confirm/`) · `POST /api/auth/change-password/` ·
`GET|PATCH /api/auth/profile/`

Conversations (owner-scoped): `GET|POST /api/conversations/` · `GET|PATCH|DELETE
/api/conversations/{id}/` (GET includes messages) · `GET|POST /api/conversations/{id}/messages/` ·
`?search=` filter, paginated lists.

AI: `GET /api/ai/models/` (provider/model metadata only, no keys) ·
`POST /api/ai/chat/` {conversation_id?, message, model?, strong?, regenerate?,
edit_from_message_id?} · `POST /api/ai/chat/stream/` and `POST /api/conversations/{id}/stream/`
(SSE: `meta` → `delta`* → `done` | `error`).

Code: `POST /api/code/extract/` · `POST /api/code/download/` {content, index?} (index → single
file, omitted → project ZIP) · `POST /api/code/execute/` → 503 while disabled.

Images (RAG): `POST /api/images/` (multipart `file` JPG/PNG/WebP/GIF ≤10 MB, optional
`question`/`conversation_id` — vision-describes + OCRs the picture, then answers grounded in it) ·
`GET /api/images/` · `GET|DELETE /api/images/{id}/` ·
`POST /api/images/{id}/ask/` {question, conversation_id?} (retrieves your relevant uploaded
images — embedding cosine when `OPENAI_EMBEDDING_MODEL` is set, lexical TF-cosine otherwise —
and answers from their descriptions/OCR). Normal chat also accepts `image_ids` to ground replies.
In the app: 📎 → *Attach image…*, type your question, send; or open **My Images** in the sidebar
to browse/ask/delete your uploaded pictures.

Ledgers: sidebar → **Ledgers** opens a dynamic filter over ledger/voucher rows
(`Voucher Number`, `Nepali Miti`, `Catagory`, `Ledger`, `Debit/Credit Amount`, …). Every
dropdown (Ledger, Category, Type, Account Group, Source) is built from the distinct values
in the loaded data, so any ledger the API returns is filterable with no code change, plus a
free-text search and debit/credit totals for the filtered rows. It currently runs on the
bundled sample response (`frontend/lib/core/ledger/sample_ledger_data.dart`, the
`MESSAGE`/`STATUS_CODE`/`data` envelope) because this repo has no ledger endpoint yet — for a
live API, pass `LedgerEntry.listFromResponseJson(decoded)` to `LedgerScreen` instead.

## Tests

```bash
make backend-test    # Django: auth flows, conversation isolation, provider fallback (faked
                     # 429/503/400), chat persistence/context, code extraction/ZIP — 11 tests
make frontend-analyze # flutter analyze + flutter test (code-segment parsing)
```

Verified end-to-end locally against a stub OpenAI-compatible server: register → login →
models (no keys leaked) → chat with primary returning 429 fell back to provider 2 → SSE
stream persisted both turns → ZIP contained `calc.py` + `README_AI_RESPONSE.md`.
`flutter build web --release` succeeds.

## Deployment notes

- Production: set `DEBUG=False`, a strong `DJANGO_SECRET_KEY`, real keys, Postgres/Redis URLs,
  restrict `ALLOWED_HOSTS`/`CORS_ALLOWED_ORIGINS`, serve HTTPS (Flutter web via the included
  nginx image or any static host with `flutter build web --dart-define=API_BASE_URL=https://…`),
  and configure a real email backend for password-reset mail (default is the console backend;
  in `DEBUG=True` the reset token is also returned in the API response for local testing).
- The Android manifest currently allows cleartext HTTP for local dev — remove
  `android:usesCleartextTraffic` for production HTTPS builds.
- Streaming uses sync workers (gunicorn); scale with more workers or move SSE to ASGI/Daphne
  under load. Keep `AI_THROTTLE` and JWT settings tuned per deployment.

## CI/CD — auto APK builds & in-app updates

Pushing a frontend change to `master` triggers `.github/workflows/build-apk.yml`: it runs
`flutter analyze` + `flutter test`, builds a release APK (`--build-number=1000+run_number`, so
every CI build is newer than the last), and publishes it as the rolling prerelease
**`latest-build`**. The installed Android app silently checks that release on startup
(`lib/core/update/`), compares build numbers, and — if newer — offers a dialog that downloads
the APK (with progress) and opens the Android installer. Settings → *Check for updates* does
the same check manually. No manual APK release needed anymore. A `vX.Y.Z` tag push publishes
a stable GitHub Release instead; **Actions → Run workflow** builds on demand. Backend-only
pushes are skipped via path filters (`frontend/**`).

**One-time setup (required for updates to install over an existing install):**

1. The release APK must always be signed with the *same* key, or Android refuses the update
   ("signature mismatch"). CI signs from GitHub Secrets. Add them at
   **Settings → Secrets and variables → Actions** (same values as the local
   `frontend/android/key.properties`):
   - `ANDROID_KEYSTORE_BASE64` — base64 of the keystore file
     (`base64 -w0 ~/.android/debug.keystore`)
   - `ANDROID_KEY_ALIAS` (`androiddebugkey` for the debug keystore)
   - `ANDROID_KEY_PASSWORD`, `ANDROID_STORE_PASSWORD` (`android` for the debug keystore)

   Without these secrets CI still builds, but with the runner's fresh debug key — such APKs
   will **not** install over an existing install. **Never lose/commit the keystore**: if it is
   lost, users must uninstall once and install fresh, after which a new CI key must be kept safe.
   Keep a backup outside the repo (and never commit `key.properties`/`*.jks`).
2. Optional repo **variable** `API_BASE_URL` (Settings → Variables → Actions) sets the backend
   URL baked into CI APKs (e.g. your LAN IP `http://192.168.1.50:8000`, or the public HTTPS URL
   in production). Empty means the app default `http://localhost:8000`. Note the URL is compiled
   in at build time, so a changed LAN IP needs a variable change + re-run.
3. The update check calls the GitHub API unauthenticated, so the repo must be **public** for
   installed apps to see `latest-build` (private repo → checks silently find nothing).

First install after enabling this still comes from a CI build: install any
`latest-build` (or tagged) APK once — from then on, pushes update it in place (one tap on
*Install* in the system dialog; Android requires the user to also allow "install unknown apps"
for this app the first time). The tracked APK formerly committed at the repo root is no longer
used; APKs now live only on GitHub Releases.

## Remaining issues (honest)

- **Code execution is disabled by design**: `POST /api/code/execute/` returns 503. Running user
  code safely needs an isolated container sandbox (CPU/memory/time limits, no network) — not yet
  implemented, and arbitrary code is never executed in the Django process.
- Local `.env` ships placeholder provider keys for slots 3–5; replace them (or remove) before use.
- Web downloads use `package:web` + `dart:js_interop` (migrated from deprecated `dart:html`);
  the UI imports `package:material_ui/material_ui.dart` (the `package:flutter/material.dart`
  replacement) and CI pins Flutter 3.50.1 so analyzer rules don't drift under `stable`.
