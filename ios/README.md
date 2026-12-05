# Pushup Club for iPhone and iPad

A native SwiftUI application targeting **iOS/iPadOS 17+**, maintained beside the Android application in this repository. Open **`PushupClub.xcodeproj`** and select the **PushupClub** scheme.

## Why the same repository

This is the same product, with the same training programs, backup format, club schema and release responsibilities. Keeping `app/` and `ios/` together lets changes to those contracts be reviewed in one pull request. The Android Gradle project and iOS Xcode project build independently.

The iOS implementation uses SwiftUI and a small, Foundation-only `PushupCore` Swift package. Android's existing controller combines Android sensors, CameraX, speech, Room and WorkManager; a native iOS implementation isolates the platform work without requiring a simultaneous Android architecture migration. **Kotlin runtime code is not shared by this implementation.** The backup contract, program IDs, ISO weekdays and Firestore collections are shared. A program contract fixture checks numerical parity with Android.

## Included

- Account-free onboarding, configurable daily/weekly targets and quick-start workouts.
- Tap counter, rep correction, multiple sets, rest timers, explicit pause/resume and saved unfinished workouts. Backgrounding pauses counting. Restoring a process never resumes automatic counting without user action.
- Four adaptive programs, progressive 30-day challenge with recovery sessions and one-set final retest, persistent achievement unlocks and a shareable progress image.
- Local history, a seven-day chart, manual workout entry, editing and deletion.
- Native front-camera optical counting, exposure calibration, low-light indication and on-device processing. This ports Android's brightness-change algorithm; it is not pose or form analysis. Proximity counting uses near/far transitions and falls back to Tap on unsupported devices.
- Local notification permission handling, per-weekday plans and a rolling 28-day reminder schedule, refreshed on foreground, time changes, plan changes and saved history. Completed workouts cancel today's reminder. This does not promise unattended daily background sync.
- Version 1 Android-compatible JSON backup/export, validated import with replacement confirmation, a pre-restore safety backup, write-failure handling and recovery for unreadable storage.
- Optional Firebase clubs, Apple and Google sign-in, private nickname, transactional create/join/leave/ownership transfer, live leaderboards and cloud account deletion after reauthentication. Apple account deletion also revokes Apple authorization. Club data follows the existing `firestore.rules`; no backend deployment is performed by this change.
- Small/medium WidgetKit extension, App Group summary and a quick-start deep link.
- Privacy manifest, bundled privacy policy, original Android app icon, core unit tests, persistence tests, simulator UI smoke tests and a macOS GitHub Actions workflow.

## Build and run

1. Install **Xcode 26.2 or later** (Firebase 13.2.0 requires Swift 6.2.3+). The application itself uses Swift 5 language mode.
2. Open `ios/PushupClub.xcodeproj`. Let Swift Package Manager resolve the pinned Firebase **13.2.0** and Google Sign-In **10.1.0** dependencies and the local `PushupCore` package.
3. Select an installed iPhone simulator and Run. **Solo workouts work without Firebase configuration or an Apple developer team.** Camera/proximity hardware needs physical-device testing.
4. For a physical device, copy `Config/Local.xcconfig.example` to the ignored `Config/Local.xcconfig`. Set your team ID, a registered bundle ID and a registered App Group. Enable Sign in with Apple for the app ID, and the same App Group for both the app and the `.widget` extension. Select your team for signing if Xcode requests it.

The default bundle ID is `com.elevizion.pushupclub`; its availability has not been registered or reserved. Change `APP_BUNDLE_IDENTIFIER` and `PUSHUP_APP_GROUP` together in `Local.xcconfig` if needed. No certificates, signing keys, provisioning profiles or production Firebase configuration are committed.

The Xcode project is checked in. Regenerate it after adding/removing source files:

```sh
python3 ios/scripts/generate_project.py
```

The generator uses only Python's standard library and deterministic object IDs. The scheme builds the app, widget, app tests and UI tests.

## Enable clubs

1. In the Firebase project used by Android, register an **Apple app** with your iOS bundle ID. Download its **iOS** `GoogleService-Info.plist` to `ios/Config/GoogleService-Info.plist`. Do not reuse Android's `google-services.json`.
2. Enable the Apple and Google authentication providers. Complete Apple's provider configuration in Firebase and enable Sign in with Apple in your developer account. Use the same Firebase project so an existing Google login resolves to the same Firebase UID and memberships.
3. Put the plist's `REVERSED_CLIENT_ID` in `GOOGLE_REVERSED_CLIENT_ID` in `Local.xcconfig`. The app checks the callback URL scheme before presenting Google sign-in.
4. Keep `FIRESTORE_DATABASE_ID` aligned with Android's named database, or change it in both clients deliberately. Use the existing security rules; verify that they are deployed to the intended database before production use.
5. Run `python3 ios/scripts/generate_project.py` again. When the private plist exists, the generator adds it to app resources. Keep that local project-resource change out of commits that are intended to build without the private file.
6. Rebuild. Clubs remain unavailable when the plist is absent; there are no fake club results or embedded demo credentials.

Clubs upload only the nickname and aggregate counters. They **do not transfer full history**. Use JSON backup/import for history migration. Apple and Google logins represent separate accounts unless explicitly linked; automatic linking is not implemented. Signing in on multiple devices with different local histories can replace the shared aggregate totals. Do not promise additive multi-device history sync with this backend contract.

Cloud deletion first reauthenticates the same account, then leaves/transfers/deletes clubs, deletes any legacy `/users/{uid}` record and deletes the Firebase Auth identity. The sequence is retryable but is not atomic across Firestore and Auth. Solo history is preserved. Nickname/club reports open an email to support; hiding an athlete only hides their row on that device. Support must process reports operationally.

## Validation

```sh
python3 ios/scripts/check_android_contract.py
swift test --package-path ios/PushupCore
xcodebuild test -project ios/PushupClub.xcodeproj -scheme PushupClub \
  -destination 'platform=iOS Simulator,name=YOUR_INSTALLED_IPHONE' \
  -resultBundlePath ios/TestResults.xcresult CODE_SIGNING_ALLOWED=NO
```

The iOS Actions workflow selects an available iPhone, checks project generation, runs core tests, builds the app and widget, and runs persistence and UI tests. Test bundles, screenshots and the **simulator** app (in `PushupClub-simulator.zip`, preserving executable permissions) are uploaded as artifacts. That app cannot be installed on a physical iPhone and is not an App Store IPA.

Before release, test camera/proximity detection in normal and low light, interruptions, physical-device signing, widget data sharing, notification denial and delivery, Apple/Google login, concurrent club membership and full account deletion against a development Firebase project. Simulator checks cannot validate these hardware and account-dependent paths.

## TestFlight and App Store

1. Configure your Apple developer team, bundle IDs, App Group, production Firebase Apple app and both login providers.
2. Test the signed app on physical iPhones and an iPad; validate accessibility at large Dynamic Type sizes.
3. Review the iOS privacy policy and both first-party/SDK privacy manifests. Complete App Store privacy disclosures for optional fitness counters, nickname, account IDs and authentication data. Host a public policy URL and provide a working support URL.
4. Set the marketing/build versions in `Local.xcconfig` or the project settings. In Xcode, select **Any iOS Device → Product → Archive → Distribute App → App Store Connect**.
5. Add screenshots, description, age rating and reviewer instructions for optional clubs in App Store Connect. TestFlight requires Apple membership and a signed upload. External beta testing may require Apple's beta review.

This repository addition does not enroll a developer account, register app IDs, deploy Firebase, upload a signed IPA or publish an App Store listing.

## Layout

| Path | Responsibility |
| --- | --- |
| `PushupCore/` | Testable models, training calculations, workout state, metrics, counters and backup contract |
| `PushupClub/Services/` | Protected local persistence, camera, speech/sensor control, notifications and Firebase integration |
| `PushupClub/Views/` | Native iPhone/iPad screens and sharing |
| `PushupClubWidget/` | WidgetKit extension |
| `Config/` | Bundle settings, entitlements and ignored developer configuration |
| `scripts/` | Deterministic project generation and Android contract validation |
