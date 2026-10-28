# MyFlow backend V15 — local upgrade candidate

Source was copied from the supplied ZIP without .env, .git, or bytecode. Keep deployment on FastAPI/PostgreSQL. No Firebase resources were created.

Read [audit](../docs/BACKEND_AUDIT_V15.md) and [validation](../docs/VALIDATION.md) before rollout. `API Myflow.md` documents the archived v1 contract and is not the V15 additions reference; `group_v15.py` and OpenAPI are authoritative for new endpoints.

## Local tests (PowerShell)

```powershell
python -m pip install -r backend/requirements-dev.txt
# Reuse the local audit container if present; do not create another production connection.
docker start myflow-v15-audit-pg
$env:TEST_DATABASE_URL = 'postgresql://postgres@127.0.0.1:55439/myflow_test_v15'
python -m pytest backend/tests -q
flutter test
flutter analyze
```

The audit container uses trust authentication on loopback for disposable tests only. Do not expose it or reuse this setup for hosting. Tests create a unique myflow_test_<uuid> schema and remove only that schema. Tests refuse remote hosts or database names outside myflow_test. They use a representative legacy core fixture; obtain a full schema-only clone before production acceptance.

## Explicit migration workflow

```powershell
# Set this privately to an authorized clone. The runner never reads DATABASE_URL by accident.
$env:MIGRATION_DATABASE_URL = '<authorized clone URL>'
python backend/migrate.py          # read-only catalog, no data rows
python backend/migrate.py --apply  # only loopback myflow_test DB is accepted
```

No automatic migrations on API startup. No destructive downgrade is provided: rollback API code only if schema remains compatible; keep additive tables and nullable deadlines. Never reintroduce NOT NULL after undated tasks exist. Recover a disposable clone from a verified backup to rehearse recovery, with production unchanged.

Before production: inspect actual DDL/constraints/defaults/triggers and migrations against a restored clone, establish legacy timezone mapping, check Render environment DATABASE_URL/JWT_SECRET privately (do not paste values), confirm TLS/connection settings and trusted proxy start options. Review user data backup/restore and old/new Flutter compatibility. Deployment and any hosting/billing changes require a separate approval.

## New contracts

- POST /auth/refresh, /auth/logout, /auth/logout-all; GET /auth/sessions; DELETE /auth/sessions/{id}.
- POST/GET /groups/{id}/invites; DELETE /groups/{id}/invites/{id}.
- POST /groups/join now returns pending; GET /groups/{id}/join-requests; POST /groups/{id}/join-requests/{user_id}/resolve with {approve: true/false}.
- GET/PUT /groups/{id}/availability/me; POST /groups/{id}/availability/common and /suggestions.
- POST/GET /groups/{id}/meetings; PUT /groups/{id}/meetings/{id}/response with response accepted/declined.

All group reads/writes use active membership. Invite management, approvals and confirming meetings require admin. Payloads forbid extra fields, including self-declared user_id, owner or role. Only bitmap plus time window metadata leaves the availability adapter; personal-account backup is separate and opt-in.

New timestamps require offsets; responses use the UTC PostgreSQL session. Legacy /tasks due_at and /events timestamps keep their v1 local-naive contract until a reviewed conversion. Refresh token reuse revokes the whole session, so Flutter serializes refresh. If a refresh response is lost after rotation, sign in again; do not automatically retry the used refresh token.

## Two-device native QA (one phone + one emulator)

Final standalone native run: 18/18 stage assertions passed. See [device report](../docs/ANDROID_TWO_DEVICE_QA.md) for exact coverage and earlier failed attempts. The formal integration_test runner below did not complete successfully in this session. The user approved this pairing for this session. Tests use the real Flutter group screen, REST, native sqflite and flutter_secure_storage. A generated account A creates the group; B requests access, A approves, both publish selected busy/free, A confirms a meeting, B accepts and confirms adding to SQLite, A changes its calendar, B revokes sharing, A removes B, both rotate/logout. No real personal account is used.

```powershell
# Terminal 1: QA-only server; refuses non-loopback/non-test DB. Never deploy this module.
$env:TEST_DATABASE_URL = 'postgresql://postgres@127.0.0.1:55439/myflow_test_v15'
python backend/qa_device_server.py
# Configure adb reverse tcp:18080 tcp:18080 separately for each selected device.
# Terminal 2: account A on emulator
$env:MYFLOW_QA_BUILD = '1'
flutter test integration_test/group_two_devices_test.dart -d emulator-5554 --dart-define=QA_ROLE=A --dart-define=API_BASE_URL=http://127.0.0.1:18080
# Terminal 3: after A builds/starts, account B on the physical phone
$env:MYFLOW_QA_BUILD = '1'
flutter test integration_test/group_two_devices_test.dart -d <phone-id> --dart-define=QA_ROLE=B --dart-define=API_BASE_URL=http://127.0.0.1:18080
```

MYFLOW_QA_BUILD=1 selects application id vn.myflow.myflow.qa and label MyFlow QA. The build refuses QA_ROLE without this flag. The installed production app keeps its own SQLite and Keystore. Debug QA and the explicit internal QA release allow the loopback test server; production release rejects cleartext HTTP. Reset MYFLOW_QA_BUILD in your shell before normal builds. The QA-only bootstrap/stage endpoints exist only when running qa_device_server.py; main.py does not import them.

If USB reverse disappears during installation, run `python backend/qa_usb_bridge.py <emulator-id> <phone-id>` in a separate terminal. It restores only QA port 18080 when missing, without rebinding live connections. Create `build/qa_usb_stop` to stop the watcher, then remove only the QA reverse mappings. Do not share QA bootstrap output or generated credentials.

### Standalone runner used for the successful native run

Build once, install the QA APK on both selected devices, then start the QA activity on each. The controller chooses A for Android x64 (emulator), B for ARM (phone); this pairing is deliberate, not a generic device-role allocator.

```powershell
$env:MYFLOW_QA_BUILD = '1'
flutter build apk --debug -t lib/qa_backend_main.dart --target-platform android-arm,android-x64 --dart-define=MYFLOW_QA_ONLY=true --dart-define=API_BASE_URL=http://127.0.0.1:18080
# Install only after verifying applicationId vn.myflow.myflow.qa.
# Use adb -s <selected-id> install -r <QA-apk> on each selected device.
# Use adb -s <selected-id> shell am start -n vn.myflow.myflow.qa/vn.myflow.myflow.MainActivity.
```

Keep `main.dart` as the normal product entrypoint. The QA controller rejects a non-loopback base URL. It directly reads Keystore rather than relying on the SessionStore memory fallback. A real group screen is mounted, but this does not automate every UI button/consent dialog or camera/microphone path. The manifest/source checksum in build/qa-build-manifest.json applies to the frozen QA artifact, not a release artifact or later product source edits.

Only the local QA server exposes `/__qa/trace`, returning bounded method/path/status/timestamp records, no request bodies, query parameters, headers or tokens. Never deploy this server. Shut it down with POST /__qa/shutdown to remove its uniquely named test schema. Stop the USB bridge with build/qa_usb_stop and remove only tcp:18080 reverse mappings. Remove that stop marker before a future run. Reset MYFLOW_QA_BUILD before building the product.


## Pilot release candidates (28 October 2026)

The normal UI QA artifact is `build/releases/MyFlow-V15-QA-internal-release.apk` (main.dart, release AOT, separate QA package), not the standalone controller APK. Production candidate is `build/releases/MyFlow-V15-production-unsigned.apk`: structural checks passed, official signing and production device runtime remain blocked. See `docs/RELEASE_READINESS_V15.md` for hashes, actual tests, release gates and the manual checklist.

For manual group UI tests, start the local PostgreSQL test container described above and `python backend/qa_device_server.py` with the loopback test database. It creates an isolated test schema. Configure `adb -s <selected-device> reverse tcp:18080 tcp:18080` on each selected test device. Open the normal QA app, register your own test accounts through the UI and follow `docs/ANDROID_TWO_DEVICE_QA.md`. Do not point this APK/server at production. The server/USB bridge are not left running after this work; start them explicitly for the manual session. Shut down the local QA server using its documented shutdown endpoint to remove only its generated test schema.

The separate `pilot_native_test.dart` suite passed 3/3 via `flutter drive` on Samsung, covering ML Kit, Review gestures and four tabs. This does not turn the older two-device formal group runner into a PASS. The final normal release QA additionally passed cold/warm invalid-image URI handling and a real shared dataset image reaching Review. Camera, microphone, notification reboot and two complete group UIs remain manual acceptance gates.
