# Gift Genie on Android

Install **Gift-Genie-Demo.apk** for a presentation. **Gift-Genie-Standard.apk** opens a separate workspace. The package IDs differ, so both editions can stay installed. These are private, debug-key-signed release builds. Use an organization-owned signing key and application ID before public distribution.

## Rehearse on the presentation phone

1. Transfer the APK by USB or a trusted file share. Open it in Files. If prompted, allow installs from that source for this installation and turn the permission off afterward.
2. Open GIFT Genie Demo in airplane mode. Look for the Offline demo label, a next class and assignment deadlines. The schedule uses Pakistan time. If you installed earlier, open More → Profile → Reset demo data and confirm. This replaces demo edits only.
3. Tap Classes and use Android Back. Tap Genie and choose the library-hours example. Show the answer and the supporting passage. Try “Parking fees?” to show an unsupported question.
4. Open assignments, complete a task, remove another and immediately tap Undo. Pull down to refresh. Check attendance and semester history. Switch appearance, close the app and reopen to verify persistence.
5. Leave the demo on the dashboard. Keep a copy of the APK and rehearse once on the actual phone with the text size and keyboard you will use.

All demo entries, places and guide passages are examples. Offline answers use term matching across four bundled guides. They do not query the university or run the backend embedding model.

## Standard edition

Guest data stays on the device. Open More → Profile → Connect to a server and enter a trusted HTTPS API base including its route prefix, typically `https://your-host/api`. Leave it blank for local guides. A phone cannot reach your laptop through localhost. For a preconfigured build, supply `--dart-define=GIFT_API_URL=https://your-host/api` to the standard build.

Sign-in and sync require a compatible backend. After restarting, sign in again. Preferences are unencrypted. Use synthetic records for demonstrations. When disconnected, local sample guides support public searches and questions. Account actions are never simulated.

## Rebuild from the project root

Use Flutter 3.29.3, JDK 17, Android SDK 35, NDK 27.0.12077973 and CMake 3.22.1. Point JAVA_HOME and ANDROID_HOME at the local tools. Build sequentially to avoid competing for plugin caches.

```sh
flutter pub get
dart analyze
flutter test
flutter build apk --release --flavor demo --no-tree-shake-icons
flutter build apk --release --flavor standard --no-tree-shake-icons
```

The outputs are `build/app/outputs/flutter-apk/app-demo-release.apk` and `build/app/outputs/flutter-apk/app-standard-release.apk`. Verify each with Android Build Tools `apksigner verify --verbose` before transfer.
