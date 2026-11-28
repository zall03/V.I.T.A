# Known issues

STT increment incomplete: model checksum/recovery, lifecycle cancellation and
cleanup, recording duration limits and on_device_stt provenance still needed.
Recording-derived submissions now carry on_device_stt; full model provenance and
physical STT checks remain pending.

Live-screen refactor remains partial: worklist reads only first 50 encounters;
partial-item failures can hide records; registration/transcript retry idempotency
needs work. Clinical form still needs full metadata-preserving vital editing,
review of all extracted findings, and removal of unsourced vital status thresholds.
Legacy SATUSEHAT preview code retained but screen now displays unavailable only.

Biometric refresh storage uses application-level authentication gate, not hardware
authentication-bound access. iOS signing/entitlements and sensor acceptance untested.

- Database migrations and transaction behavior remain unverified against live DB.
- Phase 2 OpenAPI clinical response schemas are incomplete.
- Patient PATCH replaces demographics rather than partial field merge (documented).
- Worker lacks operational heartbeat endpoint and explicit retry route.
- Free-text identifier minimization cannot guarantee anonymization.
- AI mock recognizes one exact fixture only; not general extraction.
- Go/Python schema strictness differs; shared contract fixture tests needed.
- Two Python dependency deprecation warnings remain.
- New facility/compatibility routes need OpenAPI and database integration coverage.
- OpenAPI still fixes expires_in to 900; update to reflect configurable lifetime.
