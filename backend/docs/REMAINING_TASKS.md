# Resume / remaining work

NDK repaired and APK built. Next acceptance gate: install latest debug APK on
Android, download model, test with synthetic Indonesian audio online and offline,
then verify extraction and assessment against development backend.

Immediate Android STT task: owner accepts SDK license/installs NDK 29.0.13113456;
retry APK build. Complete model integrity checks, lifecycle cleanup/cancellation,
duration limit and provenance before claiming complete offline STT. Test synthetic
Indonesian audio on physical Android. Existing APK predates recording changes.

2026-11-28 resume: live original-screen refactor compiles; 3 tests and APK pass.
Next: preserve all clinical measurement provenance/missingness on edit, expose all
AI findings for explicit review, remove unsourced vital thresholds, test full manual
and mock extraction workflows including stale versions, retries and partial errors.
Add pagination and recoverable registration. Run disposable-DB integration and SQLC
checks. Device E2E pending. No push/deployment performed in this increment.

Biometric acceptance: test real Android sensor opt-in, restart/unlock, cancellation,
expired refresh, logout deletion; validate iOS Keychain entitlements/build separately.

Run new deployment workflow on main after configuring development environment and
server env; diagnose CI/database errors without skipping tests. Add HTTPS ingress
and Flutter web hosting separately. See SSH_DEPLOYMENT.md.

Live integration next: run actual stack E2E, add workspace widget tests, polish native
field editor and resume/retry/history flows. LIVE_FRONTEND.md records limitations.

Active user request: align updated frontend with existing backend. API adapter added;
next wire explicit live login/profile and clinical DTO/workflow without reusing demo
clinical classifications. See FRONTEND_ALIGNMENT.md. Entire screen binding pending.

Read root AGENTS, canonical PRD and all tracking before changes.
Facility scoped read/admin update and aliases implemented; unit checks passed.
Immediate next: configurable auth TTLs, facility integration tests and OpenAPI
entries for new aliases/facility routes. Database test infrastructure still required.
TTL configuration now implemented and tested. Remaining immediate tasks are facility
integration tests and OpenAPI updates including configurable expires_in.
Then close Phase 2 schema/provenance/worker gaps, native STT inspection, source-gated
triage framework, queue, WebSocket, FHIR client/outbox, sync, CI and E2E.
Do not treat planning or disabled endpoints as completed domain functionality.
Detailed roadmap: MASTER_PLAN.md; actual baseline evidence: TEST_REPORT.md.
