# Blockers

Android STT build blocker resolved: reinstall of NDK 29.0.13113456 cleared
CXX1101 and debug APK built. Physical device acceptance still pending.

Android whisper_ggml build requires NDK 29.0.13113456. License not accepted;
owner must review/accept Android SDK licenses and install component.

2026-11-28: APK build available; full clinical workflow/device test still not executed.
Existing PostgreSQL and clinical approval gates remain unmet.

Biometric physical sensor test and iOS toolchain/signing unavailable in agent checks.

SSH workflow requires GitHub development secrets/variables, server Docker permissions
and /opt/vita/shared/backend.env; remote deployment remains unverified.

- PostgreSQL test connection and Docker executable unavailable in current environment.
- WHO IITT exact source mapping and clinical approval not supplied; real rules disabled.
- Facility queue priority/tie-break/reassessment policy not approved.
- SATUSEHAT use case/profile selection, authorized credentials and approval absent.
- Gemini live credentials/authorization absent; synthetic mock tests only.
- whisper.cpp native toolchain/device/model artifacts not yet verified; no benchmarks.
- Real patient data processing and retention governance absent; synthetic only.

Facility increment did not resolve infrastructure or clinical governance blockers.
Token TTL increment passes local checks; database and deployment blockers unchanged.
