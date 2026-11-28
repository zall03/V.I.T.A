# Implementation log

Pinned Android app NDK to match whisper_ggml; rebuilt debug APK successfully.

Repaired NDK installation via sdkmanager; built recording APK. Assessment verify
now checks that the current revision is the exact revision saved by this request.

Android recording: added record/path_provider/whisper_ggml dependencies, microphone
permission, explicit model download consent and record/stop/transcribe button.
No cloud or OS STT substitution. Native build blocked at NDK license check.

2026-11-28: Continued live-screen refactor. Removed splash readiness/sync claims,
disabled legacy SATUSEHAT screen, fixed assessment save to read encounter version,
persisted manual transcripts, preserved unchanged symptom status/source, removed
invented observation timestamp, and fixed registration button overflow.
Updated UI smoke test to check empty worklist instead of seeded demo patients.

Biometric increment: native local_auth, secure refresh storage, explicit opt-in,
refresh persistence, end-shift credential deletion and safe password fallback.
Fixed cross-drive Kotlin compilation; APK built. Device acceptance remains pending.

Development admin recovery: cmd/seed accepts reset-admin-password, requires existing
active admin and APP_ENV=development, uses configured seed email/password, hashes
with Argon2id, increments token version, revokes refresh sessions and audits in one
transaction. Existing seed overwrite refusal retained. No server reset executed.

Android build fix: settings.gradle.kts AGP 9.1.1; actual debug APK build passed.
No dependency-validation bypass. Future-support warnings remain; see TEST_REPORT.md.

Added automatic main-branch SSH deployment with pinned actions, isolated PostgreSQL
CI tests, verified SSH host keys, release directories, persistent server env, explicit
migrations and health checks. No push/deployment executed during implementation.

Live workspace added: login, patients, temporary intake, encounter, transcript, AI
polling, revision and verification via API. No fabricated triage category. Original
demo preserved explicitly. Analyze passed and 3 existing tests passed.

## Frontend alignment increment
Added backend API adapter and two transport tests; pinned http dependency. Existing
UI flow test retained. Flutter analyze and all three tests passed. Adapter not wired
to demo screens yet. See FRONTEND_ALIGNMENT.md for exact remaining integration.

## Master baseline
- Read owner AGENTS and full 450-line PRD, README and prior report.
- Inspected Git, existing migrations/auth/API/Compose through previous context and
  current repository state. No existing master tracking documents found.
- Re-ran Go build/test/vet and Python tests successfully.
- Created persistent tracking; no completed modules recreated or secrets read.

## Facility foundation increment
- Added internal/facility service, handler and deny-before-database tests.
- Added SQLC facility read/update queries and generated code.
- Added GET/PATCH /api/v1/facilities/me and compatible PATCH auth/password,
  users/:id, users/:id/status aliases. Existing routes retained.
- SQLC generation, gofmt, build, vet and unit tests passed.

## Configurable token lifetime
- Added validated whole-second Go durations, default 15m access / 168h refresh.
- JWT expiration and expires_in use access configuration; initial family expiry uses
  refresh configuration. Rotation retains original absolute family expiration.
- Updated Compose and env example, preserved local .env.
- Added default/invalid/custom duration and signed JWT lifetime tests; Go checks pass.
