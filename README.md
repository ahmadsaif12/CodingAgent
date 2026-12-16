# AI Coding Agent

![CI](https://github.com/ahmadsaif12/CodingAgent/actions/workflows/build-apk.yml/badge.svg)
![Flutter](https://img.shields.io/badge/Flutter-3.50.1-02569B?logo=flutter)
![Django](https://img.shields.io/badge/Django-6.1-092E20?logo=django)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql)
![Redis](https://img.shields.io/badge/Redis-7-DC382D?logo=redis)

A ChatGPT-style AI programming assistant for web and Android: JWT auth, streaming chat about
any programming language, syntax-highlighted code with copy/download and multi-file project
ZIP export, image-based Q&A (RAG), and signed in-app APK updates published by CI.

## Table of Contents

- [Features](#features)
- [Tech Stack](#tech-stack)
- [Architecture](#architecture)
- [Project Structure](#project-structure)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [API Overview](#api-overview)
- [Cache (Redis)](#cache-redis)
- [In-App Updates & CI/CD](#in-app-updates--cicd)
- [Testing](#testing)
- [Deployment](#deployment)
- [Security Notes](#security-notes)
- [Known Limitations](#known-limitations)

## Features

- **Auth** — register, then log in (register never creates a session; the app returns to the
  login form with the email pre-filled). Login by email or username, JWT access/refresh with
  rotation + blacklist, profile, change-password, password reset.
- **Streaming chat** — SSE responses (`meta → delta → done`), conversation history with a
  bounded context window, regenerate and edit-and-resend.
- **Multi-provider AI** — up to 5 OpenAI-compatible providers (OpenRouter by default) with
  automatic fallback on 401/402/404/429/5xx, timeouts and connection errors. Keys live in
  environment variables only — never in the database or the API responses.
- **Code output** — one fenced block per file with a `# file: path` header; syntax
  highlighting, copy, single-file download, and full-project ZIP download.
- **Images (RAG)** — attach a picture in chat or via My Images; the backend vision-describes
  and OCRs it, stores it per user, and answers grounded in your relevant uploads.
- **Ledgers** — dynamic filter screen over ledger/voucher rows; every dropdown is built from
  the loaded data, with free-text search and debit/credit totals.
- **In-app updates** — every push to `master` is built by CI and published as a rolling
  release; the installed app detects it on startup/resume and updates itself in place.
- **Dark/light themes**, ChatGPT-style UI (sidebar, composer, greeting empty state).

## Tech Stack

| Layer | Technology |
|---|---|
| Frontend | Flutter 3.50.1, Riverpod, Dio, `flutter_secure_storage`, `flutter_markdown_plus` |
| Backend | Python 3.12, Django 6.1, Django REST Framework, Simple JWT, Gunicorn |
| AI | OpenAI-compatible APIs (OpenRouter default), provider fallback chain |
| Data | PostgreSQL 16 (SQLite fallback locally), Redis 7 (in-process cache fallback) |
| Infra | Docker Compose (local), Render (production backend), GitHub Actions (APK CI/CD) |

## Architecture

```
Flutter app (Riverpod, Dio, secure storage)
  │  REST + SSE (text/event-stream), JWT access/refresh
  ▼
Django + DRF ── apps/accounts       custom user, register/login/logout/refresh,
  │                                 profile, change password, password reset
  ├─ apps/conversations  Conversation/Message (owner-scoped, indexed)
  ├─ apps/ai_engine      prompts, bounded context, provider chain + fallback,
  │                      exact-context AI cache (Redis), token tracking, SSE streaming
  ├─ apps/providers      AIProvider metadata sync (no keys in DB; keys are env-only)
  ├─ apps/code_agent     fenced-code extraction, single-file + project-ZIP download
  │                      (code execution endpoint disabled by design, returns 503)
  └─ apps/image_rag      image upload, vision description + OCR, retrieval Q&A
        │
        ├── PostgreSQL (conversations, messages, users, images)
        └── Redis (AI response cache; LocMem fallback when REDIS_URL is empty)
```

Providers are tried in priority order (primary → fallback-2 … 5). Once streaming has emitted
a token from a provider, it is never switched mid-response. Failures are logged by provider
name/model only — never keys. Conversation context is bounded (`AI_CONTEXT_WINDOW` messages,
`AI_MAX_INPUT_CHARS`), so follow-ups like "now convert it to JavaScript" operate on the
previous code.

## Project Structure

```
CodingAgent/
├── .github/
│   └── workflows/
│       └── build-apk.yml        # Analyze/test → release APK → rolling "latest-build" release
├── backend/                     # Django API
│   ├── config/                  # Project settings, URLs, WSGI/ASGI entrypoints
│   ├── apps/
│   │   ├── accounts/            # Custom user, JWT auth, profile, password reset
│   │   ├── conversations/       # Conversation & Message models and APIs
│   │   ├── ai_engine/           # Prompts, provider client/fallback, streaming, AI cache
│   │   ├── providers/           # Provider metadata model + sync_providers command
│   │   ├── code_agent/          # Code extraction and file/ZIP download
│   │   └── image_rag/           # Image upload, OCR/vision, retrieval Q&A
│   ├── media/                   # Uploaded images (volume-mounted in Compose)
│   ├── manage.py
│   ├── requirements.txt
│   └── Dockerfile               # Backend image (Compose)
├── frontend/                    # Flutter app (Android + Web)
│   ├── lib/
│   │   ├── main.dart            # App entry; auth-gated home, update check on start/resume
│   │   ├── core/
│   │   │   ├── config/          # API base URL, GitHub repo/tag for updates
│   │   │   ├── theme/           # Dark/light Material themes
│   │   │   ├── update/          # In-app updater: check, download, install APK
│   │   │   ├── ledger/          # Ledger filtering + bundled sample data
│   │   │   └── utils/           # Downloads, media URL helpers
│   │   ├── features/
│   │   │   ├── auth/            # Login / register screens
│   │   │   ├── chat/            # Chat screen, sidebar, composer, message bubbles
│   │   │   ├── images/          # My Images (browse, ask, delete)
│   │   │   ├── ledger/          # Ledger viewer with dynamic filters
│   │   │   ├── profile/         # Profile expose/edit, password change
│   │   │   └── settings/        # Theme, manual "Check for updates"
│   │   ├── models/              # User, Conversation, ChatMessage, AiModel, UploadedImage, LedgerEntry
│   │   ├── providers/           # Riverpod state: auth, chat, theme
│   │   └── services/            # ApiClient (JWT + refresh), AuthService, ChatService, TokenStorage
│   ├── android/                 # Android host (installer channel + FileProvider for updates)
│   ├── ios/  linux/  macos/  windows/   # Flutter platform runners
│   ├── web/                     # Web host assets
│   ├── test/                    # Widget/unit tests (auth, chat UI, updater, ledger)
│   ├── pubspec.yaml
│   ├── nginx.conf               # Web image: reverse-proxies /api and /media
│   └── Dockerfile               # Flutter web → nginx image
├── compose.yaml                 # Postgres + Redis + backend + frontend (web)
├── Dockerfile                   # Backend image for Render (build context = repo root)
├── render.yaml                  # Render blueprint for the backend service
├── Makefile                     # backend / frontend / docker shortcuts (see below)
├── .env.example                 # Environment template (copy to .env, fill real values)
└── README.md                    # This file — the only README in the project
```

Generated/local folders (`backend/venv/`, `frontend/build/`, `.dart_tool/`, `__pycache__/`)
are git-ignored and not part of the structure above.

## Quick Start

### Docker (recommended)

```bash
cp .env.example .env        # Fill real OPENAI_API_KEY* values + DJANGO_SECRET_KEY
docker compose up --build   # Frontend http://localhost:5001 · Backend http://localhost:8000
```

First boot runs migrations + `sync_providers`, then Gunicorn serves the API. Compose wires
Postgres, Redis (`REDIS_URL=redis://redis:6379/0`), and the web frontend (nginx proxies
`/api` and `/media` to the backend), so any phone on the same Wi-Fi can use
`http://<your-PC-LAN-IP>:5001` with no code change.

### Local development (SQLite + in-process cache fallback)

```bash
cp .env.example .env        # Real keys; leave DATABASE_URL/REDIS_URL empty for SQLite/LocMem
make backend-setup          # venv + pip install + migrate + sync_providers
make backend-run            # http://localhost:8000  (health: /api/health/)
make frontend-web           # Flutter in Chrome against http://localhost:8000
```

Postgres locally: `DATABASE_URL=postgresql://user:pass@localhost:5432/coding_agent` ·
Redis locally: `REDIS_URL=redis://127.0.0.1:6379/0` (both already wired in Compose).

### Android app

```bash
cd frontend
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000   # Android emulator
flutter run --dart-define=API_BASE_URL=http://<LAN-IP>:8000   # Physical device on same Wi-Fi
flutter build apk --release                                  # Release APK (signed per android/key.properties)
```

### Makefile shortcuts

| Command | Description |
|---|---|
| `make backend-setup` | Create venv, install deps, migrate, sync providers |
| `make backend-run` | Run Django dev server (:8000) |
| `make backend-test` | Run Django tests (`apps`) |
| `make backend-migrate` | Makemigrations + migrate + sync providers |
| `make backend-check` | `manage.py check` |
| `make backend-shell` | Django shell |
| `make frontend-deps` | `flutter pub get` |
| `make frontend-run` | `flutter run` against localhost API |
| `make frontend-web` | Flutter web in Chrome |
| `make frontend-analyze` | `flutter analyze` |
| `make frontend-test` | `flutter test` |
| `make frontend-build-web` | Release web build |
| `make docker-up` / `docker-down` / `docker-logs` | Compose lifecycle |

## Configuration

### Backend environment variables (`.env.example` is the template)

| Group | Variables |
|---|---|
| Providers 1–5 | `OPENAI_API_KEY[_2.._5]`, `OPENAI_BASE_URL[_2.._5]`, `OPENAI_MODEL[_2.._5]`, `OPENAI_STRONG_MODEL_2..5` |
| External data API | `DATA_API_KEY`, `DATA_API_KEY_HEADER`, `DATA_API_KEY_PREFIX` (loaded server-side, never exposed via API) |
| Django | `DJANGO_SECRET_KEY`, `DEBUG`, `ALLOWED_HOSTS`, `CORS_ALLOWED_ORIGINS` |
| DB / Redis | `DATABASE_URL`, `REDIS_URL` (empty → SQLite / in-process cache) |
| AI tuning | `AI_CONTEXT_WINDOW=20`, `AI_MAX_INPUT_CHARS`, `AI_MAX_OUTPUT_TOKENS`, `AI_CACHE_ENABLED`, `AI_CACHE_TTL=300`, `AI_PROVIDER_TIMEOUT`, `AI_MAX_PROVIDER_ATTEMPTS`, `AI_THROTTLE=30/min` |
| JWT | `JWT_ACCESS_MINUTES=60`, `JWT_REFRESH_DAYS=7` (rotation + blacklist on) |
| Optional execution | `CODE_EXECUTION_ENABLED=False` (keep off — see Known Limitations) |

### Frontend build-time defines

| Define | Default | Purpose |
|---|---|---|
| `API_BASE_URL` | Production Render URL (`lib/core/config/app_config.dart`) | Backend origin; use LAN IP/emulator host for local dev |
| `GITHUB_REPO` | `ahmadsaif12/CodingAgent` | Repo polled by the in-app updater (CI overrides with `github.repository`) |

### GitHub Actions secrets & variables

Required for installable CI APKs (see [In-App Updates](#in-app-updates--cicd)): secrets
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`,
`ANDROID_STORE_PASSWORD`. Optional variable: `API_BASE_URL`.

## API Overview

| Area | Endpoints |
|---|---|
| Auth | `POST /api/auth/register/` (returns user only — no session; log in next) · `POST /api/auth/login/` (`{identifier, password}` — email **or** username) · `POST /api/auth/logout/` · `POST /api/auth/token/refresh/` · `POST /api/auth/password-reset/` (+ `.../confirm/`) · `POST /api/auth/change-password/` · `GET\|PATCH /api/auth/profile/` |
| Conversations | `GET\|POST /api/conversations/` · `GET\|PATCH\|DELETE /api/conversations/{id}/` (GET includes messages) · `GET\|POST /api/conversations/{id}/messages/` · `?search=` filter, paginated, owner-scoped |
| AI | `GET /api/ai/models/` (metadata only, no keys) · `POST /api/ai/chat/` (`{conversation_id?, message, model?, strong?, regenerate?, edit_from_message_id?}`) · `POST /api/ai/chat/stream/` and `POST /api/conversations/{id}/stream/` (SSE: `meta → delta* → done \| error`) |
| Code | `POST /api/code/extract/` · `POST /api/code/download/` (`{content, index?}` — index → single file, omitted → project ZIP) · `POST /api/code/execute/` → 503 while disabled |
| Images (RAG) | `POST /api/images/` (multipart `file` JPG/PNG/WebP/GIF ≤ 10 MB, optional `question`/`conversation_id`) · `GET /api/images/` · `GET\|DELETE /api/images/{id}/` · `POST /api/images/{id}/ask/` (`{question, conversation_id?}` — embedding cosine when `OPENAI_EMBEDDING_MODEL` is set, lexical TF-cosine otherwise). Normal chat also accepts `image_ids`. In the app: attach via 📎 in the composer, or browse under **My Images**. |
| Ledgers | No backend endpoint yet — the app filters the bundled sample envelope (`frontend/lib/core/ledger/sample_ledger_data.dart`). For a live API, feed `LedgerEntry.listFromResponseJson(decoded)` into `LedgerScreen`; all dropdowns rebuild from the returned rows. |

## Cache (Redis)

Django's default cache is Redis whenever `REDIS_URL` is set, otherwise an in-process
LocMem cache (`backend/config/settings.py`):

- **Docker Compose:** a `redis:7-alpine` service runs next to the backend and
  `REDIS_URL=redis://redis:6379/0` is injected automatically.
- **Local dev:** set `REDIS_URL=redis://127.0.0.1:6379/0` with a local Redis, or leave it
  empty for the LocMem fallback.
- **Production (Render):** Render free web services do not bundle Redis — set `REDIS_URL`
  to an external Redis (e.g. Upstash) to enable it, or leave it empty for LocMem
  (single-worker deployments share it in-process; it resets on restart).

The cache currently stores exact-context AI responses (`apps/ai_engine/services.py`, TTL
`AI_CACHE_TTL`, default 300s, toggle `AI_CACHE_ENABLED`). Reads/writes are best-effort: if
Redis is unreachable the chat still completes as a cache miss (short 2s socket timeouts in
settings keep failures fast instead of hanging requests).

## In-App Updates & CI/CD

Pushing a frontend change to `master` triggers `.github/workflows/build-apk.yml`: it runs
`flutter analyze` + `flutter test`, builds a release APK
(`--build-number=1000+GITHUB_RUN_NUMBER`, so every CI build is newer than the last), and
publishes it as the rolling prerelease **`latest-build`**. A `vX.Y.Z` tag push publishes a
stable GitHub Release instead; **Actions → Run workflow** builds on demand. Backend-only
pushes are skipped via path filters (`frontend/**`).

The installed app (`frontend/lib/core/update/`) checks that release on startup and whenever
it resumes (throttled to once per 30 minutes; *"Later"* snoozes a build for 24h), compares
build numbers, and — if newer — offers a dialog that downloads the APK with progress and
opens the Android installer. Settings → *Check for updates* forces the same check manually.
No manual APK download or release handling is needed after the one-time setup below.

**One-time setup (required for updates to install over an existing install):**

1. The release APK must always be signed with the *same* key, or Android refuses the update
   ("signature mismatch" — the app now detects this and shows instructions instead of a
   silent installer failure). CI signs from GitHub Secrets. Add them at
   **Settings → Secrets and variables → Actions** (same values as local
   `frontend/android/key.properties`):
   - `ANDROID_KEYSTORE_BASE64` — base64 of the keystore file
     (`base64 -w0 ~/.android/debug.keystore`)
   - `ANDROID_KEY_ALIAS` (`androiddebugkey` for the debug keystore)
   - `ANDROID_KEY_PASSWORD`, `ANDROID_STORE_PASSWORD` (`android` for the debug keystore)

   Without these secrets CI fails at "Set up release signing" and publishes nothing — a
   runner-debug-signed APK would **not** install over an existing install anyway.
   **Never lose/commit the keystore**: if it is lost, users must uninstall once and install
   fresh, after which a new CI key must be kept safe. Keep a backup outside the repo (and
   never commit `key.properties`/`*.jks`).
2. Optional repo **variable** `API_BASE_URL` (Settings → Variables → Actions) sets the
   backend URL baked into CI APKs (e.g. your LAN IP `http://192.168.1.50:8000`, or the
   public HTTPS URL in production). Empty means the coded app default in
   `lib/core/config/app_config.dart`. Note the URL is compiled in at build time, so a
   changed LAN IP needs a variable change + re-run.
3. The update check calls the GitHub API unauthenticated, so the repo must be **public**
   for installed apps to see `latest-build` (private repo → checks silently find nothing).

First install after enabling this still comes from a CI build: install any `latest-build`
(or tagged) APK once — from then on, pushes update it in place (one tap in the system
installer dialog; Android also requires allowing "install unknown apps" for this app the
first time). APK installs come from GitHub Releases; ignore any legacy APK files at the
repo root.

## Testing

```bash
make backend-test      # Django — 16 tests: auth flows, conversation isolation,
                       # provider fallback, chat persistence/context, code extraction/ZIP
make frontend-test     # Flutter — 22 tests: auth register→login flow, chat empty state
                       # and drawer/disclaimer layout, markdown colors, updater parsing,
                       # ledger filtering, sample-data screen
make frontend-analyze  # flutter analyze (expected: no issues)
```

Verified end-to-end locally against a stub OpenAI-compatible server: register → login →
models (no keys leaked) → chat with primary returning 429 fell back to provider 2 → SSE
stream persisted both turns → ZIP contained `calc.py` + `README_AI_RESPONSE.md`.
`flutter build web --release` and `flutter build apk --debug` both succeed.

## Deployment

- **Backend (Render):** `render.yaml` provisions the Docker web service from the root
  `Dockerfile` (context = repo root; installs deps, collects static, migrates,
  `sync_providers`, then Gunicorn). Set `DATABASE_URL` (Neon pooled Postgres recommended)
  and provider keys in the dashboard; `WEB_CONCURRENCY=1` is set for the free plan's
  memory limit. Add an external `REDIS_URL` if you want shared caching (see
  [Cache](#cache-redis)).
- **Android:** install a CI release APK (`latest-build` or a `vX.Y.Z` tag), then rely on
  in-app updates. Remove `android:usesCleartextTraffic` for production HTTPS builds.
- **Web (Compose or static hosting):** the included frontend image serves Flutter web via
  nginx with `/api` + `/media` reverse-proxied to the backend; or build with
  `flutter build web --release --dart-define=API_BASE_URL=https://…` for any static host.
- **Production checklist:** `DEBUG=False`, strong `DJANGO_SECRET_KEY`, real provider keys,
  Postgres/Redis URLs, restricted `ALLOWED_HOSTS`/`CORS_ALLOWED_ORIGINS`, HTTPS everywhere,
  and a real email backend for password-reset mail (default is the console backend;
  `DEBUG=True` also returns the reset token in the API response for local testing).
- Streaming uses sync Gunicorn workers; scale with more workers or move SSE to ASGI/Daphne
  under load. Keep `AI_THROTTLE` and JWT settings tuned per deployment.

## Security Notes

- Provider/API keys exist only in environment variables — never in the database, API
  responses, logs (provider name/model only), or the frontend bundle.
- Registering an account never creates an authenticated session: the register endpoint
  returns only the user object, and the client still requires an explicit login.
- Passwords are hashed by Django; JWT access tokens are short-lived with refresh rotation
  and blacklist on logout.
- The in-app updater only downloads from the configured GitHub repo's releases and verifies
  the APK signing certificate matches the installed app before opening the installer.
- Never commit `.env`, `key.properties`, or keystore files; `.env.example` contains
  placeholders only.

## Known Limitations

- **Code execution is disabled by design**: `POST /api/code/execute/` returns 503. Running
  user code safely needs an isolated container sandbox (CPU/memory limits, no network) —
  not yet implemented, and arbitrary code is never executed in the Django process.
- **Ledgers run on bundled sample data** until a ledger endpoint exists (see API Overview).
- Local `.env` ships placeholder provider keys for slots 3–5; replace them (or remove)
  before use.
- Web downloads use `package:web` + `dart:js_interop`; the UI imports
  `package:material_ui/material_ui.dart` (the `package:flutter/material.dart` replacement)
  and CI pins Flutter 3.50.1 so analyzer rules don't drift under `stable`.
- The update check uses the unauthenticated GitHub API (repo must be public); aggressive
  shared-IP rate limits can delay an update prompt until the next check window.
