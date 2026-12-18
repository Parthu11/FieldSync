# FieldSync

FieldSync is a Flutter app for field agents who visit shops in areas with unreliable reception. Agents record a shop name, an outcome and an optional note, then see today’s visits and the sync status of each one.

## Screenshots

<p>
  <img src="docs/screenshots/todays-visits.png" alt="Today's Visits on the iPhone simulator" width="265">
  <img src="docs/screenshots/log-visit.png" alt="Log Visit on the Android emulator" width="265">
</p>

[29-second walkthrough of offline capture and retry](docs/walkthrough.mp4)

## Run

Install Flutter and the tooling for an Android device or an iOS simulator. The builds were verified with Flutter 3.47.8 and Dart 3.13.7. The connectivity plugin is pinned to 7.0.0 for compatibility with Xcode 16.4. Open the `FieldSync` repository directory, where `pubspec.yaml` is located, and run this command with a device or simulator available.

```bash
flutter pub get && flutter run
```

When multiple devices are connected, use `flutter devices` and pass the desired device to `flutter run -d <device-id>`. For example, with an iPhone 16 Pro simulator already running:

```bash
flutter pub get && flutter run -d 'iPhone 16 Pro'
```

## Features

- Today’s Visits shows the local calendar date, a connectivity indicator, total/synced/unsynced counts, and the latest visits first. Each visit displays its outcome, time, note preview and sync status.
- Log Visit validates the shop name and outcome, trims inputs, and guards against duplicate taps. A visit is saved to SQLite before success is shown or synchronization is attempted.
- A foreground worker processes visits when the app starts or resumes, a visit is saved, connectivity returns, a retry deadline arrives, or the user retries. Retry actions are available for the entire queue and for individual failed visits.
- Optional shop photos can be taken with the camera or selected from the gallery. The app previews them before save, supports removal, and shows a thumbnail in the visit list.
- Demo settings reproduce offline capture, reconnection and temporary mock server errors. The mock runs entirely on the device and needs no service, API key or backend setup.

## Try the offline flow

1. Open the sliders icon and select **Simulate offline**. Add a visit. It appears as **Pending** immediately after the SQLite write.
2. For a process restart test, disable Wi-Fi and mobile data at the device level before terminating the app. Reopen FieldSync while disconnected and check that the visit is still pending. Simulated connection modes reset to **Use device connection** on restart.
3. Restore connectivity or choose **Simulate online**. Pending visits move through **Syncing** to **Synced**.
4. Select **Fail next sync request**, then add a visit while online. The visit briefly displays **Failed** and the mock error. The worker tries again after about two seconds and the badge changes to **Synced**.
5. Repeat the failure and tap **Retry visit** or **Retry sync** while the failure badge is visible to bypass the delay. **Restore successful sync** clears the injected failure and switches the mock online.

## Architecture

Flutter and Material 3 provide the UI. Riverpod wires the screen state, visit recorder, repository, connectivity hints and sync service. The repository uses `sqflite` for persistence. `connectivity_plus` reports available connection types. `uuid` generates each visit ID once. `image_picker` supplies camera and gallery images, and `path_provider` locates persistent storage for attachments.

| Location | Responsibility |
| --- | --- |
| `lib/app.dart` | App theme and foreground lifecycle triggers |
| `lib/features/visits/domain/` | Immutable visits, outcomes, repository contracts and local save use case |
| `lib/features/visits/data/` | SQLite visit repository and simulated remote acknowledgment store |
| `lib/features/visits/presentation/` | Riverpod wiring, visit screens and sync demo controls |
| `lib/core/` | Database schema, connectivity service, sync worker and theme |
| `test/` | SQLite repository, sync worker and visit form tests |

SQLite is the source of truth. Photo attachments are resized when supported, copied into the application support directory before the visit commits, and referenced by file name inside SQLite. After an insert or a sync-state write commits, the repository signals the list to reload. Timestamps are stored as UTC epoch microseconds. The Today query uses local midnight and the next local midnight, including on daylight-saving transitions. The sync query spans every date.

The worker serializes uploads and coalesces triggers received during an active pass. Request timeouts and transient failures leave the row intact and persist the error, failure count and next retry time. Backoff is 2, 4, 8, 16 and then 30 seconds. Timers run while the app is active. Manual retries can bypass a deadline.

On startup the worker recovers interrupted `Syncing` records. The simulated server stores one receipt per visit UUID in a separate SQLite file. If the server accepts a visit before the app can record success, a retry with the same UUID returns the original receipt. This models an idempotent remote API using local storage.

## Verification

```bash
flutter pub get
dart format .
flutter analyze
flutter test
```

| Check | Result |
| --- | --- |
| Dependency setup and formatting | Passed |
| `flutter analyze` | No issues found |
| `flutter test` | 21 passed |
| `flutter build apk --debug` | Passed |
| `flutter build ios --simulator --debug` | Passed on Xcode 16.4 |

The automated suite uses temporary SQLite files and controlled clocks, responses and connections. It covers failed-write safety, automatic and manual retry, timeout recovery, single-worker behavior, the crash-after-acceptance case, local-day filtering, form validation, save feedback and photo persistence.

### Device checks

- **iPhone 16 Pro, iOS 18.6 simulator.** Verified the empty state, inline validation, a single save after repeated taps, online sync, multiple offline saves, Pending badges, reconnection, temporary failure, and automatic and manual retry. An interrupted upload kept its original mock receipt and a previous-day visit synced outside the Today list.
- **Android API 37 emulator.** The initial check covered launch, the empty state, inline validation, and an online form save with one local row and one mock receipt. The fresh emulator stayed offline during the recheck. The Android debug APK built successfully, and the full offline and retry flow was rechecked on iOS.
- **Photo storage.** Verified a saved attachment on iOS after the picker-source fixture was deleted. It rendered as a thumbnail from application support storage. A separate full process restart of the final iOS build preserved a seeded visit, its attachment bytes and its single receipt. Physical-device camera capture and permission prompts remain unverified.

## Trade-offs and next step

Sync is foreground-only. Device connection types are hints about connectivity. Even when a connection is available, the worker handles request failures and timeouts. Visits, photos and mock receipts live in the app’s local storage. The demo server acknowledges visit UUIDs. Photos are available on the device where they were captured.

With more time, I would replace the SQLite receipt mock with a real idempotent API and run the same interrupted-upload and retry cases against it.

## Development

Codex scaffolded the standalone app, implemented the screens and offline workflow, wrote the tests, and ran the build and verification commands. The repository contains generated Flutter platform scaffolding and FieldSync source.
